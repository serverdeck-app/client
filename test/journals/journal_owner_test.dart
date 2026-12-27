import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/journals/journal_models.dart';
import 'package:serverdeck/journals/journal_owner.dart';
import 'package:serverdeck/journals/journal_port.dart';
import 'package:serverdeck/journals/journal_protocol.dart';
import 'package:serverdeck/runtime/owned_work.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/domain_repository.dart';
import '../fixtures/feature_harness.dart' show FeatureClock, featureId;

class FakeJournalConnection implements JournalConnectionPort {
  final stream = StreamController<void>.broadcast();
  final requests = <JournalRequest>[];
  bool connected = true;
  String session = 'session';
  Future<JournalReply> Function(JournalRequest)? respond;
  int cancelled = 0;
  @override
  Stream<void> get changes => stream.stream;
  @override
  ConnectionView connection(String id) => ConnectionView(
    state: connected ? ConnectionState.connected : ConnectionState.disconnected,
    sessionId: connected ? session : null,
  );
  @override
  JournalJob beginJournal(
    UiActor actor,
    String profileId,
    String sessionId, {
    required int expectedConnectionRevision,
    required JournalRequest request,
    required WorkCancellation cancellation,
  }) {
    requests.add(request);
    return JournalJob(
      respond?.call(request) ?? Future.value(JournalReply()),
      () {
        cancelled++;
      },
    );
  }
}

class JournalHarness {
  final repository = MemoryDomainRepository(),
      clock = FeatureClock(),
      connection = FakeJournalConnection();
  late final JournalsOwner owner;
  int next = 100;
  JournalHarness() {
    repository.state.profiles['a'] = Profile()
      ..profileId = 'a'
      ..endpointId = 'e';
    repository.state.endpoints['e'] = EndpointTrust()
      ..endpointId = 'e'
      ..acceptedKeyBytes = [1];
    owner = JournalsOwner(
      repository: repository,
      actor: ActorAuthority(featureId(1)).ui,
      connections: connection,
      newId: () => featureId(next++),
      utcNow: clock.now,
      monotonicNow: clock.monotonic,
      schedule: clock.schedule,
    );
  }
  Future<void> dispose() async {
    await owner.dispose();
    await connection.stream.close();
  }

  Future<void> tick() async {
    clock.advance(const Duration(seconds: 5));
    await owner.reconcile();
    await owner.drain();
  }
}

