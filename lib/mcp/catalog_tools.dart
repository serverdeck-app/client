import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../domain/models.dart';
import '../operations/operation_store.dart';

import '../profiles/catalog_commands.dart';
import '../profiles/catalog_owner.dart';
import '../profiles/credential_input.dart';
import '../profiles/import_formats.dart';
import '../runtime/platform_ports.dart';
import '../runtime/owned_work.dart';
import '../storage/domain_repository.dart';
import '../sync/sync_cycle.dart';

typedef CatalogConsent = Future<bool> Function(
  String clientId,
  ImportController controller,
  CatalogImportSource? source,
  bool Function() live,
);
typedef _Json = Map<String, dynamic>;
const _conflict = OperationFailure(FailureCode.conflict);
const _invalid = OperationFailure(FailureCode.invalidArgument);
const _busy = OperationException('BUSY');

String catalogSyncState(
  bool enabled,
  int generation,
  int ack,
  SyncCycleView? view,
) {
  if (!enabled) return 'disabled';
  if (view?.errorCode == 'CONSENT_CANCELLED') return 'declined';
  if (view?.phase == SyncCyclePhase.consent) return 'consent';
  if (view?.phase == SyncCyclePhase.conflict) return 'conflict';
  if (view == null || view.errorCode != null || ack < generation)
    return 'pending';
  return 'acknowledged';
}

class _Plan {
  _Plan(this.id, this.snapshot, this.args, this.end);
  final String id;
  final CatalogSnapshot snapshot;
  final _Json args;
  final int end;
  String phase = 'selected';
  _Json summary = {}, result = {};
  int? generation;
  int plannedCount = 0;
  CatalogChange? change;
  CatalogRequest? request;
  ImportController? wizard;
  String? oldId;
  String? selection;
  ImportCandidate? creation;
  bool get complete => const {'done', 'failed', 'cancelled'}.contains(phase);
}

String _canonical(Object? v) {
  if (v is Map)
    return '{${(v.keys.toList()..sort()).map((k) => '${jsonEncode(k)}:${_canonical(v[k])}').join(',')}}';
  if (v is List) return '[${v.map(_canonical).join(',')}]';
  return jsonEncode(v);
}

