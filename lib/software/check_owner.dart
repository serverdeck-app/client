import 'dart:convert';

import '../domain/actor.dart';
import '../operations/models.dart';
import '../operations/operation_output.dart';
import '../operations/operation_store.dart';
import '../storage/domain_repository.dart';
import '../storage/records.dart';
import 'software_owner.dart';

typedef _Json = Map<String, dynamic>;
const _conflict = OperationException('REVISION_CONFLICT');
const _timeout = 7200000;
const _chain = [
  'checking',
  'detected',
  'verified',
  'planned',
  'installing',
  'installed',
  'healthy',
  'recorded',
];
const _versions = [
  'installedVersion',
  'runningVersion',
  'availableVersion',
  'releaseSource',
  'installationMethod',
];
String? _time(int? n) => n == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(n, isUtc: true).toIso8601String();

bool _validSource(String text) {
  // A single public reference, never a request, signed link or document.
  if (!RegExp(r'^[\p{L}\p{M}\p{N} ._~+()/@:-]+$', unicode: true).hasMatch(text))
    return false;
  final source = text.replaceFirst(RegExp(r'@sha256:[a-fA-F0-9]{64}$'), '');
  if (source.isEmpty || source.contains('@')) return false;
  // Match a field delimiter or actual header whitespace. Punctuation inside
  // a repository name is not a delimiter between a secret and its value.
  final header = RegExp(
    r'(?:^|\s)(?:basic|bearer|digest|negotiate|ntlm)\s+',
    caseSensitive: false,
  );
  if (header.hasMatch(source)) return false;
  final field = RegExp(
    r'(?:authorization|cookie|token|secret|password|passwd|pwd|username|user|credentials?|(?:^|api|access|auth|private|secret|public|client|ssh|signing|encryption)key|signature|sessionid)$',
    caseSensitive: false,
  );
  for (final match in RegExp(r'([A-Za-z0-9_.-]+)\s*:').allMatches(source)) {
    final name = match[1]!;
    if (field.hasMatch(name.replaceAll(RegExp(r'[_.-]'), '')) ||
        RegExp(r'[_\-.]key$', caseSensitive: false).hasMatch(name))
      return false;
  }
  if (source.contains('://')) {
    final uri = Uri.tryParse(source);
    return uri != null &&
        uri.hasAuthority &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        !source.contains(' ');
  }
  return !source.contains(':') ||
      RegExp(r'^[a-z0-9][a-z0-9._-]*:[A-Za-z0-9_][A-Za-z0-9_.-]*$')
          .hasMatch(source) ||
      RegExp(
        r'^[a-zA-Z0-9._-]+(?::[0-9]+)?(?:/[a-zA-Z0-9._-]+)+(?::[a-zA-Z0-9._-]+)?$',
      ).hasMatch(source);
}

void _health(_Json facts, bool service) {
  final installed = facts['installedVersion'];
  if (installed == null ||
      installed != facts['availableVersion'] ||
      facts['restartRequired'] is! bool ||
      (service && facts['runningVersion'] != installed) ||
      (facts['healthStatus'] != 'healthy' &&
          (service || facts['healthStatus'] != 'notApplicable')))
    throw _conflict;
}

