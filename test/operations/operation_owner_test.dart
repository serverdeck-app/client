import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/operations/operation_store.dart';
import 'package:serverdeck/operations/operation_output.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/feature_harness.dart';

import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/runtime/owned_work.dart';
import 'package:serverdeck/operations/operation_owner.dart';

import '../fixtures/operation_ports.dart';
import '../fixtures/command_port.dart';

void main() {
  late FeatureHarness h;
  late OperationStore store;
  late String profile;
  final purposes = <String>[];
  Future<Uint8List> mask(Uint8List bytes, String purpose) async {
    purposes.add(purpose);
    return Uint8List.fromList(bytes.map((v) => v ^ 123).toList());
  }

  OperationStore create() => OperationStore(
    repository: h.repository,
    utcNow: h.clock.now,
    newId: h.newId,
    protect: mask,
    unprotect: mask,
  );
  final grant = (featureId(900), 1);
  Future<Reservation> reserve({
    String key = 'repeat',
    String command = 'sensitive',
    int timeout = 60000,
    void Function()? guard,
  }) => store.reserve(
    grant: grant,
    profileId: profile,
    key: key,
    taskId: 'daily',
    timeoutMs: timeout,
    kind: 'exec',
    payload: {'command': command},
    authorize: () {},
    requireConnected: guard ?? () {},
  );
  Matcher failure(String code) =>
      throwsA(isA<OperationException>().having((e) => e.code, 'code', code));
  setUp(() async {
    purposes.clear();
    h = FeatureHarness();
    profile = await h.create();
    store = create();
    await store.initialize();
  });
  tearDown(() async {
    store.dispose();
    await h.dispose();
  });
  group('durable command admission', () {
    late FakeCommands port;
    late OperationOwner owner;
    late McpActor actor;
    late UpdateActivity activity;
    setUp(() async {
      actor = h.actors.mcp(
        clientId: await issueOperationGrant(h),
        grantVersion: 1,
      );
      port = FakeCommands();
      activity = UpdateActivity();
      owner = OperationOwner(
        store: store,
        port: port,
        state: h.state,
        actors: h.actors,
        activity: activity,
        recordFault: h.grants.recordFault,
        now: h.clock.monotonic,
        schedule: h.clock.schedule,
      );
    });
    tearDown(() async {
      h.repository.failCommit = false;
      await owner.stopAdmission();
      for (final c in port.channels) {
        c.abort();
      }
      await owner.cancelPending();
      await owner.drain();
      await owner.dispose();
      activity.dispose();
    });
    Future<String> run(String key, {int timeout = 60000, McpActor? caller}) =>
        owner.execute(
          caller ?? actor,
          profileId: profile,
          command: key,
          key: key,
          timeoutMs: timeout,
        );
    test(
      'wait cancellation does not own execution or release update blocker',
      () async {
        final signal = WorkCancellation();
        final ids = await Future.wait([
          run('one', caller: actor.cancellable(() => signal.isCancelled)),
          run('one'),
        ]);
        expect(ids.first, ids.last);
        final waiting = owner.wait(actor, ids.first, 15000, signal);
        signal.cancel();
        await waiting;
        await featureTurns();
        final channel = port.channels.single;
        expect(channel.stops, 0);
        channel.sink(utf8.encode('active'), false);
        channel.finish(exit: 0, retire: false);
        await featureTurns();
        expect(store.get(ids.first)!.state, 'completed');
        expect(activity.blocker, UpdateBlocker.mcp);
        channel.closed.complete();
        await featureTurns();
        expect(activity.blocker, isNull);
        expect(owner.output(actor, ids.first).stdout, 'active');
        h.clock.advance(const Duration(minutes: 11));
        expect(() => owner.output(actor, ids.first), failure('OUTPUT_EXPIRED'));
      },
    );
    test('FIFO skips blocked work and expires queue without sending', () async {
      port.available = false;
      final expired = await run('expires', timeout: 100);
      for (final key in ['a', 'b', 'c']) {
        await run(key);
      }
      await expectLater(run('extra'), failure('RESOURCE_EXHAUSTED'));
      port.available = true;
      h.clock.advance(const Duration(milliseconds: 101));
      await featureTurns();
      expect(store.get(expired)!.state, 'cancelled');
      expect(store.get(expired)!.reason, 'TIMEOUT');
      expect(port.channels.map((c) => c.command), ['a', 'b']);
      port.channels.first.finish(exit: 1);
      await featureTurns();
      expect(port.channels.last.command, 'c');
    });
    test(
      'unproven send outcome remains unknown across persistence retry',
      () async {
        final id = await run('effect');
        await featureTurns();
        h.repository.failCommit = true;
        port.channels.single.finish(exit: 0);
        await featureTurns();
        expect(owner.read(actor, id).state, 'unknown');
        final endedAt = owner.read(actor, id).endedAt!;
        expect(activity.blocker, UpdateBlocker.mcp);
        h.repository.failCommit = false;
        h.clock.advance(const Duration(seconds: 2));
        await featureTurns();
        expect(store.get(id)!.state, 'unknown');
        expect(await run('effect'), id);
        expect(port.channels, hasLength(1));
        expect(store.get(id)!.endedAt, endedAt);
        h.clock.utc = endedAt + OperationStore.retentionMs - 1;
        expect(store.get(id), isNotNull);
        h.clock.utc++;
        expect(store.get(id), isNull);
      },
    );
    test(
      'cancel preserves proven exit and requires evidence of TERM',
      () async {
        for (final exit in [null, 0, 9]) {
          final id = await run('stop-$exit');
          await featureTurns();
          await owner.cancel(h.actors.ui, id);
          await owner.cancel(actor, id);
          final channel = port.channels.last;
          expect(channel.stops, 1);
          channel.finish(exit: exit);
          await featureTurns();
          expect(
            store.get(id)!.state,
            exit == null
                ? 'unknown'
                : exit == 0
                ? 'completed'
                : 'failed',
          );
        }
      },
    );
    test(
      'wait budget expires independently and timeout requests stop once',
      () async {
        final id = await run('slow', timeout: 1000);
        await featureTurns();
        var returned = false;
        final wait = owner.wait(actor, id, 25, WorkCancellation()).then((_) {
          returned = true;
        });
        h.clock.advance(const Duration(milliseconds: 24));
        await featureTurns();
        expect(returned, isFalse);
        h.clock.advance(const Duration(milliseconds: 1));
        await wait;
        final channel = port.channels.single;
        expect(channel.stops, 0);
        h.clock.advance(const Duration(milliseconds: 975));
        await featureTurns();
        expect(channel.stops, 1);
        expect(store.get(id)!.reason, 'TIMEOUT');
        channel.finish(terminated: true);
        await featureTurns();
        expect(store.get(id)!.state, 'cancelled');
        expect(store.get(id)!.reason, 'TIMEOUT');
      },
    );
    test(
      'shutdown stops queue, settles running, retains blocker until retired',
      () async {
        final ids = await Future.wait([run('a'), run('b'), run('c')]);
        await featureTurns();
        await owner.stopAdmission();
        await owner.cancelPending();
        await expectLater(run('late'), failure('SHUTTING_DOWN'));
        for (final c in port.channels) {
          c.finish(retire: false);
        }
        await featureTurns();
        expect(store.get(ids.last)!.state, 'cancelled');
        expect(store.get(ids.first)!.state, 'unknown');
        expect(activity.blocker, UpdateBlocker.mcp);
        for (final c in port.channels) {
          c.closed.complete();
        }
        await owner.drain();
        expect(activity.blocker, isNull);
      },
    );
    test(
      'late raw send guard enforces timeout even before the timer callback',
      () async {
        port.deferSend = true;
        final id = await run('deadline', timeout: 100);
        await featureTurns();
        final channel = port.channels.single;
        h.clock.elapsed += const Duration(milliseconds: 100);
        expect(channel.guard, failure('CANCELLED'));
        expect(channel.sent, isFalse);
        channel.finish(failure: 'SSH_EXEC_SEND_FAILED');
        await featureTurns();
        final row = store.get(id)!;
        expect(row.state, 'cancelled');
        expect(row.reason, 'TIMEOUT');
        expect(row.cancelRequested, isTrue);
      },
    );
    test(
      'async open failures are diagnosed once and only for the owning grant',
      () async {
        port.deferSend = true;
        for (final code in [
          'SSH_CHANNEL_LIMIT',
          'SSH_CHANNEL_OPEN_FAILED',
          'SSH_EXEC_SEND_FAILED',
          'SSH_EXEC_REJECTED',
        ]) {
          final id = await run(code);
          await featureTurns();
          port.channels.last.sent = code == 'SSH_EXEC_REJECTED';
          port.channels.last.finish(failure: code);
          await featureTurns();
          expect(owner.read(actor, id).reason, code);
          expect(await run(code), id);
        }
        final events = h.grants.diagnostics.recent((
          actor.clientId,
          actor.grantVersion,
        ), 10);
        expect(events.map((e) => e['stage']), [
          'send',
          'send',
          'open_channel',
          'open_channel',
        ]);
        expect(events.map((e) => e['reason']), [
          'SSH_EXEC_REJECTED',
          'SSH_EXEC_SEND_FAILED',
          'UNKNOWN',
          'SSH_CHANNEL_LIMIT',
        ]);
        expect(h.grants.diagnostics.recent((actor.clientId, 2), 10), isEmpty);
      },
    );
    test(
      'eviction releases memory even while SSH retirement is pending',
      () async {
        final id = await run('not-retired');
        await featureTurns();
        final first = port.channels.single;
        first.finish(exit: 0, retire: false);
        await featureTurns();
        expect(owner.retainedOutputBytes(id), 512 * 1024);
        for (var i = 0; i < 64; i++) {
          await run('next-$i');
          await featureTurns();
          port.channels.last.finish(exit: 0);
          await featureTurns();
        }
        expect(owner.outputs.available(id), isFalse);
        expect(owner.retainedOutputBytes(id), 0);
        expect(activity.blocker, UpdateBlocker.mcp);
        first.closed.complete();
        await featureTurns();
        expect(activity.blocker, isNull);
      },
    );
    test('invalidated owner stops its queue and active channels', () async {
      final ids = await Future.wait([run('a'), run('b'), run('c')]);
      await featureTurns();
      owner.invalidateClient(actor.clientId);
      await featureTurns();
      expect(port.channels, hasLength(2));
      for (final channel in port.channels) {
        expect(channel.stops, 1);
        channel.finish(terminated: true);
      }
      await featureTurns();
      for (final id in ids) {
        expect(store.get(id)!.state, 'cancelled');
      }
    });
  });
  test(
    'two concurrent reservations create only one intent and preserve scope',
    () async {
      final results = await Future.wait([reserve(), reserve()]);
      expect(results.where((v) => v.created), hasLength(1));
      final r = results.first.record;
      expect(results.last.record.operationId, r.operationId);
      expect(r.state, 'queued');
      expect(
        (await reserve(guard: () => fail('replay requires no SSH'))).created,
        isFalse,
      );
      await expectLater(
        reserve(command: 'different'),
        failure('IDEMPOTENCY_CONFLICT'),
      );
      await expectLater(
        reserve(timeout: 60001),
        failure('IDEMPOTENCY_CONFLICT'),
      );
      expect(
        store.lookup(grant, profile, 'repeat')!.operationId,
        r.operationId,
      );
      expect(store.lookup((grant.$1, 2), profile, 'repeat'), isNull);
      expect(await store.metadata(r), (key: 'repeat', taskId: 'daily'));
      expect(purposes, everyElement(startsWith('serverdeck/012/')));
      expect(
        utf8.decode(r.protectedMetadata, allowMalformed: true),
        isNot(contains('daily')),
      );
      expect(OperationRecordSchema.properties.keys, isNot(contains('command')));
    },
  );
  test(
    'restart cancels queued and marks running unknown without replay',
    () async {
      final a = (await reserve()).record;
      final b = (await reserve(key: 'b')).record;
      await store.start(b.operationId, () {});
      store.dispose();
      store = create();
      await store.initialize();
      expect(store.get(a.operationId)!.state, 'cancelled');
      expect(store.get(b.operationId)!.state, 'unknown');
      expect(store.get(b.operationId)!.reason, 'COMMAND_RESULT_UNKNOWN');
      expect((await reserve(key: 'b')).created, isFalse);
    },
  );
  test('failed commits do not publish or admit a second execution', () async {
    h.repository.failCommit = true;
    await expectLater(reserve(), failure('STORAGE_UNAVAILABLE'));
    expect(store.lookup(grant, profile, 'repeat'), isNull);
    final id = (await reserve()).record.operationId;
    h.repository.failCommit = true;
    await expectLater(store.start(id, () {}), failure('STORAGE_UNAVAILABLE'));
    expect(store.get(id)!.state, 'queued');
    await store.start(id, () {});
    h.repository.failCommit = true;
    await expectLater(
      store.finish(id, state: 'completed', durationMs: 10, exitCode: 0),
      failure('STORAGE_UNAVAILABLE'),
    );
    expect((await reserve()).record.state, 'running');
    await expectLater(store.start(id, () {}), failure('CONFLICT'));
    await store.finish(id, state: 'completed', durationMs: 10, exitCode: 0);
    final late = await store.finish(id, state: 'unknown', durationMs: 100);
    expect(late.state, 'completed');
    expect(late.exitCode, 0);
    store.dispose();
    store = create();
    await store.initialize();
    expect((await reserve()).record.durationMs, 10);
  });
  test(
    'queued cancellation and retention expire exactly at thirty UTC days',
    () async {
      final id = (await reserve()).record.operationId;
      final cancelled = await store.cancel(id, 3, guard: () {});
      expect(cancelled.state, 'cancelled');
      expect(cancelled.cancelRequested, isTrue);
      h.clock.advance(
        const Duration(days: 30) - const Duration(milliseconds: 1),
      );
      expect((await store.cancel(id, 4, guard: () {})).durationMs, 3);
      expect(store.lookup(grant, profile, 'repeat')!.operationId, id);
      h.clock.advance(const Duration(milliseconds: 1));
      expect(store.get(id), isNull);
      expect(store.lookup(grant, profile, 'repeat'), isNull);
      await expectLater(
        store.cancel(id, 5, guard: () {}),
        failure('OPERATION_NOT_FOUND'),
      );
      expect(h.repository.read((r) => r.operationCount()), 1);
      expect((await reserve()).created, isTrue);
      expect(h.repository.read((r) => r.operationCount()), 1);
    },
  );
  test(
    'active receipts block deletion and follow target changes only as history',
    () async {
      final id = (await reserve()).record.operationId;
      await expectLater(
        h.repository.write((r) => r.deleteProfile(profile)),
        throwsA(isA<OperationFailure>()),
      );
      await h.repository.write(
        (r) => r.putProfile(r.profile(profile)!..displayName = 'new'),
      );
      expect((await reserve()).created, isFalse);
      await h.repository.write(
        (r) => r.putProfile(r.profile(profile)!..username = 'different'),
      );
      await expectLater(reserve(), failure('TARGET_CHANGED'));
      await expectLater(store.start(id, () {}), failure('TARGET_CHANGED'));
      expect(store.get(id)!.targetChanged, isTrue);
      await store.cancel(id, 5, guard: () {});
      await h.repository.write((r) => r.deleteProfile(profile));
      expect(store.get(id), isNull);
    },
  );
  test(
    'per-profile and global admission and dispatch caps preserve replay',
    () async {
      final first = profile;
      final owners = [
        first,
        for (int i = 1; i <= 8; i++) await h.create(host: 'node$i.invalid'),
      ];
      final ids = <String>[];
      for (final p in owners.take(8)) {
        profile = p;
        for (int i = 0; i < 4; i++) {
          ids.add((await reserve(key: 'test$i')).record.operationId);
        }
        await expectLater(reserve(), failure('RESOURCE_EXHAUSTED'));
      }
      profile = owners.last;
      await expectLater(reserve(), failure('RESOURCE_EXHAUSTED'));
      profile = first;
      expect((await reserve(key: 'test0')).created, isFalse);
      await store.start(ids[0], () {});
      await store.start(ids[1], () {});
      await expectLater(
        store.start(ids[2], () {}),
        failure('RESOURCE_EXHAUSTED'),
      );
      for (int i = 1; i <= 6; i++) {
        await store.start(ids[4 * i], () {});
      }
      await expectLater(
        store.start(ids[28], () {}),
        failure('RESOURCE_EXHAUSTED'),
      );
      await store.finish(
        ids[0],
        state: 'completed',
        durationMs: 300,
        exitCode: 0,
      );
      expect((await store.start(ids[28], () {})).state, 'running');
    },
  );
  test(
    'full history replaces the oldest completion but keeps active receipts',
    () async {
      final receipt = (await reserve()).record;
      for (var i = 1; i < 10000; i++) {
        h.repository.state.operations['op$i'] = OperationRecord()
          ..profileId = profile
          ..operationId = 'op$i'
          ..state = 'completed'
          ..keyDigest = 'digest$i'
          ..endedAt = h.clock.now() - i;
      }
      expect((await reserve(key: 'overflow')).created, isTrue);
      expect(store.get('op9999'), isNull);
      expect(store.get('op9998')!.state, 'completed');
      expect(store.get(receipt.operationId)!.state, 'queued');
      expect((await reserve()).record.operationId, receipt.operationId);
      expect(h.repository.state.operations, hasLength(10000));
    },
  );
  test(
    'revalidate grant inside transaction, including duplicate replay',
    () async {
      await reserve();
      var checks = 0;
      await expectLater(
        store.reserve(
          grant: grant,
          profileId: profile,
          key: 'repeat',
          taskId: 'daily',
          timeoutMs: 60000,
          kind: 'exec',
          payload: {'command': 'sensitive'},
          authorize: () {
            if (++checks == 2)
              throw const OperationFailure(FailureCode.accessRevoked);
          },
          requireConnected: () {},
        ),
        throwsA(isA<OperationFailure>()),
      );
      expect(checks, 2);
    },
  );
  OperationOutputPool outputs([String epoch = 'epoch']) => OperationOutputPool(
    cursors: OperationCursors(store, epoch),
    now: h.clock.monotonic,
  );
  test(
    'separate streams drain split UTF-8, OSC, CSI, controls and terminal tail',
    () {
      final pool = outputs();
      final output = pool.reserve('op');
      final bytes = utf8.encode('Я😀');
      output.add([27, 91, 51], stderr: false);
      output.add(utf8.encode('1m'), stderr: false);
      output.add(bytes.take(4).toList(), stderr: false);
      output.add(utf8.encode('e\r\n'), stderr: true);
      final first = pool.page('op', grant);
      expect(first.stdout, 'Я');
      expect(first.stderr, 'e\n');
      expect(first.truncated, isFalse);
      output.add([...bytes.skip(4), 27, 93, 65], stderr: false);
      final next = pool.page('op', grant, cursor: first.nextCursor);
      expect(next.stdout, '😀');
      expect(next.stderr, isEmpty);
      output.add([66, 27, 92, 9, 65, 0, 27, 91], stderr: false);
      pool.finish('op');
      final tail = pool.page('op', grant, cursor: next.nextCursor);
      expect(tail.stdout, '\tA');
      expect(tail.nextCursor, isNull);
      expect(tail.truncated, isFalse);
      expect(
        pool.page('op', grant, plain: false).stdout,
        contains('\x1b[31mЯ😀'),
      );
    },
  );
  test('joint byte and line budgets never split Unicode, cursor binds operation, grant, mode and epoch', () {
    final pool = outputs();
    final output = pool.reserve('first');
    output.add(utf8.encode('a😀\nb'), stderr: false);
    output.add(utf8.encode('ok\n'), stderr: true);
    pool.finish('first');
    final first = pool.page('first', grant, maxBytes: 4);
    expect(first.stdout, 'a');
    expect(first.stderr, isEmpty);
    final cursor = first.nextCursor!;
    final second = pool.page('first', grant, cursor: cursor, maxLines: 1);
    expect(second.stdout, '😀\n');
    expect(second.stderr, isEmpty);
    final third = pool.page(
      'first',
      grant,
      cursor: second.nextCursor,
      maxLines: 1,
    );
    expect(third.stdout, 'b');
    expect(third.stderr, isEmpty);
    expect(pool.page('first', grant, cursor: third.nextCursor).stderr, 'ok\n');
    pool.reserve('other');
    expect(
      () => pool.page('other', grant, cursor: cursor),
      failure('INVALID_CURSOR'),
    );
    expect(
      () => pool.page('first', grant, plain: false, cursor: cursor),
      failure('INVALID_CURSOR'),
    );
    expect(
      () => pool.page('first', (grant.$1, 2), cursor: cursor),
      failure('INVALID_CURSOR'),
    );
    expect(
      () => pool.page('first', grant, cursor: '${cursor}x'),
      failure('INVALID_CURSOR'),
    );
    final restarted = outputs('other')..reserve('first');
    expect(
      () => restarted.page('first', grant, cursor: cursor),
      failure('HISTORY_GAP'),
    );
    h.clock.advance(const Duration(minutes: 10));
    expect(() => pool.page('first', grant), failure('OUTPUT_EXPIRED'));
    expect(
      () => restarted.page('first', grant, cursor: cursor),
      failure('HISTORY_GAP'),
    );
  });
  test('invalid input and incomplete EOF mark loss but valid replacement glyph does not', () {
    final pool = outputs();
    final buffer = pool.reserve('op');
    buffer.add(utf8.encode('�'), stderr: true);
    expect(pool.page('op', grant).truncated, isFalse);
    buffer.add([0xf0, 0x90], stderr: true);
    expect(pool.page('op', grant).stderr, '�');
    buffer.add([0x80, 65, 0xf5], stderr: false);
    expect(pool.page('op', grant).truncated, isTrue);
    pool.finish('op');
    final page = pool.page('op', grant);
    expect(page.stderr, '��');
    expect(page.stdout, '�A�');
  });
  test('stream caps and shared eviction never evict a running buffer', () {
    final pool = outputs();
    for (var i = 0; i < 64; i++) {
      pool.reserve('op$i');
    }
    expect(() => pool.reserve('overflow'), failure('RESOURCE_EXHAUSTED'));
    pool.finish('op3');
    final last = pool.reserve('last');
    expect(pool.available('op3'), isFalse);
    expect(pool.available('op0'), isTrue);
    last.add(List.filled(262143, 65), stderr: false);
    last.add([66], stderr: false);
    last.add(List.filled(262144, 67), stderr: true);
    expect(last.truncated, isFalse);
    last.add([68], stderr: true);
    expect(last.truncated, isTrue);
    pool.finish('last');
    var bytes = 0;
    String? cursor;
    do {
      final page = pool.page('last', grant, cursor: cursor, maxBytes: 65536);
      bytes += page.stdout.length + page.stderr.length;
      cursor = page.nextCursor;
    } while (cursor != null);
    expect(bytes, 524288);
    pool.dispose();
    expect(pool.available('last'), isFalse);
  });
  test('shared endpoint replacement invalidates history and rollback preserves prior targets', () async {
    final endpoint = h.repository.state.profiles[profile]!.endpointId;
    await h.repository.write(
      (r) => r.putEndpoint(r.endpoint(endpoint)!..acceptedFingerprint = 'old'),
    );
    final id = (await reserve()).record.operationId;
    h.repository.failCommit = true;
    await expectLater(
      h.repository.write(
        (r) =>
            r.putEndpoint(r.endpoint(endpoint)!..acceptedFingerprint = 'new'),
      ),
      throwsStateError,
    );
    expect(store.get(id)!.targetChanged, isFalse);
    await h.repository.write(
      (r) => r.putEndpoint(r.endpoint(endpoint)!..acceptedFingerprint = 'new'),
    );
    expect(store.get(id)!.targetChanged, isTrue);
    await expectLater(reserve(), failure('TARGET_CHANGED'));
  });
  test(
    'profile owner rejects deletion before closing SSH for active work',
    () async {
      final connection = await h.connect(profile);
      await reserve();
      final result = await h.profiles.deleteProfile(
        h.actors.ui,
        profile,
        expectedRevision: 1,
        confirmed: true,
      );
      expect(result.error?.code, FailureCode.conflict);
      expect(connection.closeCalls, 0);
      expect(h.repository.state.profiles.containsKey(profile), isTrue);
    },
  );
  test('a protection failure does not replace the operation key or expose exception details', () async {
    await reserve();
    final previous = h.repository.state.security.protectedOperationKey!
        .toList();
    store.dispose();
    var failProtection = true;
    store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: mask,
      unprotect: (bytes, purpose) async {
        if (failProtection) throw StateError('sensitive cause');
        return mask(bytes, purpose);
      },
    );
    await expectLater(store.initialize(), failure('STORAGE_UNAVAILABLE'));
    expect(store.ready, isFalse);
    expect(h.repository.state.security.protectedOperationKey, previous);
    failProtection = false;
    await store.initialize();
    expect(store.ready, isTrue);
    expect((await reserve()).created, isFalse);
  });
  test(
    'old grant cannot reuse a caller-supplied key in a new namespace',
    () async {
      final id = (await reserve()).record.operationId;
      final result = await store.reserve(
        grant: (grant.$1, 2),
        profileId: profile,
        kind: 'exec',
        key: 'repeat',
        timeoutMs: 60000,
        payload: {'command': 'sensitive'},
        authorize: () {},
        requireConnected: () {},
      );
      expect(result.created, isTrue);
      expect(result.record.operationId, isNot(id));
      expect(store.lookup(grant, profile, 'repeat')!.operationId, id);
    },
  );
  test('key loss cannot silently regenerate over receipts', () async {
    await reserve();
    await h.repository.write(
      (r) => r.putSecurity(r.security..protectedOperationKey = null),
    );
    store.dispose();
    store = create();
    await expectLater(store.initialize(), failure('STORAGE_UNAVAILABLE'));
    expect(h.repository.read((r) => r.security.protectedOperationKey), isNull);
  });
}
