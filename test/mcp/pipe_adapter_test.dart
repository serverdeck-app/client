import 'dart:async';
import 'dart:typed_data';

import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';

import '../fixtures/command_port.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/pipe_adapter.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';

import '../fixtures/feature_harness.dart';

import '../fixtures/operation_ports.dart';

void main() {
  late FeatureHarness h;
  late PipePort port;
  late OperationOwner owner;
  late FakeCommands commands;
  Future<Uint8List> mask(Uint8List data, String _) async =>
      Uint8List.fromList(data);
  late McpPipeAdapter adapter;
  late String client;
  final registry = operationRegistry();
  setUp(() async {
    h = FeatureHarness();
    port = PipePort();
    client = await issueOperationGrant(h);
    final store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: mask,
      unprotect: mask,
    );
    await store.initialize();
    commands = FakeCommands();
    owner = OperationOwner(
      store: store,
      port: commands,
      state: h.state,
      actors: h.actors,
      now: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    final router = McpRouter(
      commands: owner,
      operations: h.operations,
      grants: h.grants,
      schemas: ToolSchemas(registry),
      release: 'fixture',
    );
    adapter = McpPipeAdapter(
      port: port,
      ownerEpoch: h.actors.ownerEpoch,
      getGrants: () => h.grants,
      getRouter: () => router,
      utcNow: h.clock.now,
      schedule: h.clock.schedule,
    );
    await adapter.initialize();
    await adapter.setEnabled(true);
  });
  tearDown(() async {
    if (port.holdClose != null && !port.holdClose!.isCompleted)
      port.holdClose!.complete();
    await adapter.dispose();
    await port.controller.close();
    await owner.stopAdmission();
    await owner.cancelPending();
    await owner.drain();
    await owner.dispose();
    owner.store.dispose();
    await h.dispose();
  });
  String getEpoch() => h.actors.ownerEpoch;
  void frame(String id, Map<String, Object?> value) =>
      port.event(getEpoch(), 'mcpFrame', id, {'frame': jsonEncode(value)});
  Future<void> authenticate(String id, {String user = 'synthetic-user'}) async {
    port.event(getEpoch(), 'mcpChannelOpened', id, {
      'userSid': user,
      'logonSid': 'synthetic-logon',
    });
    frame(id, {
      'kind': 'auth',
      'version': 1,
      'clientId': client,
      'grantVersion': 1,
      'ownerEpoch': getEpoch(),
      'secret': base64Url.encode(List.filled(32, 7)).replaceAll('=', ''),
    });
    await featureTurns(30);
  }

  Future<void> initialize(String id) async {
    frame(id, {
      'kind': 'mcp',
      'payload': {
        'jsonrpc': '2.0',
        'id': 0,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-11-25',
          'capabilities': {},
          'clientInfo': {'name': 'fixture', 'version': '1'},
        },
      },
    });
    await featureTurns(30);
    frame(id, {
      'kind': 'mcp',
      'payload': {'jsonrpc': '2.0', 'method': 'notifications/initialized'},
    });
    await featureTurns();
  }

  for (final name in ['output', 'list']) {
    for (final boundary in [3, 4]) {
      test(
        'target changed during $name response guard $boundary hides prepared data',
        () async {
          final profile = await h.create();
          final actor = h.actors.mcp(clientId: client, grantVersion: 1);
          final id = await owner.execute(
            actor,
            profileId: profile,
            command: 'test',
            key: 'private-key',
          );
          await featureTurns();
          commands.channels.single.sink(utf8.encode('private-output'), false);
          commands.channels.single.finish(exit: 0);
          await featureTurns();
          final channel = featureId(700);
          await authenticate(channel);
          await initialize(channel);
          var writes = 0;
          h.repository.beforeWrite = () async {
            // Outer and inner admission, then inner and outer response.
            if (++writes == boundary)
              h.repository.state.operations[id]!.targetChanged = true;
          };
          frame(channel, {
            'kind': 'mcp',
            'payload': {
              'jsonrpc': '2.0',
              'id': 1,
              'method': 'tools/call',
              'params': {
                'name': 'commands.$name',
                'arguments': {if (name == 'output') 'operationId': id},
              },
            },
          });
          await featureTurns(50);
          h.repository.beforeWrite = null;
          final dynamic answer = port.output[channel]!.last['payload'];
          expect(writes, 4);
          expect(answer['error']['code'], -32001);
          expect(jsonEncode(answer), isNot(contains('private')));
          expect(jsonEncode(answer), isNot(contains(id)));
        },
      );
    }
  }
  test('verified peer and grant proof precede domain dispatch; response has no secret', () async {
    final id = featureId(700);
    await authenticate(id);
    expect(port.output[id]!.first['kind'], 'authorized');
    await initialize(id);
    frame(id, {
      'kind': 'mcp',
      'payload': {
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'tools/call',
        'params': {
          'name': 'profiles.create',
          'arguments': {
            'mutationId': featureId(720),
            'profile': {
              'displayName': 'Via MCP',
              'host': 'host.invalid',
              'username': 'root',
              'authentication': {
                'kind': 'password',
                'password': 'never-echo-this-fixture',
              },
            },
          },
        },
      },
    });
    await featureTurns(70);
    expect(h.repository.state.profiles.values.single.displayName, 'Via MCP');
    expect(
      port.output[id].toString(),
      isNot(contains('never-echo-this-fixture')),
    );
    final last = port.output[id]!.last;
    expect(last['kind'], 'mcp');
    expect(((last['payload'] as Map)['result'] as Map)['isError'], isFalse);
  });
  test(
    'foreign actual token is denied generically even with a correct proof',
    () async {
      final id = featureId(701);
      await authenticate(id, user: 'foreign-user');
      expect(port.output[id]!.last, {'kind': 'error', 'code': 'AUTH_REQUIRED'});
      expect(port.closed, contains(id));
      expect(h.repository.state.profiles, isEmpty);
    },
  );
  test('one stalled response cannot block nine sibling reads', () async {
    final ids = List.generate(10, (index) => featureId(701 + index));
    for (final id in ids) {
      await authenticate(id);
      await initialize(id);
      final init = (port.output[id]!.last['payload'] as Map)['result'] as Map;
      expect(
        (init['_meta'] as Map)['serverdeck/contractVersion'],
        registry['contractVersion'],
      );
    }
    final hold = port.heldWrites[ids.first] = Completer<void>();
    try {
      for (final id in ids) {
        frame(id, {
          'kind': 'mcp',
          'payload': {
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'tools/call',
            'params': {
              'name': 'profiles.list',
              'arguments': <String, Object?>{},
            },
          },
        });
      }
      await featureTurns(120);
      expect((port.output[ids.first]!.last['payload'] as Map)['id'], 0);
      for (final id in ids.skip(1)) {
        final response = port.output[id]!.last['payload'] as Map;
        expect(response['id'], 1);
        expect((response['result'] as Map)['isError'], false);
      }
    } finally {
      hold.complete();
    }
    await featureTurns();
    expect((port.output[ids.first]!.last['payload'] as Map)['id'], 1);
  });

  test('one grant supports sixteen independent MCP sessions', () async {
    for (var i = 701; i <= 716; i++) {
      final id = featureId(i);
      await authenticate(id);
      expect(port.output[id]!.first['kind'], 'authorized');
      await initialize(id);
      frame(id, {
        'kind': 'mcp',
        'payload': {
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'tools/list',
          'params': {},
        },
      });
    }
    await featureTurns(70);
    expect(port.closed, isEmpty);
    for (var i = 701; i <= 716; i++) {
      final response = port.output[featureId(i)]!.last['payload'] as Map;
      expect(response['id'], 1);
      expect((response['result'] as Map)['tools'], isNotEmpty);
      expect(response.containsKey('error'), isFalse);
    }
    await adapter.closeClient(client);
    expect(port.closed.toSet(), {
      for (var i = 701; i <= 716; i++) featureId(i),
    });
  });
  test(
    'native capacity denials are counted once without a channel or identity',
    () async {
      port.event(getEpoch(), 'mcpCapacityDenied', '', {'frame': '1'});
      await featureTurns();
      expect(h.grants.diagnostics.rejections, {'MCP_SESSION_LIMIT': 1});
      port.event(getEpoch(), 'mcpCapacityDenied', '', {'frame': '3'});
      port.event(getEpoch(), 'mcpCapacityDenied', '', {'frame': 'private'});
      await featureTurns();
      expect(h.grants.diagnostics.rejections, {'MCP_SESSION_LIMIT': 4});
      expect(port.output, isEmpty);
      expect(port.closed, isEmpty);
      expect(adapter.countSessions(null).active, 0);
    },
  );

  test(
    'global channel limit preserves sessions and a released slot is reusable',
    () async {
      for (var i = 701; i <= 716; i++) {
        await authenticate(featureId(i));
      }
      expect(adapter.countSessions((client, 1)), (active: 16, own: 16));
      expect(adapter.countSessions((client, 2)), (active: 16, own: 0));
      final rejected = featureId(717);
      await authenticate(rejected);
      expect(port.closed, [rejected]);
      expect(port.output[rejected]!.single, {
        'kind': 'error',
        'code': 'MCP_SESSION_LIMIT',
      });
      expect(h.grants.diagnostics.rejections, {'MCP_SESSION_LIMIT': 1});

      port.event(getEpoch(), 'mcpChannelClosed', featureId(701));
      await featureTurns();
      final replacement = featureId(718);
      await authenticate(replacement);
      expect(port.output[replacement]!.first['kind'], 'authorized');
      await initialize(featureId(702));
      expect(port.closed, [rejected]);
      expect(
        (port.output[featureId(702)]!.last['payload'] as Map)['result'],
        contains('serverInfo'),
      );
    },
  );
  test('first-frame deadline and grant expiry close idle channels', () async {
    final pending = featureId(701);
    port.event(getEpoch(), 'mcpChannelOpened', pending, {
      'userSid': 'synthetic-user',
      'logonSid': 'synthetic-logon',
    });
    await featureTurns();
    h.clock.advance(const Duration(seconds: 5));
    await featureTurns();
    expect(port.closed, contains(pending));
    final active = featureId(702);
    await authenticate(active);
    h.clock.advance(const Duration(days: 90));
    await featureTurns();
    expect(port.closed, contains(active));
  });
  test('closing a client retains and reuses the exact physical close until acknowledgment', () async {
    final id = featureId(701);
    await authenticate(id);
    port.holdClose = Completer<void>();
    var done = false;
    final close = adapter.closeClient(client).then((_) => done = true);
    await featureTurns();
    expect(done, isFalse);
    expect(port.closed.where((v) => v == id).length, 1);
    final retry = adapter.closeClient(client);
    await featureTurns();
    expect(port.closed.where((v) => v == id).length, 1);
    port.holdClose!.complete();
    await close;
    await retry;
    expect(done, isTrue);
  });
  test('raw MCP before auth and stale epoch metadata never dispatch', () async {
    final id = featureId(701);
    port.event(getEpoch(), 'mcpChannelOpened', id, {
      'userSid': 'synthetic-user',
      'logonSid': 'synthetic-logon',
    });
    frame(id, {
      'kind': 'mcp',
      'payload': {'jsonrpc': '2.0', 'id': 1, 'method': 'tools/list'},
    });
    await featureTurns();
    expect(port.closed, contains(id));
    port.event(featureId(999), 'mcpChannelOpened', featureId(702), {
      'userSid': 'synthetic-user',
      'logonSid': 'synthetic-logon',
    });
    await featureTurns();
    expect(port.output.containsKey(featureId(702)), isFalse);
    expect(h.repository.state.profiles, isEmpty);
  });
}
