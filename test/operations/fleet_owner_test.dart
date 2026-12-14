import 'dart:convert';
import 'dart:async';

import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/domain/receipt_book.dart';

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/operations/command_port.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';

import '../fixtures/command_port.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';
import '../mcp/router_contract_test.dart' show rpc;

class _FleetPort implements CommandPort {
  final offline = <String>{};
  final sessions = <String, FakeCommands>{};
  int get count => sessions.values.fold(0, (sum, p) => sum + p.channels.length);
  @override
  CommandBinding bindCommand(Actor actor, String profileId) {
    if (offline.contains(profileId))
      throw const OperationException('NOT_CONNECTED');
    return sessions
        .putIfAbsent(profileId, FakeCommands.new)
        .bindCommand(actor, profileId);
  }
}

void main() {
  late FeatureHarness h;
  late SoftwareOwner software;
  late StreamController<void> ssh;
  late OperationOwner owner;
  late _FleetPort port;
  late McpSession session;
  late List<String> profiles;
  int sequence = 0;
  bool failDecrypt = false;
  Future<Uint8List> mask(Uint8List data, String _) async =>
      Uint8List.fromList(data);
  setUp(() async {
    failDecrypt = false;
    h = FeatureHarness(onClientInvalidated: (id) => owner.invalidateClient(id));
    profiles = [
      for (int i = 0; i < 7; i++) await h.create(host: 'unit-$i.invalid'),
    ];
    port = _FleetPort()..offline.add(profiles[3]);
    final store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: mask,
      unprotect: (bytes, purpose) {
        if (failDecrypt && purpose.contains('/check/'))
          throw StateError('temporary');
        return mask(bytes, purpose);
      },
    );
    await store.initialize();
    ssh = StreamController<void>.broadcast();
    software = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    owner = OperationOwner(
      software: software,
      sshState: (p) => port.offline.contains(p) ? 'disconnected' : 'connected',
      sshChanges: ssh.stream,
      store: store,
      port: port,
      state: h.state,
      actors: h.actors,
      now: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    final client = await issueOperationGrant(h);
    session = McpRouter(
      operations: h.operations,
      grants: h.grants,
      schemas: ToolSchemas(operationRegistry()),
      release: 'unit',
      commands: owner,
    ).session(h.actors.mcp(clientId: client, grantVersion: 1));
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
  });
  tearDown(() async {
    await owner.stopAdmission();
    for (final p in port.sessions.values) {
      for (final c in p.channels) {
        c.abort();
      }
    }
    await owner.cancelPending();
    await owner.drain();
    await owner.dispose();
    await software.dispose();
    await ssh.close();
    owner.store.dispose();
    await h.dispose();
  });
  Future<dynamic> invoke(String name, Map<String, dynamic> args) async {
    final r = await session.handle(
      rpc(++sequence, 'tools/call', {'name': name, 'arguments': args}),
    );
    return r?['result'] is Map ? (r!['result'] as Map)['structuredContent'] : r;
  }

  Map<String, dynamic> batch(List<String> ids) => {
    'profileIds': ids,
    'command': 'status',
    'idempotencyKey': 'fleet-key',
    'taskId': 'daily',
  };
  test('six hosts run despite one offline. Order and IDs survive single and subset replay', () async {
    final ids = profiles.reversed.toList();
    final r = await invoke('fleet.execute', batch(ids));
    expect(r['ok'], isTrue, reason: '$r');
    final items = r['value']['items'] as List;
    expect(items.map((e) => e['profileId']), ids);
    expect(items[3]['error']['code'], 'NOT_CONNECTED');
    expect(items.where((v) => v['operationId'] != null), hasLength(6));
    await featureTurns();
    expect(port.count, 6);
    port.offline.add(ids.first);
    final replay = await invoke('fleet.execute', batch([ids.last, ids.first]));
    expect(
      replay['value']['items'][1]['operationId'],
      items.first['operationId'],
    );
    final solo = await invoke(
      'commands.execute',
      batch([])
        ..remove('profileIds')
        ..['profileId'] = ids.first
        ..['waitMs'] = 0,
    );
    expect(solo['value']['operationId'], items.first['operationId']);
    expect(port.count, 6);
    final changed = await invoke(
      'fleet.execute',
      batch([ids.last, featureId(8100)])..['command'] = 'different',
    );
    expect(
      changed['value']['items'][0]['error']['code'],
      'IDEMPOTENCY_CONFLICT',
    );
    expect(changed['value']['items'][1]['error']['code'], 'NOT_FOUND');
  });
  test('a changed target is removed from both reply copies without losing other hosts', () async {
    final scope = McpResponseScope();
    final reply = await session.handle(
      rpc(++sequence, 'tools/call', {
        'name': 'fleet.execute',
        'arguments': batch(profiles),
      }),
      responseScope: scope,
    );
    final dynamic result = reply!['result'];
    final items = result['structuredContent']['value']['items'] as List;
    final first = items.first['operationId'] as String;
    final last = items.last['operationId'] as String;
    h.repository.state.operations[first]!.targetChanged = true;
    final checked = session.checkResponse(scope, reply);
    final dynamic response = checked['result'];
    expect(
      response['structuredContent']['value']['items'][0]['error']['code'],
      'OPERATION_NOT_FOUND',
    );
    expect(jsonEncode(checked), isNot(contains(first)));
    expect(
      jsonDecode(response['content'][0]['text'] as String),
      response['structuredContent'],
    );
    expect(
      response['structuredContent']['value']['items'][6]['operationId'],
      last,
    );
  });
  test('cancelled batch wait detaches after admission without cancelling any child', () async {
    final pending = invoke(
      'fleet.execute',
      batch(profiles)..['waitMs'] = 25000,
    );
    await featureTurns(30);
    expect(port.count, 6);
    await session.handle({
      'jsonrpc': '2.0',
      'method': 'notifications/cancelled',
      'params': {'requestId': sequence},
    });
    expect((await pending)['error']['code'], -32800);
    for (final p in port.sessions.values) {
      expect(p.channels.single.stops, 0);
    }
    final replay = await invoke('fleet.execute', batch(profiles));
    expect(replay['ok'], isTrue);
    expect(port.count, 6);
  });
  test('disconnected owner rejects binding before registration', () {
    expect(
      () => h.connections.bindCommand(h.actors.ui, profiles.first),
      throwsA(
        isA<OperationException>().having(
          (e) => e.code,
          'code',
          'NOT_CONNECTED',
        ),
      ),
    );
  });
  test('reject every malformed batch before the first admission', () async {
    for (final args in [
      batch([]),
      batch([...profiles, profiles.last]),
      batch([...profiles, 'invalid']),
      batch(List.generate(33, (i) => featureId(50 + i))),
      batch(profiles)..remove('idempotencyKey'),
      batch(profiles)..['command'] = 'я' * 16385,
      batch(profiles)..['waitMs'] = 25001,
    ]) {
      expect((await invoke('fleet.execute', args))['error']['code'], -32602);
    }
    expect(port.count, 0);
    expect(h.repository.state.operations, isEmpty);
  });
  test(
    'one wait budget covers all children and reports each observed state',
    () async {
      final pending = invoke(
        'fleet.execute',
        batch(profiles)..['waitMs'] = 250,
      );
      await featureTurns(30);
      expect(port.count, 6);
      port.sessions[profiles.first]!.channels.single.finish(exit: 0);
      await featureTurns();
      h.clock.advance(const Duration(milliseconds: 250));
      final result = await pending;
      final items = result['value']['items'] as List;
      expect(items.first['state'], 'completed');
      expect(items.last['state'], 'running');
      expect(items[3]['error']['code'], 'NOT_CONNECTED');
    },
  );

  Future<dynamic> snapshot([Map<String, dynamic> a = const {}]) =>
      invoke('fleet.snapshot', a);
  Future<String> seed() async {
    final id = h.newId();
    await h.repository.write((r) {
      final p = r.profile(profiles.first)!;
      r.putSoftwareCard(
        SoftwareCardRecord()
          ..profileId = p.profileId
          ..softwareId = id
          ..name = 'Sample'
          ..version = '1'
          ..service = 'sample'
          ..host = p.normalizedHost
          ..port = p.port
          ..username = p.username
          ..endpointId = p.endpointId
          ..updateInstructions = 'from package',
      );
    });
    return id;
  }

  test('summary includes offline host, updates and health reflect process mismatch', () async {
    final card = await seed();
    final first = await snapshot();
    expect(first['ok'], isTrue, reason: '$first');
    final items = first['value']['items'] as List;
    expect(items, hasLength(7));
    expect(items[3]['ssh'], 'disconnected');
    expect(items.first['healthy'], isNull);
    final scope = {
      'checkId': h.newId(),
      'profileId': profiles.first,
      'cardId': card,
    };
    await invoke('updates.report', {
      ...scope,
      'state': 'checking',
      'sequence': 1,
      'expectedRevision': 1,
    });
    await invoke('updates.report', {
      ...scope,
      'state': 'blocked',
      'sequence': 2,
      'blockedReason': 'RESTART',
      'observation': {
        'healthStatus': 'unhealthy',
        'runningVersion': '1',
        'installedVersion': '2',
        'restartRequired': true,
      },
    });
    final health =
        (await snapshot({'view': 'health'}))['value']['items'] as List;
    final row = health.singleWhere((v) => v['cardId'] == card);
    expect(row['runningVersion'], '1');
    expect(row['healthStatus'], 'unhealthy');
    expect(row['blockedReason'], 'RESTART');
    expect(row['restartRequired'], true);
    final summary = (await snapshot())['value']['items'].first;
    expect(summary['healthy'], 0);
    expect(summary['updates'], isNull);
    final software = (await snapshot({
      'view': 'software',
      'query': 'amPle',
    }))['value']['items'].single;
    expect(software['version'], '1');
    expect(software['cardId'], card);
    expect(software['updateInstructions'], 'from package');
    expect(software['observation']['installedVersion'], '2');
  });
  test(
    'delta, reset in compact projection, wait and removal from query',
    () async {
      final card = await seed();
      final scope = {
        'view': 'software',
        'fields': ['version'],
        'compact': true,
        'query': 'sample',
      };
      final rev = (await snapshot(scope))['value']['revision'];
      final query = {...scope, 'changedSince': rev};
      expect(
        (await snapshot(query))['value'].keys,
        unorderedEquals(['notModified', 'revision']),
      );
      final wait = invoke('events.wait', query);
      await featureTurns();
      expect(owner.feed.waiters, 1);
      await h.repository.write(
        (r) => r.putSoftwareCard(
          r.softwareCard(card)!
            ..version = null
            ..revision = 2,
        ),
      );
      final reset = (await wait)['value'];
      expect(reset['items'].single, {
        'profileId': profiles.first,
        'cardId': card,
        'version': null,
      });
      expect(owner.feed.waiters, 0);
      await h.repository.write(
        (r) => r.putSoftwareCard(
          r.softwareCard(card)!
            ..name = 'other'
            ..revision = 3,
        ),
      );
      expect((await snapshot(query))['value']['items'].single['deleted'], true);
      expect(
        (await snapshot({
          ...query,
          'fields': ['name'],
        }))['error']['code'],
        'INVALID_CURSOR',
      );
    },
  );
  test('SSH change breaks pagination, wait continues via snapshot', () async {
    final first = (await snapshot({'limit': 1}))['value'];
    expect(first['revision'], isNull);
    final rev = (await snapshot())['value']['revision'];
    port.offline.addAll(profiles);
    ssh.add(null);
    await featureTurns();
    expect(
      (await snapshot({'cursor': first['nextCursor']}))['error']['code'],
      'HISTORY_GAP',
    );
    final delta = {'changedSince': rev, 'limit': 2};
    final page = (await invoke('events.wait', delta))['value'];
    expect(page['items'], hasLength(2));
    final tail = (await snapshot({
      ...delta,
      'limit': 10,
      'cursor': page['nextCursor'],
    }))['value'];
    expect(tail['items'], hasLength(4));
    expect(tail['revision'], isNotNull);
    expect(
      (await invoke('events.wait', {
        'changedSince': tail['revision'],
        'waitMs': 0,
      }))['value']['notModified'],
      true,
    );
  });

  for (final method in ['full', 'delta', 'events.wait']) {
    test(
      'health transition in previously emitted row invalidates $method continuation',
      () async {
        final card = await seed();
        final scope = {'view': 'health', 'limit': 1};
        final initial = (await snapshot({
          'view': 'health',
        }))['value']['revision'];
        final os = {'profileId': profiles.first, 'checkId': h.newId()};
        await invoke('updates.report', {
          ...os,
          'sequence': 1,
          'state': 'checking',
        });
        await invoke('updates.report', {
          ...os,
          'sequence': 2,
          'state': 'blocked',
          'blockedReason': 'HEALTH',
          'observation': {
            'healthStatus': 'unknown',
            'installedVersion': null,
            'runningVersion': null,
            'restartRequired': null,
          },
        });
        final second = {
          'profileId': profiles.first,
          'cardId': card,
          'checkId': h.newId(),
        };
        await invoke('updates.report', {
          ...second,
          'sequence': 1,
          'state': 'checking',
          'expectedRevision': 1,
        });
        final request = {
          ...scope,
          if (method != 'full') 'changedSince': initial,
        };
        final first = (await invoke(
          method == 'events.wait' ? method : 'fleet.snapshot',
          request,
        ))['value'];
        expect(first['nextCursor'], isNotNull);
        await invoke('updates.report', {
          'profileId': profiles.first,
          'checkId': h.newId(),
          'sequence': 1,
          'state': 'checking',
        });
        expect(
          (await snapshot({
            ...request,
            'cursor': first['nextCursor'],
          }))['error']['code'],
          'HISTORY_GAP',
        );
      },
    );
  }

  test(
    'new checks follow the current user for the same 008 endpoint',
    () async {
      final card = await seed();
      final a = {
        'profileId': profiles.first,
        'cardId': card,
        'sequence': 1,
        'state': 'checking',
        'expectedRevision': 1,
      };
      final initial = h.newId();
      await invoke('updates.report', {...a, 'checkId': initial});
      await h.repository.write((r) {
        final p = r.profile(profiles.first)!;
        p.username = 'other';
        p.connectionRevision++;
        r.putProfile(p);
      });
      expect(
        h.repository.read(
          (r) => r.updateCheck(initial)!.stages.last.blockedReason,
        ),
        'TARGET_CHANGED',
      );
      final prompt = await software.prepareUpdateCheck(
        h.actors.ui,
        profiles.first,
        kind: 'software',
        softwareId: card,
      );
      expect(prompt.error, isNull);
      final item = (await snapshot({
        'view': 'software',
      }))['value']['items'].single;
      expect(item['cardId'], card);
      expect(item['observation'], isNull);
      final id = h.newId();
      expect(
        (await invoke('updates.report', {...a, 'checkId': id}))['ok'],
        true,
      );
      final done = await invoke('updates.report', {
        'profileId': profiles.first,
        'cardId': card,
        'checkId': id,
        'sequence': 2,
        'state': 'unchanged',
        'observation': {
          'healthStatus': 'healthy',
          'restartRequired': false,
          'installedVersion': '2',
          'runningVersion': '2',
          'availableVersion': '2',
          'releaseSource': 'package',
        },
      });
      expect(done['ok'], true);
      expect(h.repository.read((r) => r.softwareCard(card)!.version), '2');
    },
  );
  for (final method in ['full', 'delta', 'events.wait']) {
    test(
      'transient protection failure invalidates $method continuation and recovery',
      () async {
        final a = {'view': 'updates'};
        final revision = (await snapshot(a))['value']['revision'];
        for (final p in profiles.take(3)) {
          await invoke('updates.report', {
            'profileId': p,
            'sequence': 1,
            'state': 'checking',
            'checkId': h.newId(),
          });
        }
        final selection = {
          ...a,
          'limit': 1,
          if (method != 'full') 'changedSince': revision,
        };
        for (final fail in [true, false]) {
          failDecrypt = fail;
          final first = (await invoke(
            method == 'events.wait' ? method : 'fleet.snapshot',
            selection,
          ))['value'];
          expect(first['nextCursor'], isNotNull);
          failDecrypt = !fail;
          final next = await snapshot({
            ...selection,
            'cursor': first['nextCursor'],
          });
          expect(next['error']['code'], 'HISTORY_GAP');
        }
      },
    );
  }
}
