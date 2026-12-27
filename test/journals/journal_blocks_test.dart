import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/journals/journal_models.dart';
import 'package:serverdeck/journals/journal_owner.dart';
import 'package:serverdeck/journals/journal_protocol.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/storage/payload_blocks.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/feature_harness.dart' show FeatureClock, featureId;
import 'journal_owner_test.dart' show FakeJournalConnection;

class _Store implements DomainRepository, DomainTransaction, BlockRecords {
  final trust = EndpointTrust()..acceptedKeyBytes = [1];
  final server = Profile()
    ..profileId = 'a'
    ..endpointId = 'e';
  final source = JournalSource()
    ..sourceId = 's'
    ..profileId = 'a'
    ..target = 'a.service';
  final blocks = <int, PayloadBlock>{};
  var reads = 0, inserts = 0, commits = 0;
  void Function()? beforeWrite;
  @override
  T read<T>(T Function(DomainRead) body) => body(this);
  @override
  Future<T> write<T>(T Function(DomainTransaction) body) async {
    beforeWrite?.call();
    return body(this);
  }

  @override
  Profile profile(String id) => server;
  @override
  EndpointTrust endpoint(String id) => trust;
  @override
  List<JournalSource> journalHeaders() => [journalHeader('s')];
  @override
  JournalSource journalHeader(String id) => JournalSource()
    ..sourceId = source.sourceId
    ..profileId = source.profileId
    ..kind = source.kind
    ..target = source.target
    ..payload = source.payload;
  @override
  List<PayloadBlock> blocksFor(String owner) {
    reads++;
    return blocks.values.toList();
  }