/// Only explicit facts from this attempt may justify a positive transition.
_Json _transition(
  _Json a,
  CheckRecord? old,
  _Json previous,
  bool service,
  int now,
) {
  final state = a['state'] as String,
      reason = a['blockedReason'],
      last = old?.stages.last.state;
  final input = a['observation'] as _Json?;
  if ((state == 'blocked') != (reason != null) ||
      (state == 'installed') != (a['operationId'] != null))
    throw _conflict;
  if (state == 'installing' ||
      (state == 'unchanged'
          ? last != 'checking'
          : state == 'blocked'
          ? last == null
          : _chain.indexOf(state) != (old?.stages.length ?? 0) ||
                last != (old == null ? null : _chain[old.stages.length - 1])))
    throw _conflict;
  final facts = state == 'checking'
      ? <String, dynamic>{
          for (final k in _versions) k: null,
          'healthStatus': 'unknown',
          'restartRequired': null,
          'lastCheckedAt': now,
          'lastUpdatedAt': previous['lastUpdatedAt'],
        }
      : _Json.of(previous);
  final required = <String>{};
  final optional = <String>{};
  const health = {'restartRequired', 'healthStatus'};
  final negative = reason == 'HEALTH' || reason == 'RESTART';
  switch (state) {
    case 'detected':
      required.addAll(['availableVersion', 'releaseSource']);
    case 'planned':
      required.add('installationMethod');
    case 'installed':
      required.add('installedVersion');
      facts['lastUpdatedAt'] = now;
    case 'healthy':
    case 'unchanged':
      if (state == 'unchanged')
        required.addAll([
          'installedVersion',
          'availableVersion',
          'releaseSource',
        ]);
      required.addAll(health);
      (service ? required : optional).add('runningVersion');
    case 'blocked':
      if (negative) {
        if (last != 'checking' && last != 'installed') throw _conflict;
        required.addAll([...health, 'installedVersion', 'runningVersion']);
      }
  }
  if ((input == null) != required.isEmpty) throw _conflict;
  if (input != null) {
    if (!required.every(input.containsKey) ||
        input.keys.any((k) => !required.contains(k) && !optional.contains(k)))
      throw _conflict;
    for (final k in _versions.where(input.containsKey)) {
      final v = input[k];
      if (v == null && (negative || optional.contains(k))) continue;
      if (v is! String || v.isEmpty || v.trim() != v || v.runes.length > 256)
        throw _conflict;
      if (k == 'releaseSource') {
        try {
          if (!_validSource(v)) throw _conflict;
        } on ArgumentError {
          throw _conflict;
        } on FormatException {
          throw _conflict;
        }
      }
    }
    facts.addAll(input);
  }
  if (state == 'installed' &&
      facts['installedVersion'] != facts['availableVersion'])
    throw _conflict;
  if (state == 'healthy' || state == 'unchanged' || state == 'recorded')
    _health(facts, service);
  if (negative) {
    final mismatch =
        facts['runningVersion'] != null &&
        facts['installedVersion'] != null &&
        facts['runningVersion'] != facts['installedVersion'];
    if (!{'unhealthy', 'unknown'}.contains(facts['healthStatus']) ||
        mismatch && facts['healthStatus'] != 'unhealthy' ||
        reason == 'RESTART' && facts['restartRequired'] != true)
      throw _conflict;
  }
  return facts;
}

final class CheckOwner {
  CheckOwner(this.store, this.software, this.authorize);
  final OperationStore store;
  final SoftwareOwner software;
  final void Function(McpActor) authorize;

  void guard(McpActor actor, String profile) {
    authorize(actor);
    if (!store.ready) throw const OperationException('STORAGE_UNAVAILABLE');
    if (store.repository.read((r) => r.profile(profile)) == null)
      throw const OperationException('PROFILE_NOT_FOUND');
  }

  bool _live(CheckRecord c) =>
      c.endedAt == null ||
      c.endedAt! > store.utcNow() - OperationStore.retentionMs;
  bool _mine(CheckRecord c, McpActor actor) =>
      (c.clientId, c.grantVersion) == grantOf(actor);
  bool _bound(CheckRecord c, OperationRecord op) =>
      c.checkId == op.checkId &&
      op.kind == 'exec' &&
      !op.targetChanged &&
      op.profileId == c.profileId &&
      c.clientId == op.clientId &&
      c.grantVersion == op.grantVersion;
  bool _current(DomainRead r, CheckRecord c) {
    final profile = r.profile(c.profileId);
    if (profile == null || profile.connectionRevision != c.connectionRevision)
      return false;
    if (c.cardId == null) return c.expectedRevision == null;
    final card = r.softwareCard(c.cardId!);
    return card != null &&
        card.profileId == c.profileId &&
        card.revision == c.expectedRevision &&
        card.endpointId == profile.endpointId;
  }