class CatalogTools {
  CatalogTools(
    this.owner,
    this.repository,
    this.actor,
    this.authorized,
    this.newId,
    this.consent,
    this.cycle, {
    this.notice,
    int Function()? clock,
  }) : _now = clock ?? _elapsed() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => expire());
  }
  static int Function() _elapsed() {
    final watch = Stopwatch()..start();
    return () => watch.elapsedMilliseconds;
  }

  final CatalogOwner owner;
  final DomainRepository repository;
  final McpActor actor;
  final bool Function() authorized;
  final String Function() newId;
  final CatalogConsent consent;
  final void Function(String)? notice;
  final SyncCycleView? Function() cycle;
  final int Function() _now;
  late final Timer _timer;
  final _history = <String, _Plan>{};
  _Plan? _active;
  CatalogSnapshot? _snapshot;
  String? _snapshotId, _filters;
  final _offsets = <String, int>{};
  int _deadline = 0;
  bool _closed = false;

  // Grant expiry, clock rollback and storage failures may throw. Timer and
  // dialog probes must fail closed even before the pipe reports disconnection.
  bool _live(_Plan p) {
    if (_closed || !identical(_active, p)) return false;
    try {
      return _now() < p.end &&
          authorized() &&
          owner.sameIdentity(p.snapshot, actor);
    } catch (_) {
      close();
      return false;
    }
  }

  void expire() {
    if (_closed) return;
    try {
      if (!authorized()) {
        close();
        return;
      }
      if (_deadline <= _now()) {
        _snapshot = null;
        _offsets.clear();
      }
      _history.removeWhere(
        (_, p) => _now() >= p.end || !owner.sameIdentity(p.snapshot, actor),
      );
      final p = _active;
      if (p != null && !_live(p)) _end(p, 'cancelled');
    } catch (_) {
      close();
    }
  }

  void close() {
    _closed = true;
    _timer.cancel();
    if (_active case final p?) _end(p, 'cancelled');
    _history.clear();
    _snapshot = null;
    _offsets.clear();
  }

  void _cancel(_Plan p) {
    final request =
        p.request ?? (p.phase == 'running' ? p.wizard?.lastRequest : null);
    if (!p.complete && request?.committed == null) {
      request?.cancel();
      p.wizard?.abort();
      _end(p, 'cancelled');
    }
  }

  void _localFailure(_Plan p, ImportController w) {
    final code = w.failureCode;
    if (code == null || code == 'CANCELLED') {
      _end(p, 'cancelled');
      return;
    }
    p.result = {'code': code};
    final message = w.message;
    _end(p, 'failed');
    if (message != null) notice?.call(message);
  }

  void _end(_Plan p, String phase, {bool release = true}) {
    if (!identical(p, _active)) return;
    p.phase = phase;
    _active = null;
    if (release) p.wizard?.close();
    p.wizard = null;
    p.request?.cancel();
    if (!_closed && p.end > _now()) {
      _history[p.id] = p;
      if (_history.length > 32) _history.remove(_history.keys.first);
    }
  }

  String _sync([int? generation]) => repository.read((r) {
    final s = r.syncState;
    return catalogSyncState(
      s.enabled,
      generation ?? s.syncGeneration,
      s.ackGeneration,
      cycle(),
    );
  });
  _Json _status(_Plan p, [int offset = 0]) {
    final rows = p.wizard?.rows ?? const <ImportRow>[];
    if (p.phase == 'preview' && (offset > rows.length || p.wizard!.stale))
      throw _conflict;
    return {
      'planId': p.id,
      'phase': p.phase,
      ...p.summary,
      ...p.result,
      if (p.phase == 'done') 'syncState': _sync(p.generation),
      if (p.phase == 'preview') ...{
        'items': [
          for (final r in rows.skip(offset).take(32))
            {
              'sourceIndex': r.index,
              'status': r.state.name,
              'reason': r.reason,
              'warnings': [
                for (final warning in r.source.warnings)
                  if (warning.reason == ImportReason.chooseLogin)
                    'CHOOSE_LOGIN'
                  else if (warning.reason == ImportReason.direct)
                    'DIRECT_ONLY',
              ],
              if (r.state != RowState.invalid) ...{
                'displayName': r.source.displayName,
                'host': r.source.host,
                if (r.username != null) 'username': r.username,
                if (r.port != null) 'port': r.port,
                'usernameSource': r.defaults.usernameSource.name,
                'portSource': r.defaults.portSource.name,
              },
            },
        ],
        'nextOffset': offset + 32 < rows.length ? offset + 32 : null,
      },
    };
  }

  Future<_Json> call(
    String name,
    _Json a,
    void Function(void Function()) guard, [
    WorkCancellation? signal,
  ]) async {
    expire();
    if (_closed) throw _conflict;
    // Reads are serialized by the command gate. Select and the transition
    // out of selected are synchronous after each read, including retries.
    final snap = await owner.readCatalog(actor);
    signal?.check();
    void bind(_Plan p) {
      signal?.listen(() {
        if (identical(p, _active)) _cancel(p);
      });
    }

    if (_closed || !authorized()) throw _conflict;
    guard(() {
      if (_closed || !authorized() || !owner.sameIdentity(snap, actor))
        throw _conflict;
    });
    final active = _active;
    if (name == 'catalog.read') return _read(a, snap);
    if (name == 'catalog.import') {
      for (final p in [
        if (active != null) active,
        ..._history.values.toList().reversed,
      ]) {
        if (p.args['requestId'] == a['requestId']) {
          if (p.args['source'] != a['source'] || !p.snapshot.sameAccount(snap))
            throw _conflict;
          return _status(p);
        }
      }
      if (active != null || owner.importing) throw _busy;
      final p = _active = _Plan(newId(), snap, a, _now() + 600000)
        ..phase = 'selecting';
      bind(p);
      unawaited(
        _local(
          p,
          source: CatalogImportSource.values.firstWhere(
            (s) => s.name.toLowerCase() == a['source'],
          ),
        ),
      );
      return _status(p);
    }
    if (name == 'catalog.plan') {
      if (active != null) throw _busy;
      if (_snapshotId != a['snapshotId'] ||
          _snapshot?.sameVersion(snap) != true)
        throw _conflict;
      final p = _plan(snap, a);
      _active = p;
      bind(p);
      return _status(p);
    }
    final id = a['planId'];
    if (name == 'catalog.select') {
      for (final p in [if (active != null) active, ..._history.values]) {
        if (p.oldId == id &&
            p.selection == _canonical(a) &&
            p.snapshot.sameAccount(snap))
          return _status(p);
      }
    }
    final p = active?.id == id ? active : _history[id];
    if (p == null || !p.snapshot.sameAccount(snap) || _now() >= p.end)
      throw _conflict;
    if (name == 'catalog.status') return _status(p, a['offset'] ?? 0);
    if (name == 'catalog.cancel') {
      _cancel(p);
      return _status(p);
    }
    if (name == 'catalog.commit' && p.phase != 'selected') {
      if (p.phase == 'preview' || p.phase == 'selecting') throw _conflict;
      return _status(p);
    }
    if (!p.snapshot.sameVersion(snap)) throw _conflict;
    if (name == 'catalog.select') return _select(p, a);
    bind(p);
    if (p.change == null) {
      if (p.creation != null && owner.importing) throw _busy;
      p.phase = 'approval';
      unawaited(_local(p));
    } else {
      p.phase = 'running';
      final request = p.request = snap.request()
        ..admitted = () => !_closed && _now() < p.end;
      try {
        final result = await owner.changeCatalog(actor, request, p.change!);
        if (!result.ok) throw result.error!;
        final change = p.change;
        _done(p, {
          if (change is SaveGroup || change is RemoveGroup)
            'groupId': result.value!.entityId,
          if (change is SaveTag || change is RemoveTag)
            'tagId': result.value!.entityId,
          'changedCount': p.plannedCount,
        });
      } catch (e) {
        if (identical(_active, p)) {
          p.result = {
            'code': e is OperationFailure ? e.code.wire : 'STORAGE_UNAVAILABLE',
          };
          _end(p, 'failed');
        }
        rethrow;
      }
    }
    return _status(p);
  }

  _Json _read(_Json a, CatalogSnapshot snap) {
    final filter = _canonical({...a}..remove('cursor'));
    final group = a['groupId'] as String?;
    final tags = _tags(a);
    if (group != null && a['ungrouped'] == true ||
        !snap.catalog.tags.keys.toSet().containsAll(tags))
      throw _invalid;
    final cursor = a['cursor'];
    if (cursor != null &&
        (_filters != filter || _snapshot?.sameVersion(snap) != true))
      throw _conflict;
    final offset = cursor == null ? 0 : (_offsets[cursor] ?? (throw _conflict));
    final c = snap.catalog;
    final rows = c.filter(
      owner.profilesFor(snap, actor),
      groupId: group,
      ungrouped: a['ungrouped'] ?? false,
      tagIds: tags,
      query: a['query'] ?? '',
    );
    if (cursor == null) {
      _snapshot = snap;
      _snapshotId = newId();
      _filters = filter;
      _deadline = _now() + 600000;
      _offsets.clear();
    }
    final next = offset + 50;
    String? token;
    if (next < rows.length) {
      token =
          _offsets.keys.where((k) => _offsets[k] == next).firstOrNull ??
          newId();
      _offsets[token] = next;
    }
    return {
      'snapshotId': _snapshotId,
      'catalogRevision': snap.catalogRevision,
      'profilesListRevision': snap.profilesListRevision,
      'syncState': _sync(),
      if (offset == 0) ...{
        'groups': c.sortedGroups.map((g) => g.toJson()).toList(),
        'tags': c.sortedTags.map((t) => t.toJson()).toList(),
      },
      'items': [
        for (final r in rows.skip(offset).take(50))
          {
            'profileId': r.profileId,
            'profileRevision': r.revision,
            'displayName': r.displayName,
            'host': r.host,
            'username': r.username,
            'port': r.port,
            'groupId': c.members[r.profileId]?.groupId,
            'tagIds': c.members[r.profileId]?.tagIds.toList() ?? <String>[],
          },
      ],
      'nextCursor': token,
    };
  }

  Set<String> _tags(_Json a, [String field = 'tagIds']) =>
      ((a[field] as List?) ?? []).cast<String>().toSet();
  _Plan _plan(CatalogSnapshot snap, _Json a) {
    final p = _Plan(newId(), snap, a, _now() + 600000);
    final c = snap.catalog;
    final String? group = a['groupId'], tag = a['tagId'];
    final action = a['action'];
    final warnings = <String>[];
    var affected = 0;
    var target = group ?? tag ?? a['name'] ?? '';
    switch (action) {
      case 'saveGroup':
        p.change = SaveGroup(
          id: group,
          name: a['name'],
          parentId: a['parentId'],
          username: a['username'],
          port: a['port'],
        );
        if (group != null) {
          final branch = c.subtree(group);
          affected = c.members.values
              .where((m) => branch.contains(m.groupId))
              .length;
          warnings.add('EXISTING_LOGINS_UNCHANGED');
        }
      case 'removeGroup':
        p.change = RemoveGroup(group!, confirmed: true);
        warnings.add('PROFILES_UNGROUPED');
      case 'saveTag':
        p.change = SaveTag(id: tag, name: a['name']);
        if (tag != null)
          affected = c.members.values
              .where((m) => m.tagIds.contains(tag))
              .length;
      case 'removeTag':
        p.change = RemoveTag(tag!, confirmed: true);
        warnings.add('TAG_UNASSIGNED');
      case 'assign':
        if ((a['groupMode'] == 'set') != (group != null)) throw _invalid;
        final ids = <String>[];
        for (final row in a['profiles']) {
          if (snap.profileRevisions[row['profileId']] != row['profileRevision'])
            throw _conflict;
          ids.add(row['profileId']);
        }
        target = ids.join(',');
        p.change = AssignProfiles(
          profileIds: ids,
          replaceGroup: a['groupMode'] != 'keep',
          groupId: group,
          add: _tags(a, 'addTagIds'),
          remove: _tags(a, 'removeTagIds'),
        );
      case 'createWithAssignment':
        final d = c.resolve(
          groupId: group,
          username: a['username'],
          port: a['port'],
        );
        if (d.username == null || !_tags(a).every(c.tags.containsKey))
          throw _invalid;
        if (snap.profileRevisions.length >= 1000)
          throw const OperationFailure(FailureCode.resourceExhausted);
        validateProfileValues(
          displayName: a['displayName'],
          host: a['host'],
          username: d.username!,
          port: d.port,
        );
        p.creation = ImportCandidate(
          sourceIndex: 1,
          displayName: a['displayName'],
          host: a['host'],
          username: a['username'],
          port: a['port'],
        );
        p.summary = {
          'username': d.username,
          'port': d.port,
          'usernameSource': d.usernameSource.name,
          'portSource': d.portSource.name,
        };
        target = a['host'];
        affected = 1;
        warnings.add('LOCAL_INPUT_REQUIRED');
      default:
        throw _invalid;
    }
    if (p.change case final change?) {
      final next = owner.preview(snap, change);
      final count = snap.profileRevisions.keys.where((id) {
        final x = c.members[id], y = next.members[id];
        return x?.groupId != y?.groupId || !setEquals(x?.tagIds, y?.tagIds);
      }).length;
      if (change is AssignProfiles ||
          change is RemoveGroup ||
          change is RemoveTag)
        affected = count;
      p.plannedCount = change is AssignProfiles
          ? count
          : c.payload == next.payload
          ? 0
          : 1;
    }
    p.summary.addAll({
      'action': action,
      'target': target,
      'affectedCount': affected,
      'warnings': warnings,
    });
    return p;
  }

  _Json _select(_Plan p, _Json a) {
    if (p.phase != 'preview' || p.wizard!.stale) throw _conflict;
    final w = p.wizard!;
    w.clearSelection();
    w.place(a['groupId'], _tags(a));
    w.editDefaults(
      username: a['username'] ?? '',
      port: a['port']?.toString() ?? '',
    );
    for (final r in w.rows) {
      if (w.overrideFor(r.index) != (username: '', port: ''))
        w.editRow(r.index, username: '', port: '');
    }
    final rows = a['rows'] as List;
    for (final r in rows) {
      w.editRow(
        r['sourceIndex'],
        username: r['username'] ?? '',
        port: r['port']?.toString() ?? '',
      );
    }
    for (final r in rows) {
      w.select(r['sourceIndex'], true);
    }
    if (!w.canConfirm || w.selected.length != rows.length) throw _invalid;
    final selected = _Plan(newId(), p.snapshot, p.args, p.end)
      ..oldId = p.id
      ..selection = _canonical(a)
      ..wizard = w
      ..summary = {
        'action': 'import',
        'affectedCount': rows.length,
        'target': w.rows
            .where((r) => w.selected.contains(r.index))
            .map((r) => r.address)
            .join(', '),
        'warnings': ['LOCAL_INPUT_REQUIRED'],
      };
    _active = selected;
    return _status(selected);
  }

  void _done(_Plan p, _Json fields, {bool release = true}) {
    if (!_live(p)) throw _conflict;
    final saved = p.request?.committed ?? (throw _conflict);
    p.generation = saved.generation;
    p.result = {
      ...fields,
      'catalogRevision': saved.catalog,
      'profilesListRevision': saved.profiles,
    };
    _end(p, 'done', release: release);
  }

  Future<void> _local(_Plan p, {CatalogImportSource? source}) async {
    try {
      final w = p.wizard ?? await owner.openImport(actor);
      if (!_live(p)) {
        w.close();
        return;
      }
      p.wizard = w;
      if (!p.snapshot.sameVersion(w.snapshot) || w.stale) throw _conflict;
      if (source != null) {
        if (source == CatalogImportSource.putty && !w.supportsPutty)
          throw _invalid;
        if (!await consent(actor.clientId, w, source, () => _live(p)) ||
            !_live(p)) {
          _end(p, 'cancelled');
          return;
        }
        await w.load(source);
        if (!_live(p)) return;
        if (w.rows.isEmpty) {
          _localFailure(p, w);
          return;
        }
        p.phase = 'preview';
        return;
      }
      w.admitted = () => !_closed && _now() < p.end;
      if (p.creation case final row?) {
        w.prepareCreation(p.id, row, p.args['groupId'], _tags(p.args));
      } else {
        w.confirmation(AuthKind.password);
      }
      if (w.plan == null) throw _conflict;
      void observe() {
        if (w.busy && identical(p, _active)) p.phase = 'running';
      }

      w.addListener(observe);
      try {
        await consent(actor.clientId, w, null, () => _live(p));
      } finally {
        await w.settleConfirmation();
        w.removeListener(observe);
      }
      if (!_live(p)) return;
      p.request = w.lastRequest;
      if (w.imported.isEmpty) {
        _localFailure(p, w);
        return;
      }
      final ids = w.imported;
      if (p.creation != null) {
        _done(p, {
          'changedCount': 1,
          'profileId': ids.values.single,
          'profileRevision': 1,
        });
      } else {
        final more =
            !w.stale &&
            w.capacity > 0 &&
            w.rows.any(
              (r) =>
                  !ids.containsKey(r.index) &&
                  (r.state == RowState.ready ||
                      r.state == RowState.missing ||
                      r.state == RowState.duplicate &&
                          (r.source.username == null || r.source.port == null)),
            );
        final next = more ? _Plan(newId(), w.snapshot, p.args, p.end) : null;
        _done(p, {
          'changedCount': ids.length,
          'items': [
            for (final e in ids.entries)
              {'sourceIndex': e.key, 'profileId': e.value},
          ],
          'nextPreviewId': next?.id,
          'refreshFailed': w.stale,
        }, release: !more);
        if (next != null)
          _active = next
            ..wizard = w
            ..phase = 'preview';
      }
    } catch (e) {
      p.result = {'code': e is OperationFailure ? e.code.wire : 'CONFLICT'};
      _end(p, 'failed');
    }
  }
}