  PayloadBlocks get storage =>
      PayloadBlocks('j:s', 'entries', () => blocks.values.toList(), (b) {
        b.id = ++inserts;
        blocks[b.id] = b;
        return b.id;
      }, (ids) => ids.forEach(blocks.remove));
  @override
  void commitJournal(JournalSource value, BlockDelta delta) {
    commits++;
    source.payload = value.payload = storage.commit(delta);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('large file bursts encode only arrivals, expire the old edge and keep 200 lines', () async {
    final store = _Store(),
        clock = FeatureClock(),
        port = FakeJournalConnection();
    store.source
      ..kind = 'file'
      ..target = '/tmp/unit.log';
    final owner = JournalsOwner(
      repository: store,
      actor: ActorAuthority(featureId(1)).ui,
      connections: port,
      newId: () => featureId(2),
      utcNow: clock.now,
      monotonicNow: clock.monotonic,
      schedule: clock.schedule,
    );
    addTearDown(() async {
      await owner.dispose();
      await port.stream.close();
    });
    await owner.start();
    final data = Uint8List.fromList(
      utf8.encode('a sufficiently long file line\n' * 250),
    );
    int offset = 0;
    port.respond = (request) async {
      if (request.identity == null)
        return JournalReply(identity: '2:4', size: 0);
      if (offset >= 2 * data.length)
        return JournalReply(identity: '2:4', size: offset);
      offset += data.length;
      return JournalReply(identity: '2:4', size: offset, body: data);
    };
    await owner.reconcile();
    Future<void> tick(Duration d) async {
      clock.advance(d);
      await owner.reconcile();
      await owner.drain();
    }

    await tick(const Duration(seconds: 5));
    final first = store.blocks.keys.toSet();
    expect(first, isNotEmpty);
    await tick(const Duration(seconds: 5));
    expect(store.blocks.keys, containsAll(first));
    expect(owner.entries('s'), hasLength(500));
    await tick(const Duration(hours: 1));
    expect(store.reads, 1);
    expect(store.blocks.keys.toSet().intersection(first), isEmpty);
    final persisted = JournalPayload.decode(
      store.storage.expand(store.source.payload),
    );
    expect(persisted.entries, hasLength(200));
    expect(persisted.checkpoint['offset'], 2 * data.length);
    expect(
      owner.entries('s').map((e) => e.id),
      persisted.entries.map((e) => e.id),
    );
  });

  test('ten thousand rows append, evict, deduplicate and retry without rereading history', () async {
    final store = _Store(),
        clock = FeatureClock(),
        port = FakeJournalConnection();
    final initial = JournalPayload(
      entries: [
        for (var i = 0; i < 10000; i++)
          JournalEntry(
            id: 'old$i',
            receivedAt: clock.utc - i * 100,
            text: 'line$i',
          ),
      ],
      checkpoint: {'cursor': 'old0'},
      partial: true,
    );
    store.source.payload = store.storage.store(initial.encode());
    final oldIds = store.blocks.keys.toList();
    final owner = JournalsOwner(
      repository: store,
      actor: ActorAuthority(featureId(1)).ui,
      connections: port,
      newId: () => featureId(2),
      utcNow: clock.now,
      monotonicNow: clock.monotonic,
      schedule: clock.schedule,
    );
    addTearDown(() async {
      await owner.dispose();
      await port.stream.close();
    });
    await owner.start();
    final before = owner.entries('s');
    expect(store.commits, 0);
    port.respond = (_) async => JournalReply(
      cursor: 'new',
      events: [
        const JournalEntry(id: 'new', receivedAt: 0, text: 'added'),
        const JournalEntry(id: 'old2', receivedAt: 0, text: 'duplicate'),
      ],
    );
    store.beforeWrite = () => throw StateError('failed transaction');
    await owner.reconcile();
    expect(owner.payload('s').checkpoint['cursor'], 'old0');
    expect(owner.entries('s').first.id, 'old0');
    store.beforeWrite = null;
    clock.advance(const Duration(seconds: 5));
    await owner.reconcile();
    await owner.drain();
    expect(store.reads, 1);
    expect(store.commits, 1);
    expect(store.blocks.keys, containsAll(oldIds.take(oldIds.length - 1)));
    expect(store.inserts - oldIds.length, lessThanOrEqualTo(2));
    final saved = JournalPayload.decode(
      store.storage.expand(store.source.payload),
    );
    expect(saved.entries, hasLength(10000));
    expect(saved.entries.first.id, 'new');
    expect(saved.entries.last.id, 'old9998');
    expect(saved.checkpoint['cursor'], 'new');
    expect(before.first.id, 'old0');
    expect(before.last.id, 'old9999');
    clock.advance(const Duration(seconds: 5));
    await owner.reconcile();
    await owner.drain();
    expect((store.reads, store.commits), (1, 1));
  });
  test('equal receipt times insert inside the affected block only', () {
    const a = JournalEntry(id: 'a', receivedAt: 10, text: 'a');
    const b = JournalEntry(id: 'b', receivedAt: 10, text: 'b');
    const c = JournalEntry(id: 'c', receivedAt: 10, text: 'c');
    const d = JournalEntry(id: 'd', receivedAt: 9, text: 'd');
    final window = BlockWindow<JournalEntry>.loaded(
      [c, a, d],
      [(count: 2, length: 2, bytes: 2), (count: 1, length: 1, bytes: 1)],
    );
    final rows = window.insertSorted([b], compareJournalEntries);
    final encoded = <String>[];
    final edit = rows.change(
      field: 'entries',
      header: {},
      previous: window,
      layout: [
        (count: 2, length: 2, bytes: 2),
        (count: 1, length: 1, bytes: 1),
      ],
      stored: 'blocks1:{"entries":[1,2]}',
      encode: (e) {
        encoded.add(e.id);
        return e.toJson();
      },
    );
    expect(edit.window, [c, b, a, d]);
    expect(encoded, ['c', 'b', 'a']);
    expect(edit.delta.parts.last, 2);
    expect(edit.delta.stale, [1]);
  });

  for (final inline in [false, true]) {
    test(
      'startup preserves unchanged storage before append inline=$inline',
      () async {
        final store = _Store(),
            clock = FeatureClock(),
            port = FakeJournalConnection();
        final entries = [
          for (final n in [2, 1])
            JournalEntry(
              id: 'e$n',
              receivedAt: clock.utc - 10000 + n,
              text: 'line$n',
            ),
        ];
        final payload = JournalPayload(
          entries: entries,
          checkpoint: {'cursor': 'e2'},
          partial: true,
        );
        if (inline) {
          store.source.payload = payload.encode();
        } else {
          final header = jsonDecode(payload.encode()) as Map<String, dynamic>;
          store.source.payload = store.storage.commit(
            BlockDelta(
              header,
              [
                for (final e in entries) jsonEncode([e.toJson()]),
              ],
              [],
              [],
            ),
          );
        }
        final before = store.source.payload, initial = store.inserts;
        final owner = JournalsOwner(
          repository: store,
          actor: ActorAuthority(featureId(1)).ui,
          connections: port,
          newId: () => featureId(2),
          utcNow: clock.now,
          monotonicNow: clock.monotonic,
          schedule: clock.schedule,
        );
        addTearDown(() async {
          await owner.dispose();
          await port.stream.close();
        });
        await owner.start();
        expect(owner.entries('s'), hasLength(2));
        expect(store.source.payload, before);
        expect(
          (store.inserts, store.commits, store.blocks.length),
          (initial, 0, initial),
        );
        port.respond = (_) async => JournalReply(
          cursor: 'e3',
          events: [const JournalEntry(id: 'e3', receivedAt: 0, text: 'line3')],
        );
        await owner.reconcile();
        await owner.drain();
        expect(store.commits, 1);
        expect(store.source.payload, startsWith(PayloadBlocks.marker));
        if (!inline) expect(store.blocks.keys, containsAll([1, 2]));
        final saved = JournalPayload.decode(
          store.storage.expand(store.source.payload),
        );
        expect(saved.entries.map((e) => e.id), ['e3', 'e2', 'e1']);
        expect(saved.checkpoint['cursor'], 'e3');
      },
    );
  }
  test(
    'worker reuses blocks on append, skips idle polls and fences late results',
    () async {
      final store = _Store(),
          clock = FeatureClock(),
          port = FakeJournalConnection();
      final owner = JournalsOwner(
        repository: store,
        actor: ActorAuthority(featureId(1)).ui,
        connections: port,
        newId: () => featureId(2),
        utcNow: clock.now,
        monotonicNow: clock.monotonic,
        schedule: clock.schedule,
      );
      addTearDown(() async {
        await owner.dispose();
        await port.stream.close();
      });
      await owner.start();
      Future<void> tick(String cursor, {bool empty = false}) async {
        port.respond = (_) async => JournalReply(
          cursor: cursor,
          events: empty
              ? []
              : [
                  JournalEntry(
                    id: cursor,
                    receivedAt: 0,
                    text: 'event $cursor',
                  ),
                ],
        );
        clock.advance(const Duration(seconds: 5));
        await owner.reconcile();
        await owner.drain();
      }

      await tick('one');
      expect(store.inserts, 1);
      final first = store.blocks.keys.single;
      await tick('one', empty: true);
      expect((store.reads, store.commits), (1, 1));
      await tick('two');
      expect(store.blocks.containsKey(first), isTrue);
      expect((store.reads, store.inserts, store.commits), (1, 2, 2));
      expect(owner.entries('s').map((e) => e.id), ['two', 'one']);
      final saved = store.source.payload;
      final restored = JournalPayload.decode(store.storage.expand(saved));
      expect(restored.entries.map((e) => e.id), ['two', 'one']);
      expect(restored.checkpoint['cursor'], 'two');
      store.beforeWrite = () => store.trust.changed = true;
      await tick('three');
      expect(store.source.payload, saved);
      expect(owner.payload('s').checkpoint['cursor'], 'two');
      expect(port.requests, hasLength(4));
      expect(owner.status(store.source), JournalStatus.waiting);
    },
  );
  test('sliding a window encodes only the cut edge and the new row', () {
    final rows = List.generate(
      4,
      (i) => <String, Object>{'receivedAt': i * 5000, 'text': 'row $i'},
    );
    final delta = PayloadBlocks.prepare('entries', {}, rows, []);
    final added = {'receivedAt': 20000, 'text': 'new'};
    final encoded = <Object>[];
    final previous = BlockWindow<Map<String, Object>>.loaded(
      rows,
      delta.layout,
    );
    final result = previous
        .keep(1, rows.length, append: [added])
        .change(
          field: 'entries',
          header: {},
          previous: previous,
          layout: delta.layout,
          stored: 'blocks1:{"entries":[1,2]}',
          encode: (row) {
            encoded.add(row);
            return row;
          },
        )
        .delta;
    expect(encoded, [rows[1], added]);
    expect(result.stale, [1]);
    expect(result.parts[1], 2);
    expect(jsonDecode(result.parts.last as String), [added]);
  });
}
