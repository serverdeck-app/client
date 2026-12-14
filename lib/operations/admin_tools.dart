import 'dart:convert';

import '../domain/actor.dart';
import '../journals/journal_models.dart';
import '../journals/journal_owner.dart';
import '../monitoring/monitoring_models.dart';
import '../monitoring/monitoring_owner.dart';
import '../runtime/owned_work.dart';
import 'models.dart';
import 'operation_output.dart';
import 'operation_owner.dart';
import 'operation_store.dart';

typedef _Json = Map<String, Object?>;
String? _utc(int? ms) => ms == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();

final class AdminTools {
  AdminTools(this.commands, this.journals, this.monitoring);
  final OperationOwner commands;
  final JournalsOwner journals;
  final MonitoringOwner monitoring;
  OperationCursors get _cursors =>
      OperationCursors(commands.store, commands.actors.ownerEpoch);

  // Keep only the identity fence in a delayed response, never the source text.
  void Function() fence(McpActor actor, String profile, String? source) {
    commands.checkReader(actor);
    final repo = commands.store.repository;
    final target = repo.read((r) => r.profile(profile));
    if (target == null) throw const OperationException('PROFILE_NOT_FOUND');
    final trust = repo.read(
      (r) => r.endpoint(target.endpointId)?.trustRevision,
    );
    void verify() {
      commands.checkReader(actor);
      repo.read((r) {
        final p = r.profile(profile);
        if (p == null ||
            p.connectionRevision != target.connectionRevision ||
            p.endpointId != target.endpointId ||
            p.username != target.username ||
            r.endpoint(p.endpointId)?.trustRevision != trust)
          throw const OperationException('TARGET_CHANGED');
        if (source != null) {
          final s = r.journalSource(source);
          if (s == null ||
              s.profileId != profile ||
              s.connectionRevision != p.connectionRevision)
            throw const OperationException('NOT_FOUND');
        }
      });
    }

    verify();
    return verify;
  }

  _Json _page(McpActor actor, _Json args, _Json selection, List<_Json> rows) {
    final grant = grantOf(actor);
    final cursor = args['cursor'] as String?;
    final pos = cursor == null
        ? null
        : _cursors.decode(cursor, grant, selection);
    final digest = commands.store.digest('admin.page', {
      'data': jsonEncode(rows),
    });
    if (pos != null && pos[0] != digest)
      throw const OperationException('HISTORY_GAP');
    final start = pos == null ? 0 : pos[1] as int;
    final page = rows.skip(start).take(args['limit'] as int? ?? 20).toList();
    final end = start + page.length;
    return {
      'items': page,
      'nextCursor': end == rows.length
          ? null
          : _cursors.encode(grant, selection, [digest, end]),
    };
  }

  Future<_Json> file(
    McpActor actor,
    _Json args,
    WorkCancellation signal,
    void Function(void Function()) capture,
  ) async {
    final profile = args['profileId'] as String;
    final target = fence(actor, profile, null);
    final binding = commands.port.bindCommand(actor, profile);
    void guard() {
      target();
      binding.check();
    }

    final row = await commands.readFile(actor, binding, args, signal);
    guard();
    capture(guard);
    return row;
  }

  Future<_Json> services(
    McpActor actor,
    _Json args,
    WorkCancellation signal,
    void Function(void Function()) capture,
  ) async {
    final profile = args['profileId'] as String;
    final target = fence(actor, profile, null);
    final binding = commands.port.bindCommand(actor, profile);
    void guard() {
      target();
      binding.check();
    }

    final unit = args['unit'] as String?;
    final rows = await commands.serviceList(actor, binding, unit, signal);
    guard();
    capture(guard);
    return _page(actor, args, {
      'tool': 'services.list',
      'profile': profile,
      'unit': unit,
      'revision': commands.store.repository.read(
        (r) => r.profile(profile)!.connectionRevision,
      ),
    }, rows);
  }