  bool _active(DomainRead r, CheckRecord c, OperationRecord op) =>
      c.endedAt == null &&
      _bound(c, op) &&
      _current(r, c) &&
      c.stages.last.at > store.utcNow() - _timeout &&
      r.latestObservation(c.profileId, c.cardId)?.ordinal ==
          c.stages.last.ordinal;

  void link(DomainTransaction r, OperationRecord op) {
    final c = r.updateCheck(op.checkId!);
    if (c == null ||
        !_active(r, c, op) ||
        c.stages.length != 4 ||
        c.stages.last.state != 'planned' ||
        c.stages.last.operationId != null)
      throw _conflict;
    r.appendCheck(
      c,
      CheckStage()
        ..state = 'installing'
        ..operationId = op.operationId
        ..at = store.utcNow()
        ..protectedFacts = c.stages.last.protectedFacts.toList(),
    );
  }

  bool dispatchable(OperationRecord op) => store.repository.read((r) {
    final c = r.updateCheck(op.checkId!);
    return c != null &&
        _active(r, c, op) &&
        c.stages.last.state == 'installing' &&
        c.stages.last.operationId == op.operationId;
  });

  Future<_Json> observation(
    String id,
    List<int> bytes,
    String state,
    String? reason,
  ) async {
    final f = await store.readFacts(id, bytes);
    return {
      ...f,
      'lastCheckedAt': _time(f['lastCheckedAt'] as int?),
      'lastUpdatedAt': _time(f['lastUpdatedAt'] as int?),
      'updateState': state,
      'blockedReason': reason,
    };
  }

  Future<_Json?> local(
    UiActor actor,
    String profile,
    String? card,
    int? revision,
  ) async {
    ObservationRecord? snapshot() => store.repository.read((r) {
      final obs = r.latestObservation(profile, card);
      if (obs == null ||
          obs.cardRevision != revision ||
          r.profile(profile) == null ||
          card != null && r.softwareCard(card)?.revision != revision)
        return null;
      return obs;
    });
    final row = await software.gate.prepare(actor, (ctx) => ctx.read(snapshot));
    if (row == null) return null;
    if (!store.ready) throw const OperationException('STORAGE_UNAVAILABLE');
    final facts = await observation(
      row.checkId,
      row.protectedFacts,
      row.state,
      row.blockedReason,
    );
    return software.gate.prepare(
      actor,
      (ctx) =>
          ctx.read(() => snapshot()?.ordinal == row.ordinal ? facts : null),
    );
  }

  Future<_Json> _view(CheckRecord c, int seq) async {
    final stage = c.stages[seq - 1];
    return {
      'profileId': c.profileId,
      'cardId': c.cardId,
      'checkId': c.checkId,
      'sequence': seq,
      'state': stage.state,
      'createdAt': _time(c.createdAt),
      'at': _time(stage.at),
      'expectedRevision': c.expectedRevision,
      'observation': await observation(
        c.checkId,
        stage.protectedFacts,
        stage.state,
        stage.blockedReason,
      ),
      'operationId': stage.operationId,
      'blockedReason': stage.blockedReason,
    };
  }

  CheckRecord? _existing(DomainRead r, McpActor actor, _Json a, int now) {
    final id = a['checkId'] as String;
    final c = r.updateCheck(id);
    final through = now - OperationStore.retentionMs;
    if (c == null || c.endedAt != null && c.endedAt! <= through) {
      final guard = r.historyGuard(checkGuardKey(id));
      if (guard != null && guard.endedAt > through) throw _conflict;
      return null;
    }
    if (!_mine(c, actor) ||
        c.profileId != a['profileId'] ||
        c.cardId != a['cardId'] ||
        a.containsKey('expectedRevision') &&
            c.expectedRevision != a['expectedRevision'])
      throw _conflict;
    return c;
  }

