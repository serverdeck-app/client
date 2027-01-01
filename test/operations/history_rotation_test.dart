import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/operations/command_queries.dart';
import 'package:serverdeck/operations/models.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/command_port.dart';
import '../fixtures/domain_repository.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';
import '../mcp/router_contract_test.dart' show RouterOperations, rpc;

void main() {
  const capacity = 10000;
  late FeatureHarness h;
  late MemoryDomainRepository db;
  late McpActor actor;
  late SoftwareOwner software;
  late OperationStore store;
  late OperationOwner owner;
  late String profile, other;
  late int bindings;
  Future<void> Function()? onRead;

  Future<Uint8List> mask(Uint8List data, String _) async =>
      Uint8List.fromList(data);
  OperationStore buildStore() => OperationStore(
    repository: db,
    utcNow: h.clock.now,
    newId: h.newId,
    protect: mask,
    unprotect: (data, purpose) async {
      final callback = onRead;
      onRead = null;
      await callback?.call();
      return mask(data, purpose);
    },
  );
  Future<void> open() async {
    store = buildStore();
    await store.initialize();
    owner = OperationOwner(
      store: store,
      software: software,
      port: FakeCommands(),
      state: h.state,
      actors: h.actors,
      now: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
  }

  Future<void> close() async {
    await owner.dispose();
    store.dispose();
  }

  setUp(() async {
    bindings = 0;
    h = FeatureHarness();
    db = h.repository
      ..shareUnchangedRecords = true
      ..now = h.clock.now;
    profile = await h.create();
    other = await h.create(host: 'other.invalid');
    actor = h.actors.mcp(
      clientId: await issueOperationGrant(h),
      grantVersion: 1,
    );
    software = SoftwareOwner(
      gate: h.gate,
      repository: db,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    await open();
  });
  tearDown(() async {
    await close();
    await software.dispose();
    await h.dispose();
  });

  Matcher failure(String code) =>
      throwsA(isA<OperationException>().having((e) => e.code, 'code', code));
  Future<Reservation> reserve(
    String key, {
    String command = 'status',
    int version = 1,
  }) => store.reserve(
    grant: (actor.clientId, version),
    profileId: profile,
    key: key,
    kind: 'exec',
    timeoutMs: 60000,
    payload: {'command': command},
    authorize: () {},
    requireConnected: () => bindings++,
  );
  Future<String> finish(String key) async {
    final id = (await reserve(key)).record.operationId;
    await store.start(id, () {});
    await store.finish(id, state: 'unknown', durationMs: 1);
    return id;
  }

  Future<Map<String, dynamic>> report(
    String id, {
    String? target,
    bool end = false,
  }) => owner.checks!.report(actor, {
    'profileId': target ?? profile,
    'checkId': id,
    'sequence': end ? 2 : 1,
    'state': end ? 'blocked' : 'checking',
    if (end) 'blockedReason': 'SOURCE',
  });

  // Populate the other profile directly, without thousands of transactions.
  void fillOperations() {
    final state = db.state;
    for (var n = capacity; state.operations.length < capacity; n--) {
      final id = featureId(100000 + n);
      state.operations[id] = OperationRecord()
        ..id = n
        ..operationId = id
        ..profileId = other
        ..clientId = actor.clientId
        ..grantVersion = 1
        ..keyDigest = 'digest-$n'
        ..sequence = n
        ..state = 'completed'
        ..endedAt = h.clock.utc
        ..exitCode = 0;
    }
    state.security.operationSequence = capacity;
  }

  void fillChecks({bool pinOperations = false}) {
    final state = db.state;
    for (var n = capacity; state.checks.length < capacity; n--) {
      final id = featureId(200000 + n);
      final operation = pinOperations
          ? state.operations[featureId(100000 + n)]!
          : null;
      operation?.checkId = id;
      state.checks[id] = CheckRecord()
        ..id = n
        ..checkId = id
        ..profileId = other
        ..cardId = featureId(300000 + n)
        ..clientId = actor.clientId
        ..endedAt = pinOperations ? null : h.clock.utc
        ..stages = [
          CheckStage()
            ..ordinal = n + 2
            ..state = pinOperations ? 'installing' : 'blocked'
            ..operationId = operation?.operationId
            ..at = h.clock.utc,
        ];
    }
    state.security.checkSequence = capacity + 2;
  }

  Future<McpSession> openSession() async {
    final registry = ToolSchemas(operationRegistry());
    final session = McpRouter(
      operations: RouterOperations(),
      grants: h.grants,
      schemas: registry,
      release: 'unit',
      commands: owner,
      software: software,
    ).session(actor);
    await session.handle(
      rpc(0, 'initialize', {
        'protocolVersion': '2025-11-25',
        'capabilities': {},
        'clientInfo': {'name': 'unit', 'version': '1'},
      }),
    );
    await session.handle({
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    });
    return session;
  }

  test('MCP exposes the retained observation but never returns a guard or replays an evicted action', () async {
    final session = await openSession();
    var request = 0;
    Future<dynamic> invoke(String name, Map<String, dynamic> args) async {
      final response = await session.handle(
        rpc(++request, 'tools/call', {'name': name, 'arguments': args}),
      );
      final result = response?['result'] as Map?;
      return result == null ? response : result['structuredContent'];
    }

    final capabilities = (await invoke('system.capabilities', {}))['value'];
    expect(capabilities['limits']['maxOperationsHistory'], historyCapacity);
    expect(capabilities['limits']['maxChecks'], historyCapacity);
    final bundle = jsonDecode(File('assets/codex.json').readAsStringSync());
    final skill =
        bundle['plugins/serverdeck/skills/serverdeck-server-updates/SKILL.md']
            as String;
    for (final name in [
      'software.updates.check',
      'updates.report',
      'updates.history',
      'fleet.snapshot',
      'commands.execute',
      'commands.get',
      'commands.list',
    ]) {
      expect(skill, contains(name));
      expect(capabilities['tools'], contains(name));
    }
    final key = {'profileId': profile, 'idempotencyKey': 'old-action'};
    final id = await finish('old-action');
    final check = h.newId();
    await report(check);
    final last = await report(check, end: true);
    h.clock.utc += 50;
    fillChecks();
    fillOperations();
    await report(h.newId(), target: other);
    await reserve('new');
    final guard = db.state.historyGuards.values.singleWhere(
      (g) => g.fingerprint != null,
    );
    final replay = await invoke('commands.execute', {
      ...key,
      'command': 'status',
      'waitMs': 0,
    });
    expect(replay['error']['code'], 'HISTORY_GAP');
    expect(replay['error']['retryable'], isFalse);
    expect(replay['error']['suggestedAction'], 'reconcile');
    expect(jsonEncode(replay), isNot(contains('old-action')));
    expect(jsonEncode(replay), isNot(contains(guard.fingerprint!)));
    expect((await invoke('commands.get', key))['error']['code'], 'HISTORY_GAP');
    expect(
      (await invoke('commands.get', {'operationId': id}))['error']['code'],
      'OPERATION_NOT_FOUND',
    );
    final duplicate = await invoke('updates.report', {
      'profileId': profile,
      'checkId': check,
      'sequence': 1,
      'state': 'checking',
    });
    expect(duplicate['error']['code'], 'REVISION_CONFLICT');
    final snapshot = await invoke('fleet.snapshot', {
      'profileIds': [profile],
      'view': 'updates',
    });
    expect(
      (snapshot['value']['items'] as List).single['observation'],
      last['observation'],
    );
    await h.grants.revoke(h.actors.ui, actor.clientId, confirmed: true);
    final denied = await invoke('commands.get', key);
    expect(denied['error']['message'], 'ACCESS_DENIED');
    expect(denied.containsKey('value'), isFalse);
    expect(owner.activeCount, 0);
  });

  void expectRedacted(Map<String, Object?> frame, String code) {
    final dynamic result = frame['result'];
    expect(result, isNotNull, reason: '$frame');
    final body = result['structuredContent'];
    expect(body['error']['code'], code);
    expect(body.containsKey('value'), isFalse);
    expect(jsonDecode(result['content'][0]['text'] as String), body);
    expect(jsonEncode(frame), isNot(contains('private-key')));
  }

  for (final tool in ['updates.history', 'commands.list']) {
    for (final boundary in ['decrypt', 'session', 'pipe']) {
      test(
        '$tool rejects expiry at $boundary without a capacity rotation',
        () async {
          final session = await openSession();
          final id = h.newId();
          await report(id);
          await report(id, end: true);
          await finish('private-key');
          h.clock.utc += OperationStore.retentionMs - 1;
          if (boundary == 'decrypt') {
            // Expired logically, both records still present on disk.
            onRead = () async {
              h.clock.utc++;
            };
          } else if (boundary == 'session') {
            final before = db.state;
            h.clock.utc++;
            await store.prune();
            final after = db.state;
            h.clock.utc--;
            db.state = before;
            var writes = 0;
            db.beforeWrite = () async {
              if (++writes == 2) {
                h.clock.utc++;
                db.state = after;
              }
            };
          }
          final scope = McpResponseScope();
          final frame = await session.handle(
            rpc(1, 'tools/call', {
              'name': tool,
              'arguments': {'profileId': profile},
            }),
            responseScope: scope,
          );
          db.beforeWrite = null;
          if (boundary == 'pipe') {
            expect((frame!['result'] as Map)['isError'], isFalse);
            h.clock.utc++;
            await store.prune();
            // Reuse both public identifiers, even with the same reported facts.
            await report(id);
            await report(id, end: true);
            await finish('private-key');
          }
          expect(store.checkRotation, 0);
          expect(store.operationRotation, 0);
          final reply = session.checkResponse(scope, frame!);
          expectRedacted(reply, 'HISTORY_GAP');
          expect(jsonEncode(reply), isNot(contains(id)));
        },
      );
    }
  }

  for (final changeTarget in [false, true]) {
    test(
      'rotation during metadata read reconciles the original key, changed target=$changeTarget',
      () async {
        final session = await openSession();
        await finish('private-key');
        h.clock.utc++;
        fillOperations();
        onRead = () async {
          await reserve('new');
          if (changeTarget)
            await db.write(
              (r) => r.putProfile(r.profile(profile)!..username = 'changed'),
            );
        };
        final response = await session.handle(
          rpc(1, 'tools/call', {
            'name': 'commands.get',
            'arguments': {
              'profileId': profile,
              'idempotencyKey': 'private-key',
            },
          }),
        );
        expectRedacted(
          response!,
          changeTarget ? 'TARGET_CHANGED' : 'HISTORY_GAP',
        );
      },
    );
  }

  for (final sameCheck in [false, true]) {
    test(
      'replay during decryption requires its own retained stage, same check=$sameCheck',
      () async {
        final session = await openSession();
        final id = h.newId();
        await report(id);
        final original = await report(id, end: true);
        h.clock.utc++;
        fillChecks();
        if (!sameCheck)
          db.state.checks[featureId(210000)]!.endedAt = h.clock.utc - 2;
        onRead = () async {
          await report(h.newId(), target: other);
        };
        final frame = await session.handle(
          rpc(1, 'tools/call', {
            'name': 'updates.report',
            'arguments': {
              'profileId': profile,
              'checkId': id,
              'sequence': 2,
              'state': 'blocked',
              'blockedReason': 'SOURCE',
            },
          }),
        );
        if (sameCheck) {
          expectRedacted(frame!, 'REVISION_CONFLICT');
          expect(jsonEncode(frame), isNot(contains(id)));
        } else {
          final dynamic result = frame!['result'];
          expect(result['structuredContent']['value'], original);
        }
      },
    );
  }

  for (final (fleet, changeFirst) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    test(
      'keyed reply preserves target change across rotation, fleet=$fleet, changeFirst=$changeFirst',
      () async {
        final session = await openSession();
        final id = await finish('private-key');
        h.clock.utc++;
        fillOperations();
        if (!fleet) await reserve('new');
        final scope = McpResponseScope();
        final frame = (await session.handle(
          rpc(1, 'tools/call', {
            'name': fleet ? 'fleet.execute' : 'commands.get',
            'arguments': {
              'idempotencyKey': 'private-key',
              if (fleet) ...{
                'profileIds': [profile, featureId(900000)],
                'command': 'status',
                'waitMs': 0,
              } else
                'profileId': profile,
            },
          }),
          responseScope: scope,
        ))!;
        Future<void> changeTarget() => db.write(
          (r) => r.putProfile(r.profile(profile)!..username = 'changed'),
        );
        if (changeFirst) {
          await changeTarget();
        } else if (fleet) {
          await reserve('new');
        }
        void verify(Map<String, Object?> reply, String code) {
          if (!fleet) return expectRedacted(reply, code);
          final dynamic result = reply['result'];
          final body = result['structuredContent'];
          expect(body['value']['items'][0]['error']['code'], code);
          expect(body['value']['items'][1]['error']['code'], 'NOT_FOUND');
          expect(jsonDecode(result['content'][0]['text'] as String), body);
          expect(jsonEncode(reply), isNot(contains(id)));
          expect(jsonEncode(reply), isNot(contains('private-key')));
          expect(owner.activeCount, 0);
        }

        final first = session.checkResponse(scope, frame);
        verify(first, changeFirst ? 'TARGET_CHANGED' : 'HISTORY_GAP');
        if (changeFirst) {
          expect(store.get(id)!.targetChanged, isTrue);
          await reserve('new');
        } else {
          await changeTarget();
        }
        expect(store.get(id), isNull);
        expect(
          () => store.lookup(grantOf(actor), profile, 'private-key'),
          failure('TARGET_CHANGED'),
        );
        verify(session.checkResponse(scope, first), 'TARGET_CHANGED');
      },
    );
  }

  for (final tool in [
    'commands.get',
    'commands.list',
    'updates.history',
    'updates.report',
  ]) {
    for (final outer in [false, true]) {
      test(
        '$tool reconciles rotation at the ${outer ? "pipe" : "session"} response boundary',
        () async {
          final session = await openSession();
          final id = h.newId();
          await report(id);
          await report(id, end: true);
          await finish('private-key');
          h.clock.utc++;
          await finish('recent');
          final args = <String, dynamic>{'profileId': profile};
          if (tool == 'commands.get') {
            args['idempotencyKey'] = 'private-key';
          } else if (tool == 'updates.report') {
            args.addAll({'checkId': id, 'sequence': 1, 'state': 'checking'});
          } else {
            args['limit'] = 1;
            final first = await session.handle(
              rpc(1, 'tools/call', {'name': tool, 'arguments': args}),
            );
            final dynamic result = first!['result'];
            args['cursor'] =
                result['structuredContent']['value']['nextCursor'] as String;
          }
          fillChecks();
          fillOperations();
          final before = db.state;
          if (tool.startsWith('updates.')) {
            await report(h.newId(), target: other);
          } else {
            await reserve('new');
          }
          // Publish the precomputed transaction while the response is pending.
          final rotated = db.state;
          db.state = before;
          var writes = 0;
          if (!outer) {
            db.beforeWrite = () async {
              if (++writes == 2) db.state = rotated;
            };
          }
          final scope = McpResponseScope();
          final frame = await session.handle(
            rpc(2, 'tools/call', {'name': tool, 'arguments': args}),
            responseScope: scope,
          );
          db.beforeWrite = null;
          if (outer) {
            expect((frame!['result'] as Map)['isError'], isFalse);
            db.state = rotated;
          }
          expectRedacted(
            session.checkResponse(scope, frame!),
            tool == 'updates.report' ? 'REVISION_CONFLICT' : 'HISTORY_GAP',
          );
        },
      );
    }
  }

  test('operation rotation commits only with new admission and fences old keys after reopen', () async {
    final old = await finish('old');
    h.clock.utc += 50;
    fillOperations();
    expect((await reserve('old')).created, isFalse);
    await expectLater(
      reserve('old', command: 'changed'),
      failure('IDEMPOTENCY_CONFLICT'),
    );
    db.failCommit = true;
    await expectLater(reserve('new'), failure('STORAGE_UNAVAILABLE'));
    expect(store.get(old)!.state, 'unknown');
    expect(store.lookup(grantOf(actor), profile, 'new'), isNull);
    final results = await Future.wait([reserve('new'), reserve('new')]);
    expect(results.where((r) => r.created), hasLength(1));
    expect(db.state.operations, hasLength(capacity));
    expect(store.get(old), isNull);
    await close();
    await open();
    final count = bindings;
    expect(
      () => store.lookup(grantOf(actor), profile, 'old'),
      failure('HISTORY_GAP'),
    );
    await expectLater(reserve('old'), failure('HISTORY_GAP'));
    await expectLater(
      reserve('old', command: 'other'),
      failure('IDEMPOTENCY_CONFLICT'),
    );
    expect(bindings, count);
    expect((await reserve('old', version: 2)).created, isTrue);
    await db.write(
      (r) => r.putProfile(r.profile(profile)!..username = 'changed'),
    );
    await expectLater(reserve('old'), failure('TARGET_CHANGED'));
    expect(
      () => store.lookup(grantOf(actor), profile, 'old'),
      failure('TARGET_CHANGED'),
    );
  });

  test('eviction skips live work and completed installation evidence, then breaks ties by id', () async {
    fillOperations();
    final rows = db.state.operations;
    final queued = featureId(100001),
        proof = featureId(100002),
        check = h.newId();
    rows[queued]!
      ..endedAt = null
      ..state = 'queued';
    rows[proof]!
      ..endedAt = h.clock.utc - 1
      ..checkId = check;
    db.state.checks[check] = CheckRecord()
      ..checkId = check
      ..profileId = other
      ..clientId = actor.clientId
      ..stages = [
        CheckStage()
          ..state = 'installing'
          ..at = h.clock.utc
          ..operationId = proof,
      ];
    await reserve('first');
    expect(store.get(queued)!.state, 'queued');
    expect(store.get(proof)!.exitCode, 0);
    expect(store.get(featureId(100003)), isNull);
    expect(store.get(featureId(100004)), isNotNull);
    await db.write(
      (r) => r.blockCheck(r.updateCheck(check)!, 'INSTALL', at: h.clock.utc),
    );
    await reserve('second');
    expect(store.get(proof), isNull);
    expect(db.state.operations, hasLength(capacity));
  });

  test(
    'an isolated replay guard prevents replacing a lost workspace key',
    () async {
      await finish('old');
      h.clock.utc += 50;
      fillOperations();
      await reserve('new');
      store.dispose();
      db.state.operations.clear();
      db.state.security = SecurityState();
      expect(db.read((r) => r.hasHistoryGuards), isTrue);
      final reopened = buildStore();
      addTearDown(reopened.dispose);
      await expectLater(reopened.initialize(), failure('STORAGE_UNAVAILABLE'));
      expect(db.state.security.operationKeyId, isNull);
    },
  );

  test(
    'both journals reject admission when all entries are active or pinned',
    () async {
      fillOperations();
      fillChecks(pinOperations: true);
      await expectLater(reserve('new'), failure('RESOURCE_EXHAUSTED'));
      await expectLater(report(h.newId()), failure('RESOURCE_EXHAUSTED'));
      expect(db.state.operations, hasLength(capacity));
      expect(db.state.checks, hasLength(capacity));
      expect(db.state.observations, isEmpty);
      expect(db.state.checks.values.every((c) => c.endedAt == null), isTrue);
    },
  );

  test('rotating a check preserves its last observation and rejects replay until the exact original deadline', () async {
    final id = h.newId();
    final first = await report(id);
    final last = await report(id, end: true);
    await finish('old');
    final deadline = h.clock.utc + OperationStore.retentionMs;
    h.clock.utc += 50;
    fillOperations();
    fillChecks();
    expect(await report(id), first);
    await expectLater(report(id, target: other), failure('REVISION_CONFLICT'));
    await expectLater(
      owner.checks!.report(actor, {
        'checkId': h.newId(),
        'profileId': other,
        'cardId': h.newId(),
        'expectedRevision': 1,
        'sequence': 1,
        'state': 'checking',
      }),
      failure('REVISION_CONFLICT'),
    );
    final next = h.newId();
    // Admission and response authorization only write the security record.
    db.failAfterWrite = 3;
    await expectLater(
      report(next, target: other),
      throwsA(featureFailure(FailureCode.storageUnavailable)),
    );
    db.failAfterWrite = null;
    expect(db.state.checks[id], isNotNull);
    expect(db.state.checks[next], isNull);
    await report(next, target: other);
    expect(db.state.checks, hasLength(capacity));
    expect(db.state.checks[id], isNull);
    await reserve('new');
    await close();
    await open();
    expect(
      await owner.checks!.local(h.actors.ui, profile, null, null),
      last['observation'],
    );
    expect(
      (await owner.checks!.history(actor, {'profileId': profile}))['items'],
      isEmpty,
    );
    h.clock.utc = deadline - 1;
    await store.prune();
    await expectLater(report(id), failure('REVISION_CONFLICT'));
    await expectLater(reserve('old'), failure('HISTORY_GAP'));
    h.clock.utc++;
    expect(store.lookup(grantOf(actor), profile, 'old'), isNull);
    await store.prune();
    expect(db.read((r) => r.hasHistoryGuards), isFalse);
    expect((await reserve('old')).created, isTrue);
    expect((await report(id))['state'], 'checking');
  });

  test('each journal invalidates its own cursors and profile deletion drops both replay fences', () async {
    final id = h.newId();
    await report(id);
    await report(id, end: true);
    await finish('old');
    h.clock.utc += 50;
    await finish('recent');
    fillOperations();
    fillChecks();
    final args = {'profileId': profile, 'limit': 1};
    final operationPage = await owner.history(actor, args);
    final checkPage = await owner.checks!.history(actor, args);
    final afterOperation = {...args, 'cursor': operationPage['nextCursor']!};
    final afterCheck = {...args, 'cursor': checkPage['nextCursor']!};
    await finish('new');
    await expectLater(
      owner.history(actor, afterOperation),
      failure('HISTORY_GAP'),
    );
    expect(
      (await owner.checks!.history(actor, afterCheck))['items'],
      hasLength(1),
    );
    await report(h.newId(), target: other);
    await expectLater(
      owner.checks!.history(actor, afterCheck),
      failure('HISTORY_GAP'),
    );
    await db.write((r) => r.deleteProfile(profile));
    expect(db.read((r) => r.hasHistoryGuards), isFalse);
    expect(store.lookup(grantOf(actor), profile, 'old'), isNull);
    expect(
      (await report(id, target: await h.create(host: 'new.invalid')))['state'],
      'checking',
    );
  });
}