  _Json metrics(McpActor actor, _Json args) {
    final id = args['profileId'] as String;
    final revision = commands.store.repository.read(
      (r) => r.profile(id)!.connectionRevision,
    );
    final history = args['history'] == true;
    final rows = <_Json>[];
    void add(MetricKind k, double? value, int? at, String? reason) {
      rows.add({
        'kind': k.name,
        'percent': value,
        'at': _utc(at),
        'reason': value == null ? reason ?? 'sourceUnavailable' : null,
      });
    }

    if (history) {
      final selection = {
        'tool': 'metrics.current',
        'profile': id,
        'revision': revision,
        'history': true,
      };
      final cursor = args['cursor'] as String?;
      final position = cursor == null
          ? null
          : _cursors.decode(cursor, grantOf(actor), selection);
      final saved = monitoring.savedHistory(id, revision);
      String key(int i) => commands.store.digest('metric.point', {
        'at': saved[i].utcMs,
        'segment': saved[i].segment,
      });
      // Fence by append order before sorting. A clock rollback can give
      // newly committed points earlier UTC timestamps than the first page.
      int end = saved.length;
      if (position != null) {
        while (end > 0 && key(end - 1) != position[0]) {
          end--;
        }
        if (end == 0) throw const OperationException('HISTORY_GAP');
      }
      final points = saved.take(end).toList().reversed.toList()
        ..sort((a, b) {
          final order = b.utcMs.compareTo(a.utcMs);
          return order == 0 ? b.segment.compareTo(a.segment) : order;
        });
      for (final p in points) {
        add(MetricKind.cpu, p.cpu, p.utcMs, null);
        add(MetricKind.memory, p.memory, p.utcMs, null);
        add(MetricKind.disk, p.disk, p.utcMs, null);
      }
      final digest = commands.store.digest('metrics.history', {
        'data': jsonEncode(rows),
      });
      if (position != null && position[1] != digest)
        throw const OperationException('HISTORY_GAP');
      final start = position == null ? 0 : position[2] as int;
      final page = rows.skip(start).take(args['limit'] as int? ?? 20).toList();
      final offset = start + page.length;
      return {
        'items': page,
        'nextCursor': offset == rows.length
            ? null
            : _cursors.encode(grantOf(actor), selection, [
                key(end - 1),
                digest,
                offset,
              ]),
      };
    } else {
      final snap = monitoring.snapshot(id);
      final now = monitoring.now;
      for (final k in MetricKind.values) {
        final value = snap.readings[k]!;
        final same = snap.connectionRevision == revision;
        final fresh = same && value.isFresh(now);
        add(
          k,
          fresh ? value.percent : null,
          same ? value.displayAt : null,
          same
              ? value.reason?.name ?? 'stale'
              : snap.statusReason?.name ?? 'waiting',
        );
      }
    }
    return _page(actor, args, {
      'tool': 'metrics.current',
      'profile': id,
      'revision': revision,
      'history': history,
    }, rows);
  }

  Future<_Json> read(
    McpActor actor,
    String name,
    _Json a,
    WorkCancellation signal,
    void Function() check,
  ) async {
    try {
      check();
      if (name == 'metrics.current') return metrics(actor, a);
      final profile = a['profileId'] as String,
          source = a['sourceId'] as String?;
      final revision = commands.store.repository.read(
        (r) => r.profile(profile)!.connectionRevision,
      );
      final selection = {
        'tool': name,
        'profile': profile,
        'revision': revision,
        'source': source,
      };
      if (source == null) {
        final all = journals.sources(profile)
          ..sort((a, b) => a.sourceId.compareTo(b.sourceId));
        if (journals.error == JournalStatus.storageError)
          throw const OperationException('STORAGE_UNAVAILABLE');
        final page = _page(actor, a, selection, [
          for (final s in all)
            {
              'sourceId': s.sourceId,
              'name': s.name,
              'status': journals.status(s).name,
            },
        ]);
        return {
          'sources': page['items'],
          'items': [],
          'status': all.isEmpty ? 'empty' : 'ready',
          'nextCursor': page['nextCursor'],
          'historyGap': false,
          'truncated': false,
        };
      }
      final deadline =
          commands.now() + Duration(milliseconds: a['waitMs'] as int? ?? 0);
      final feed = commands.feed;
      while (true) {
        check();
        signal.check();
        final position = feed.position;
        final result = _lines(actor, source, a, selection);
        final remaining = deadline - commands.now();
        if ((result['items'] as List).isNotEmpty || remaining <= Duration.zero)
          return result;
        final wake = WorkCancellation();
        final detach = signal.listen(wake.cancel);
        journals.addListener(wake.cancel);
        try {
          await feed.wait(actor.clientId, position, remaining, wake);
        } finally {
          detach();
          journals.removeListener(wake.cancel);
        }
      }
    } on OperationException {
      rethrow;
    } on WorkCancelled {
      rethrow;
    } catch (_) {
      commands.checkReader(actor);
      throw const OperationException('STORAGE_UNAVAILABLE');
    }
  }