  void _proof(
    DomainRead r,
    CheckRecord c,
    List<_Json> snapshots,
    bool service,
  ) {
    final id = c.stages.last.operationId;
    final op = id == null ? null : r.operation(id);
    if (op == null ||
        !_bound(c, op) ||
        op.state != 'completed' ||
        op.exitCode != 0)
      throw _conflict;
    if (snapshots.isEmpty) return;
    if (snapshots.length != 7 || c.stages.length != 7) throw _conflict;
    for (var i = 0; i < 7; i++) {
      final stage = c.stages[i];
      if (stage.state != _chain[i] || stage.operationId != (i >= 4 ? id : null))
        throw _conflict;
    }
    final release = snapshots[1],
        installed = snapshots[5],
        healthy = snapshots[6];
    for (var i = 1; i < 7; i++) {
      final f = snapshots[i];
      if (f['availableVersion'] == null ||
          f['availableVersion'] != release['availableVersion'] ||
          f['releaseSource'] == null ||
          f['releaseSource'] != release['releaseSource'] ||
          i >= 3 &&
              (f['installationMethod'] == null ||
                  f['installationMethod'] !=
                      snapshots[3]['installationMethod']))
        throw _conflict;
    }
    if (installed['installedVersion'] != release['availableVersion'] ||
        healthy['installedVersion'] != installed['installedVersion'])
      throw _conflict;
    _health(healthy, service);
  }

