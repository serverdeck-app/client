import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';

import '../fixtures/command_port.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';
import 'router_contract_test.dart' show rpc, RouterOperations;

void main() {
  late FeatureHarness h;
  late FakeCommands port;
  late OperationStore store;
  late OperationOwner owner;
  late McpSession session;
  late McpRouter router;
  late String profile, client;
  int sequence = 0;
  Future<Uint8List> mask(Uint8List data, String _) async =>
      Uint8List.fromList(data);
  Future<McpSession> open(String client) async {
    final s = router.session(h.actors.mcp(clientId: client, grantVersion: 1));
    await s.handle(
      rpc(0, 'initialize', {
        'protocolVersion': '2025-11-25',
        'capabilities': {},
        'clientInfo': {'name': 'unit', 'version': '1'},
      }),
    );
    await s.handle({'jsonrpc': '2.0', 'method': 'notifications/initialized'});
    return s;
  }

  setUp(() async {
    h = FeatureHarness(onClientInvalidated: (id) => owner.invalidateClient(id));
    profile = await h.create();
    port = FakeCommands();
    store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: mask,
      unprotect: mask,
    );
    await store.initialize();
    owner = OperationOwner(
      store: store,
      port: port,
      state: h.state,
      actors: h.actors,
      now: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    client = await issueOperationGrant(h);
    router = McpRouter(
      operations: RouterOperations(),
      grants: h.grants,
      schemas: ToolSchemas(operationRegistry()),
      release: 'unit',
      commands: owner,
    );
    session = await open(client);
  });
  tearDown(() async {
    await owner.stopAdmission();
    for (final channel in port.channels) {
      channel.abort();
    }
    await owner.cancelPending();
    await owner.drain();
    await owner.dispose();
    store.dispose();
    await h.dispose();
  });
  Future<dynamic> invoke(String name, Map<String, dynamic> args) async {
    final r = await session.handle(
      rpc(++sequence, 'tools/call', {
        'name': 'commands.$name',
        'arguments': args,
      }),
    );
    return r?['result'] is Map ? (r!['result'] as Map)['structuredContent'] : r;
  }

  Map<String, dynamic> run(String key) => {
    'command': 'status',
    'profileId': profile,
    'idempotencyKey': key,
    'taskId': 'daily',
    'waitMs': 0,
  };
  test('one call returns proven exit and both streams, reconnect finds the same operation', () async {
    final pending = invoke('execute', run('one')..remove('waitMs'));
    await featureTurns();
    final channel = port.channels.single;
    channel.sink(utf8.encode('active\n'), false);
    channel.sink(utf8.encode('note'), true);
    channel.finish(exit: 0);
    final r = await pending;
    expect(r['ok'], isTrue, reason: '$r');
    final op = r['value'];
    expect(op['state'], 'completed');
    expect(op['exitCode'], 0);
    expect(op['stdout'], 'active\n');
    expect(op['stderr'], 'note');
    session.closed = true;
    session = await open(client);
    final id = {'operationId': op['operationId']};
    expect(
      (await invoke('get', {
        'profileId': profile,
        'idempotencyKey': 'one',
      }))['value']['operationId'],
      op['operationId'],
    );
    expect((await invoke('wait', id))['value']['stdout'], 'active\n');
    expect((await invoke('output', id))['value']['stderr'], 'note');
    expect((await invoke('cancel', id))['value']['state'], 'completed');
    expect(
      (await invoke(
        'execute',
        run('one')..['command'] = 'other',
      ))['error']['code'],
      'IDEMPOTENCY_CONFLICT',
    );
    expect(port.channels, hasLength(1));
  });
  test(
    'transport loss remains visible on every page with a proven exit',
    () async {
      final pending = invoke('execute', run('loss')..remove('waitMs'));
      await featureTurns();
      final channel = port.channels.single;
      channel.sink(utf8.encode('abcdef'), false);
      channel.finish(exit: 0, truncated: true);
      final op = (await pending)['value'];
      final id = {'operationId': op['operationId']};
      for (final value in [
        op,
        (await invoke('get', id))['value'],
        (await invoke('wait', id))['value'],
      ]) {
        expect(value['state'], 'completed');
        expect(value['exitCode'], 0);
        expect(value['truncated'], isTrue);
      }
      final first = (await invoke('output', {...id, 'maxBytes': 4}))['value'];
      expect(first['stdout'], 'abcd');
      expect(first['truncated'], isTrue);
      final tail = (await invoke('output', {
        ...id,
        'cursor': first['nextCursor'],
      }))['value'];
      expect(tail['stdout'], 'ef');
      expect(tail['truncated'], isTrue);
    },
  );
  test('request cancellation and EOF only detach waiters, grant invalidation stops execution', () async {
    final pending = invoke('execute', run('keep')..remove('waitMs'));
    await featureTurns();
    await session.handle({
      'jsonrpc': '2.0',
      'method': 'notifications/cancelled',
      'params': {'requestId': sequence},
    });
    expect((await pending)['error']['code'], -32800);
    final id = (await invoke('execute', run('keep')))['value']['operationId'];
    final wait = invoke('wait', {'operationId': id});
    await featureTurns();
    session.closed = true;
    await wait;
    expect(port.channels.single.stops, 0);
    session = await open(client);
    final otherWait = invoke('wait', {'operationId': id});
    await featureTurns();
    await h.grants.setEnabled(h.actors.ui, false);
    await featureTurns();
    expect((await otherWait)['error']['code'], -32001);
    expect(port.channels.single.stops, 1);
  });
  test('list cursor excludes newer admissions, different selections and other owners', () async {
    for (final key in ['one', 'two']) {
      await invoke('execute', run(key));
    }
    final page = (await invoke('list', {'limit': 1}))['value'];
    final cursor = page['nextCursor'];
    expect(cursor, isA<String>());
    await invoke('execute', run('three'));
    expect(
      (await invoke('list', {
        'limit': 1,
        'cursor': cursor,
      }))['value']['nextCursor'],
      isNull,
    );
    expect(
      (await invoke('list', {
        'taskId': 'other',
        'cursor': cursor,
      }))['error']['code'],
      'INVALID_CURSOR',
    );
    final second = await h.grants.issue(h.actors.ui, 'Second', confirmed: true);
    session = await open(second.clientId);
    expect((await invoke('list', {}))['value']['items'], isEmpty);
    expect(
      (await invoke('get', {
        'operationId': page['items'][0]['operationId'],
      }))['error']['code'],
      'OPERATION_NOT_FOUND',
    );
  });
  test(
    'multi-byte limit and ambiguous lookup rejected before dispatch',
    () async {
      expect(
        (await invoke(
          'execute',
          run('x')..['command'] = 'я' * 16385,
        ))['error']['code'],
        -32602,
      );
      expect(
        (await invoke('get', {
          'profileId': profile,
          'operationId': profile,
          'idempotencyKey': 'one',
        }))['error']['code'],
        -32602,
      );
      expect(port.channels, isEmpty);
    },
  );
}