void main() {
  test(
    'unrelated deletion replans a collected page without a second SSH read',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final a = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      final b = await h.owner.add('a', JournalKind.journal, 'b.service', 'B');
      await h.owner.setEnabled(b, false);
      h.connection.respond = (_) async {
        h.repository.beforeWrite = () async {
          h.repository.beforeWrite = null;
          h.repository.state.journalSources.remove(b);
        };
        return JournalReply(
          cursor: 'kept',
          events: [const JournalEntry(id: 'kept', receivedAt: 0, text: 'line')],
        );
      };
      await h.tick();
      expect(h.connection.requests, hasLength(1));
      expect(h.owner.payload(a).checkpoint['cursor'], 'kept');
      expect(
        h.owner.status(h.owner.sources('a').single),
        JournalStatus.partial,
      );
      expect(h.repository.state.journalSources.containsKey(b), isFalse);
    },
  );
  test(
    'expired file fragment cannot join a line after failed cleanup',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add(
        'a',
        JournalKind.file,
        '/tmp/test.log',
        'File',
      );
      var step = 0;
      h.connection.respond = (_) async {
        final body = ['', 'prefix', 'suffix\nnext\n'][step++];
        return JournalReply(
          identity: '1:1',
          size: step == 1
              ? 0
              : step == 2
              ? 6
              : 18,
          body: Uint8List.fromList(body.codeUnits),
        );
      };
      await h.tick();
      await h.tick();
      expect(h.owner.payload(id).checkpoint['fragment'], isNotNull);
      h.clock.utc += 3595000;
      h.repository.failCommit = true;
      await h.tick();
      final rows = h.owner.entries(id);
      expect(rows.map((e) => e.text), containsAll(['', 'next']));
      expect(rows.singleWhere((e) => e.text.isEmpty).truncated, isTrue);
      expect(rows.every((e) => e.receivedAt == h.clock.utc), isTrue);
      expect(h.owner.payload(id).checkpoint['fragment'], isNull);
    },
  );
  for (final failure in [JournalStatus.paused, JournalStatus.disconnected]) {
    test('discard uncommitted pages when access is lost: $failure', () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      h.connection.respond = (_) async => JournalReply(cursor: 'original');
      await h.tick();
      h.connection.respond = (r) async => r.cursor == 'original'
          ? JournalReply(
              events: const [JournalEntry(id: 'p', receivedAt: 0, text: 'one')],
              cursor: 'p',
              hasMore: true,
            )
          : JournalReply(failure: failure);
      await h.tick();
      expect(h.connection.connected, isTrue);
      expect(h.owner.payload(id).checkpoint['cursor'], 'original');
      expect(h.owner.payload(id).entries, isEmpty);
      expect(h.owner.status(h.owner.sources('a').single), failure);
    });
  }

  test('drains bounded pages, resuming after each durable burst', () async {
    final h = JournalHarness();
    addTearDown(h.dispose);
    await h.owner.start();
    final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
    h.connection.requests.clear();
    h.connection.respond = (r) async {
      final start = int.parse(r.cursor ?? '0');
      final end = start + 80;
      return JournalReply(
        events: [
          for (var i = start + 1; i <= end; i++)
            JournalEntry(id: '$i', receivedAt: 0, text: 'x' * 500),
        ],
        cursor: '$end',
        hasMore: end < 480,
      );
    };
    await h.tick();
    expect(h.connection.requests.map((r) => r.cursor), [
      null,
      '80',
      '160',
      '240',
    ]);
    expect(h.owner.payload(id).checkpoint['cursor'], '320');
    await h.tick();
    expect(h.connection.requests.last.cursor, '400');
    expect(h.owner.payload(id).entries.map((e) => e.id).toSet(), {
      for (var i = 1; i <= 480; i++) '$i',
    });
  });
  test(
    'saves only successful prefix on failure and stops on stalled cursor',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      h.connection.requests.clear();
      final page = JournalReply(
        events: const [JournalEntry(id: 'p', receivedAt: 0, text: 'one')],
        cursor: 'p',
        hasMore: true,
      );
      h.connection.respond = (r) async => r.cursor == null
          ? page
          : JournalReply(failure: JournalStatus.timeout);
      await h.tick();
      expect(h.owner.payload(id).checkpoint['cursor'], 'p');
      expect(
        h.owner.status(h.owner.sources('a').single),
        JournalStatus.timeout,
      );
      h.connection.respond = (_) async => page;
      await h.tick();
      expect(h.connection.requests.length, 3);
      expect(h.owner.payload(id).entries.length, 1);
      expect(
        h.owner.status(h.owner.sources('a').single),
        JournalStatus.invalidResponse,
      );
    },
  );

  test(
    'ensureService serializes duplicates and preserves paused source at quota',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      final revision = h.repository.state.profiles['a']!.connectionRevision;
      final results = await Future.wait([
        h.owner.ensureService('a', 'a.service', connectionRevision: revision),
        h.owner.ensureService('a', 'a.service', connectionRevision: revision),
      ]);
      expect(results.toSet().length, 1);
      final id = results.first;
      await h.repository.write((r) {
        r.putJournalSource(r.journalSource(id)!..enabled = false);
      });
      for (var i = 0; i < 15; i++) {
        await h.owner.add('a', JournalKind.journal, 's$i.service', 'S$i');
      }
      expect(
        await h.owner.ensureService(
          'a',
          'a.service',
          connectionRevision: revision,
        ),
        id,
      );
      expect(h.repository.state.journalSources[id]!.enabled, isFalse);
      await expectLater(
        h.owner.ensureService(
          'a',
          'extra.service',
          connectionRevision: revision,
        ),
        throwsStateError,
      );
      await expectLater(
        h.owner.ensureService(
          'a',
          'a.service',
          connectionRevision: revision + 1,
        ),
        throwsStateError,
      );
      expect(h.owner.sources('a').length, 16);
      expect(h.connection.requests, isEmpty);
    },
  );

  test(
    'ensureService guards delayed revision and rolls back failed save',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      final revision = h.repository.state.profiles['a']!.connectionRevision;
      final wait = Completer<void>();
      h.repository.beforeWrite = () => wait.future;
      final pending = h.owner.ensureService(
        'a',
        'a.service',
        connectionRevision: revision,
      );
      final failed = expectLater(pending, throwsStateError);
      h.repository.state.profiles['a']!.connectionRevision++;
      wait.complete();
      await failed;
      h.repository.beforeWrite = null;
      expect(h.owner.sources('a'), isEmpty);
      h.repository.failCommit = true;
      await expectLater(
        h.owner.ensureService(
          'a',
          'a.service',
          connectionRevision: revision + 1,
        ),
        throwsStateError,
      );
      expect(h.owner.sources('a'), isEmpty);
    },
  );

  test('rename and enable never convert damaged inline journal data', () async {
    final h = JournalHarness();
    addTearDown(h.dispose);
    final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
    for (final damaged in [
      '{"version":2,"checkpoint":{},"entries":[],"partial":false}',
      '{"version":1,"checkpoint":{},"entries":[{"receivedAt":1}],"partial":false}',
    ]) {
      h.repository.state.journalSources[id]!.payload = damaged;
      await expectLater(h.owner.rename(id, 'B'), throwsFormatException);
      await expectLater(h.owner.setEnabled(id, false), throwsFormatException);
      final stored = h.repository.state.journalSources[id]!;
      expect(stored.payload, damaged);
      expect(stored.name, 'A');
      expect(stored.enabled, isTrue);
    }
  });

  test(
    'escaped journal over the read limit cannot advance the checkpoint',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      h.connection.respond = (_) async => JournalReply(cursor: 'saved');
      await h.tick();
      final prefix = '"' * 4092;
      h.connection.respond = (_) async => JournalReply(
        cursor: 'oversize',
        events: [
          for (var i = 0; i < 8200; i++)
            JournalEntry(
              id: '$prefix${i.toString().padLeft(4, '0')}',
              receivedAt: 0,
              text: '',
            ),
        ],
      );
      await h.tick();
      expect(
        h.owner.status(h.owner.sources('a').single),
        JournalStatus.storageError,
      );
      expect(h.owner.payload(id).checkpoint['cursor'], 'saved');
      expect(h.owner.payload(id).entries, isEmpty);
    },
  );

  test('unchanged poll skips storage and cursor changes commit once', () async {
    final h = JournalHarness();
    addTearDown(h.dispose);
    await h.owner.start();
    final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
    var cursor = 'one';
    h.connection.respond = (_) async => JournalReply(cursor: cursor);
    await h.tick();
    expect(h.owner.payload(id).checkpoint['cursor'], 'one');
    h.repository.failAfterWrite = 1;
    final before = h.connection.requests.length;
    await h.tick();
    expect(h.connection.requests.length, greaterThan(before));
    expect(h.owner.status(h.owner.sources('a').single), JournalStatus.partial);
    cursor = 'two';
    await h.tick();
    expect(h.owner.payload(id).checkpoint['cursor'], 'one');
    h.repository.failAfterWrite = 2;
    await h.tick();
    expect(h.owner.payload(id).checkpoint['cursor'], 'two');
  });

  test('new session resumes saved cursor', () async {
    final h = JournalHarness();
    addTearDown(h.dispose);
    await h.owner.start();
    final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
    await h.repository.write((r) {
      final s = r.journalSource(id)!;
      s.payload = JournalPayload(checkpoint: {'cursor': 'saved'}).encode();
      r.putJournalSource(s);
    });
    h.connection.respond = (r) async {
      expect(r.cursor, 'saved');
      return JournalReply(
        cursor: 'old',
        events: [
          JournalEntry(
            id: 'old',
            receivedAt: 0,
            sourceAt: h.clock.utc - 86400000,
            text: 'yesterday',
          ),
        ],
      );
    };
    await h.tick();
    expect(h.owner.entries(id).single.text, 'yesterday');
    expect(h.owner.entries(id).single.sourceAt, h.clock.utc - 86400000);
    h.connection.session = 'replacement';
    h.connection.respond = (_) async =>
        JournalReply(failure: JournalStatus.outputLimit);
    await h.tick();
    expect(h.connection.requests.last.cursor, 'old');
    expect(h.owner.payload(id).checkpoint['cursor'], 'old');
    h.connection.respond = (r) async {
      expect(r.cursor, 'old');
      return JournalReply();
    };
    await h.tick();
    expect(h.owner.entries(id), hasLength(1));
  });

  test(
    'previously successful sources show waiting when due behind another source',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final a = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      for (var i = 0; i < 15; i++) {
        await h.owner.add('a', JournalKind.journal, 's$i.service', 'S$i');
      }
      h.connection.respond = (_) async => JournalReply(
        cursor: 'c',
        events: [const JournalEntry(id: 'c', receivedAt: 0, text: 'old')],
      );
      await h.tick();
      expect(h.owner.payload(a).partial, isTrue);
      final held = Completer<JournalReply>();
      h.connection.respond = (_) => held.future;
      h.clock.advance(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);
      expect(h.owner.status(h.owner.sources('a').first), JournalStatus.waiting);
      expect(h.owner.entries(a).single.text, 'old');
      held.complete(JournalReply());
      await h.owner.drain();
    },
  );
  test(
    'explicit source persists, batches dedupe and cursor failure recovers',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      var step = 0;
      h.connection.respond = (r) async {
        step++;
        if (step == 2)
          return JournalReply(
            failure: JournalStatus.unavailable,
            cursorRejected: true,
          );
        return JournalReply(
          cursor: 'c$step',
          events: [JournalEntry(id: 'same', receivedAt: 0, text: 'hello')],
        );
      };
      await h.owner.start();
      final id = await h.owner.add(
        'a',
        JournalKind.journal,
        'a.service',
        'Service',
      );
      await h.tick();
      expect(h.owner.entries(id).single.text, 'hello');
      await h.tick();
      await h.tick();
      expect(h.connection.requests.last.cursor, isNull);
      expect(h.owner.entries(id), hasLength(1));
      expect(h.owner.payload(id).partial, isTrue);
    },
  );
  test('disabled quiet source keeps its tail after an hour', () async {
    final h = JournalHarness();
    addTearDown(h.dispose);
    await h.owner.start();
    final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
    await h.repository.write((r) {
      final s = r.journalSource(id)!;
      s.enabled = false;
      s.payload = JournalPayload(
        entries: [
          JournalEntry(id: 'x', receivedAt: h.clock.utc, text: 'saved'),
        ],
      ).encode();
      r.putJournalSource(s);
    });
    expect(h.owner.entries(id).single.text, 'saved');
    h.clock.utc += 3600000;
    expect(h.owner.entries(id).single.text, 'saved');
    await h.owner.reconcile();
    expect(
      JournalPayload.decode(h.repository.state.journalSources[id]!.payload)
          .entries,
      hasLength(1),
    );
  });
  test(
    'failed storage leaves checkpoint and late disabled batch cannot commit',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add('a', JournalKind.journal, 'a.service', 'A');
      final held = Completer<JournalReply>();
      h.connection.respond = (_) => held.future;
      final running = h.owner.reconcile();
      await Future<void>.delayed(Duration.zero);
      await h.owner.setEnabled(id, false);
      held.complete(
        JournalReply(
          cursor: 'late',
          events: [JournalEntry(id: 'late', receivedAt: 0, text: 'late')],
        ),
      );
      await running;
      await h.owner.drain();
      expect(h.owner.entries(id), isEmpty);
      expect(h.owner.payload(id).checkpoint, isEmpty);
      h.repository.failCommit = true;
      await expectLater(h.owner.rename(id, 'new name'), throwsA(anything));
      expect(h.owner.sources('a').single.name, 'A');
    },
  );
  test(
    'connection revision keeps settings atomically and clears history',
    () async {
      final h = JournalHarness();
      addTearDown(h.dispose);
      await h.owner.start();
      final id = await h.owner.add(
        'a',
        JournalKind.file,
        '/opt/app.log',
        'App',
      );
      await h.repository.write((r) {
        final p = r.profile('a')!..connectionRevision = 2;
        r.putProfile(p);
      });
      final s = h.owner.sources('a').single;
      expect(
        (s.sourceId, s.kind, s.target, s.name, s.enabled, s.connectionRevision),
        (id, 'file', '/opt/app.log', 'App', true, 2),
      );
      expect(h.owner.payload(id).entries, isEmpty);
      expect(h.owner.payload(id).partial, isTrue);
      await h.repository.write((r) => r.deleteProfile('a'));
      expect(h.repository.state.journalSources, isEmpty);
    },
  );
}