  _Json _lines(McpActor actor, String source, _Json a, _Json scope) {
    final query = (a['query'] as String?)?.toLowerCase(),
        plain = a['plain'] as bool? ?? true;
    final selection = {...scope, 'query': query, 'plain': plain};
    final grant = grantOf(actor);
    final cursor = a['cursor'] as String?;
    final pos = cursor == null
        ? null
        : _cursors.decode(cursor, grant, selection);
    final limit = a['limit'] as int? ?? 20;
    final sourceRow = commands.store.repository.read(
      (r) => r.journalSource(source)!,
    );
    final window = journals.window(source);
    var start = pos == null ? 0 : pos[0] as int,
        offset = pos == null ? 0 : pos[1] as int;
    // Retention breaks timestamp ties by entry id, not arrival. Count holes
    // in the unread sequence interval, including newly arrived entries.
    int holes(int from) =>
        window.next -
        from -
        window.items.where((e) => e.sequence >= from).length;
    final lost = pos != null && holes(start) != pos[2];
    bool gap = lost || window.partial;
    if (pos == null || lost) {
      offset = 0;
      start = window.next;
      int count = 0;
      for (final row in window.items.reversed) {
        final text = plain ? plainOutput(row.entry.text) : row.entry.text;
        if (query != null && !text.toLowerCase().contains(query)) continue;
        if (++count > limit) {
          gap = true;
          break;
        }
        start = row.sequence;
      }
    }
    final items = <_Json>[];
    var remaining = a['maxBytes'] as int? ?? 16384, rpc = 1024 * 1024 - 16384;
    var next = window.next, byte = 0, split = false;
    for (final row in window.items) {
      if (row.sequence < start) continue;
      final e = row.entry;
      final text = plain ? plainOutput(e.text) : e.text;
      if (query != null && !text.toLowerCase().contains(query)) continue;
      final from = row.sequence == start ? offset : 0;
      if (items.length == limit) {
        next = row.sequence;
        break;
      }
      final bytes = utf8.encode(text);
      int end = (from + remaining).clamp(0, bytes.length);
      while (end > from && end < bytes.length && bytes[end] & 0xc0 == 0x80) {
        end--;
      }
      if (end == from && end < bytes.length) {
        next = row.sequence;
        break;
      }
      final item = {
        'id': e.id,
        'at': _utc(e.receivedAt),
        // utf8.decode consumes a leading BOM. A fragment is not a new document.
        'text': utf8.decode([0, ...bytes.sublist(from, end)]).substring(1),
        'truncated': e.truncated,
      };
      final json = jsonEncode(item);
      rpc -=
          utf8.encode(json).length + utf8.encode(jsonEncode(json)).length + 4;
      if (rpc < 0) {
        if (items.isEmpty) throw const OperationException('RESOURCE_EXHAUSTED');
        next = row.sequence;
        break;
      }
      items.add(item);
      remaining -= end - from;
      if (end < bytes.length) {
        next = row.sequence;
        byte = end;
        split = true;
        break;
      }
    }
    return {
      'sources': [],
      'items': items,
      'status': journals.status(sourceRow).name,
      'historyGap': gap,
      'truncated': split,
      'nextCursor': _cursors.encode(grant, selection, [
        next,
        byte,
        holes(next),
      ]),
    };
  }
}