  Future<_Json> report(
    McpActor actor,
    _Json a, {
    void Function(bool Function())? retainStageCheck,
  }) async {
    final p = a['profileId'] as String,
        cardId = a['cardId'] as String?,
        id = a['checkId'] as String;
    final seq = a['sequence'] as int, state = a['state'] as String;
    guard(actor, p);
    Future<_Json> reply(CheckRecord check) async {
      // The public UUID can be reused after expiry. Only the same stage
      // ordinal (not the journal's global position) identifies this reply.
      final ordinal = check.stages[seq - 1].ordinal;
      bool retained() => store.repository.read((r) {
        final current = r.updateCheck(id);
        return current != null &&
            _live(current) &&
            _mine(current, actor) &&
            current.profileId == p &&
            current.cardId == cardId &&
            current.stages.length >= seq &&
            current.stages[seq - 1].ordinal == ordinal;
      });

      final value = await _view(check, seq);
      guard(actor, p);
      if (!retained()) throw _conflict;
      retainStageCheck?.call(retained);
      return value;
    }

    final hash = store.digest('check-report', a);
    final read = store.repository.read(
      (r) => (
        old: _existing(r, actor, a, store.utcNow()),
        prior: r.latestObservation(p, cardId),
        card: cardId == null ? null : r.softwareCard(cardId),
        target: r.profile(p)!,
        trust: r.endpoint(r.profile(p)!.endpointId),
      ),
    );
    final old = read.old, prior = read.prior;
    if (old != null && seq <= old.stages.length) {
      if (old.stages[seq - 1].fingerprint != hash) throw _conflict;
      return reply(old);
    }
    if (seq != (old?.stages.length ?? 0) + 1 ||
        old?.endedAt != null ||
        cardId == null && a.containsKey('expectedRevision') ||
        cardId != null && seq == 1 && a['expectedRevision'] == null)
      throw _conflict;
    if (old != null && old.stages.last.at <= store.utcNow() - _timeout) {
      await store.sweepChecks();
      throw _conflict;
    }
    final proof = <_Json>[];
    if (state == 'recorded' && old != null) {
      for (final stage in old.stages) {
        proof.add(await store.readFacts(id, stage.protectedFacts));
      }
    }
    final previous = proof.isNotEmpty
        ? proof.last
        : old != null
        ? await store.readFacts(id, old.stages.last.protectedFacts)
        : prior != null
        ? await store.readFacts(prior.checkId, prior.protectedFacts)
        : <String, dynamic>{};
    final at = store.utcNow();
    final facts = _transition(
      a,
      old,
      previous,
      read.card?.service?.isNotEmpty == true,
      at,
    );
    final protected = await store.protectFacts(id, facts);
    guard(actor, p);
    final result = await software.gate.prepare<Object>(
      actor,
      (ctx) => store.repository.write<Object>((r) {
        try {
          guard(actor, p);
          final now = store.utcNow();
          r.pruneHistoryGuards(now - OperationStore.retentionMs);
          r.pruneChecks(now - OperationStore.retentionMs);
          final current = _existing(r, actor, a, now);
          if (current != null && seq <= current.stages.length) {
            return current.stages[seq - 1].fingerprint == hash
                ? current
                : _conflict;
          }
          if (current?.stages.last.ordinal != old?.stages.last.ordinal ||
              current?.endedAt != null)
            return _conflict;
          if (current == null) {
            r.sweepChecks(now);
            if (r
                .updateChecks(profileId: p, activeOnly: true)
                .any((c) => c.cardId == cardId))
              return const OperationException('CONFLICT');
          } else if (current.stages.last.at <= now - _timeout) {
            r.blockCheck(current, 'REPORT_TIMEOUT', at: now);
            return _conflict;
          }
          final c =
              current ??
              (CheckRecord()
                ..profileId = p
                ..cardId = cardId
                ..clientId = actor.clientId
                ..grantVersion = actor.grantVersion
                ..checkId = id
                ..createdAt = at
                ..expectedRevision = a['expectedRevision'] as int?
                ..connectionRevision = read.target.connectionRevision);
          final target = r.profile(p)!;
          final trust = r.endpoint(target.endpointId);
          if (trust?.trustRevision != read.trust?.trustRevision ||
              trust?.acceptedFingerprint != read.trust?.acceptedFingerprint ||
              target.endpointId != read.target.endpointId ||
              target.username != read.target.username ||
              !_current(r, c) ||
              r.latestObservation(p, cardId)?.ordinal != prior?.ordinal ||
              at <= now - _timeout)
            return _conflict;
          final card = cardId == null ? null : r.softwareCard(cardId);
          final linked = current?.stages.last.operationId;
          if (state == 'installed' && linked != a['operationId'])
            return _conflict;
          if ({'installed', 'healthy', 'recorded'}.contains(state))
            _proof(r, c, proof, card?.service?.isNotEmpty == true);
          if (card != null && (state == 'recorded' || state == 'unchanged')) {
            if (!software.recordCheckedVersion(
              r,
              actor,
              card,
              facts['installedVersion'] as String,
            )) {
              r.blockCheck(c, 'CARD_LIMIT', at: now);
              return _conflict;
            }
          }
          if (current == null && !r.makeCheckRoom())
            return const OperationException('RESOURCE_EXHAUSTED');
          r.appendCheck(
            c,
            CheckStage()
              ..state = state
              ..at = at
              ..fingerprint = hash
              ..operationId = linked
              ..blockedReason = a['blockedReason'] as String?
              ..protectedFacts = protected,
            cardRevision: card?.revision,
          );
          return c;
        } on OperationException catch (error) {
          return error;
        }
      }),
    );
    if (result is OperationException) throw result;
    return reply(result as CheckRecord);
  }

  Future<_Json> localHistory(
    UiActor actor,
    String profile,
    String? card,
    String? cursor,
  ) async {
    void check() {
      if (!store.ready) throw const OperationException('STORAGE_UNAVAILABLE');
      if (store.repository.read((r) => r.profile(profile)) == null)
        throw const OperationException('PROFILE_NOT_FOUND');
    }

    await software.gate.prepare(actor, (ctx) => ctx.read(check));
    late bool Function() retained;
    final page = await _page(
      actor,
      {'profileId': profile, 'cardId': card, 'cursor': cursor, 'limit': 10},
      check,
      (verify) => retained = verify,
    );
    await software.gate.prepare(actor, (ctx) => ctx.read(check));
    if (!retained()) throw const OperationException('HISTORY_GAP');
    return page;
  }

