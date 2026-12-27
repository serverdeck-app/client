import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/monitoring/monitoring_history.dart';
import 'package:serverdeck/monitoring/monitoring_owner.dart';
import 'package:serverdeck/storage/payload_blocks.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/monitoring_harness.dart';

class _Points implements PointHistoryStore, MonitoringHistoryStore {
  int loads = 0, next = 0;
  bool fail = false;
  Completer<void>? wait;
  String? header;
  final blocks = <int, PayloadBlock>{};
  final commits = <BlockDelta>[];
  PayloadBlocks get storage => PayloadBlocks(
    'h:p',
    'points',
    () {
      loads++;
      return blocks.values.toList();
    },
    (block) {
      block.id = ++next;
      blocks[next] = block;
      return next;
    },
    (ids) => ids.forEach(blocks.remove),
  );

  @override
  StoredHistory? loadPoints(String id, int revision) {
    final saved = header;
    if (saved == null) return null;
    final layout = <BlockSpan>[];
    return (
      header: saved,
      payload: storage.expand(saved, layout: layout),
      layout: layout,
    );
  }

  @override
  Future<String?> commitPoints(
    String id,
    int revision,
    String? expected,
    BlockDelta delta,
    bool Function() current,
  ) async {
    await wait?.future;
    if (!current()) return null;
    expect(header, expected);
    if (fail) throw StateError('failed write');
    commits.add(delta);
    return header = storage.commit(delta);
  }

  @override
  String? loadHistory(String id, int revision) =>
      header == null ? null : storage.expand(header!);
  @override
  Future<void> saveHistory(
    String id,
    int revision,
    String payload,
    bool Function() canCommit,
  ) => throw StateError('unexpected full save');
}

void main() {
  late MonitoringHarness h;
  late _Points store;
  late MonitoringOwner owner;
  setUp(() {
    h = MonitoringHarness();
    store = _Points();
    owner = MonitoringOwner(
      historyStore: store,
      operations: h.operations,
      actor: h.actors.ui,
      connections: h.port,
      isSyncAutoBlocked: (_) => false,
      monotonicNow: h.clock.now,
      utcNow: h.clock.utc,
      schedule: h.clock.schedule,
    );
    h.add(1, connected: true);
  });
  tearDown(() async {
    if (!(store.wait?.isCompleted ?? true)) store.wait!.complete();
    await owner.dispose();
    await h.dispose();
  });
  test(
    'full hour reads once and trims only the old edge while appending',
    () async {
      final start = h.clock.utc();
      final initial = HistoryCodec.encode([
        for (var n = 719; n >= 1; n--)
          HistoryPoint(utcMs: start - 5000 * n, segment: 'old', cpu: 5),
      ]);
      store.header = store.storage.store(initial);
      final old = store.blocks.keys.toList();
      store.loads = 0;
      owner.setActive(true);
      await settle();
      expect(store.loads, 1);
      expect(store.commits.single.parts.whereType<String>(), hasLength(1));
      expect(store.commits.single.stale, isEmpty);
      final first = owner.history(mid(1), 1);
      await h.tick(5);
      expect(store.loads, 1);
      expect(first.first.utcMs, start - 3595000);
      expect(store.commits.last.stale, [old.first]);
      expect(store.blocks.keys, containsAll(old.skip(1)));
      expect(
        store.commits.last.parts.whereType<String>().length,
        lessThanOrEqualTo(2),
      );
      final saved = HistoryCodec.decode(store.loadHistory(mid(1), 1)!);
      expect(saved, hasLength(720));
      expect(saved.first.utcMs, start - 3590000);
      expect(saved.last.utcMs, start + 5000);
      expect(saved.last.memory, 25);
    },
  );
  test('failed and delayed saves retry only unsaved points and preserve committed reads', () async {
    owner.setActive(true);
    await settle();
    final original = store.header;
    store.fail = true;
    await h.tick(5);
    expect(owner.historyError(mid(1), 1), isTrue);
    expect(store.header, original);
    expect(owner.savedHistory(mid(1), 1), hasLength(1));
    store.fail = false;
    store.wait = Completer<void>();
    owner.retryHistory(mid(1), 1);
    await h.tick(5);
    store.wait!.complete();
    await settle();
    expect(store.commits, hasLength(3));
    for (final delta in store.commits) {
      expect(
        delta.parts
            .whereType<String>()
            .map((v) => jsonDecode(v) as List)
            .expand((rows) => rows),
        hasLength(1),
      );
    }
    expect(owner.savedHistory(mid(1), 1), hasLength(3));
    expect(owner.historyError(mid(1), 1), isFalse);
  });
  test('revision switch rejects delayed block ids', () async {
    store.wait = Completer<void>();
    owner.setActive(true);
    await settle();
    h.operations.items[0] = profile(1, connectionRevision: 2);
    await owner.reconcile();
    store.wait!.complete();
    await settle();
    expect(store.commits, hasLength(1));
    expect(owner.history(mid(1), 1), isEmpty);
    expect(owner.history(mid(1), 2), hasLength(1));
  });
  test('new point validation and aggregate UTF8 cap apply before write', () {
    final empty = BlockWindow<HistoryPoint>.empty();
    final invalid = empty.keep(
      0,
      0,
      append: [const HistoryPoint(utcMs: 1, segment: 's', cpu: 101)],
    );
    expect(
      () => HistoryCodec.edit(invalid, empty, [], null),
      throwsFormatException,
    );
    final large = empty.keep(
      0,
      0,
      append: [
        for (var n = 0; n < 720; n++)
          HistoryPoint(utcMs: n, segment: '界' * 128),
      ],
    );
    expect(
      () => HistoryCodec.edit(large, empty, [], null),
      throwsFormatException,
    );
  });
}