  Future<_Json> history(
    McpActor actor,
    _Json a, {
    void Function(bool Function())? retainPageCheck,
  }) => _page(
    actor,
    a,
    () => guard(actor, a['profileId'] as String),
    retainPageCheck,
  );

  Future<_Json> _page(
    Actor actor,
    _Json a,
    void Function() check,
    void Function(bool Function())? retainPageCheck,
  ) async {
    final profile = a['profileId'] as String;
    check();
    final cursors = OperationCursors(store, actor.ownerEpoch),
        grant = actor is McpActor ? grantOf(actor) : ('', 0);
    final selection = {
      'tool': 'updates.history',
      'profileId': profile,
      'cardId': a['cardId'],
      'checkId': a['checkId'],
    };
    final cursor = a['cursor'] as String?;
    final pos = cursor == null
        ? null
        : cursors.decode(cursor, grant, selection);
    final limit = a['limit'] as int? ?? 20;
    final rotation = store.checkRotation;
    if (pos != null && pos[4] != rotation)
      throw const OperationException('HISTORY_GAP');
    final (top, rows) = store.repository.read(
      (r) => (
        pos == null ? r.security.checkSequence ?? 0 : pos[0] as int,
        r
            .updateChecks(profileId: profile)
            .where(
              (c) =>
                  (actor is UiActor || actor is McpActor && _mine(c, actor)) &&
                  _live(c) &&
                  (a['cardId'] == null || a['cardId'] == c.cardId) &&
                  (a['checkId'] == null || a['checkId'] == c.checkId),
            )
            .toList(),
      ),
    );
    rows.sort(
      (x, y) => x.createdAt == y.createdAt
          ? y.checkId.compareTo(x.checkId)
          : y.createdAt.compareTo(x.createdAt),
    );
    // Keep only the identities of returned stages. A UUID may be reused at
    // the expiry boundary without advancing the capacity rotation counter.
    final stages = <(String, String?), Map<int, int>>{};
    bool retained() => store.repository.read((r) {
      if ((r.security.checkRotation ?? 0) != rotation) return false;
      for (final entry in stages.entries) {
        final current = r.updateCheck(entry.key.$1);
        if (current == null ||
            !_live(current) ||
            current.profileId != profile ||
            current.cardId != entry.key.$2 ||
            actor is McpActor && !_mine(current, actor))
          return false;
        for (final stage in entry.value.entries) {
          if (current.stages.length <= stage.key ||
              current.stages[stage.key].ordinal != stage.value)
            return false;
        }
      }
      return true;
    });
    final items = <_Json>[];
    var budget = 1024 * 1024 - 16384;
    String? next;
    bool more = false;
    outer:
    for (final c in rows) {
      for (var seq = c.stages.length; seq > 0; seq--) {
        if (c.stages[seq - 1].ordinal > top) continue;
        if (pos != null &&
            (c.createdAt > (pos[1] as int) ||
                c.createdAt == pos[1] &&
                    (c.checkId.compareTo(pos[2] as String) > 0 ||
                        c.checkId == pos[2] && seq >= (pos[3] as int))))
          continue;
        if (items.length >= limit) {
          more = true;
          break outer;
        }
        check();
        final item = await _view(c, seq);
        final json = jsonEncode(item);
        budget -=
            utf8.encode(json).length + utf8.encode(jsonEncode(json)).length + 4;
        if (budget < 0) break outer;
        items.add(item);
        (stages[(c.checkId, c.cardId)] ??= {})[seq - 1] =
            c.stages[seq - 1].ordinal;
        next = cursors.encode(grant, selection, [
          top,
          c.createdAt,
          c.checkId,
          seq,
          rotation,
        ]);
      }
    }
    check();
    if (!retained()) throw const OperationException('HISTORY_GAP');
    retainPageCheck?.call(retained);
    return {'items': items, 'nextCursor': more || budget < 0 ? next : null};
  }
}
