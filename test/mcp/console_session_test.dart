import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/console/console_models.dart';
import 'package:serverdeck/console/console_owner.dart';
import 'package:serverdeck/console/console_port.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/operations/models.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';

import '../console/fakes.dart';
import '../fixtures/feature_harness.dart';
import 'router_contract_test.dart' show rpc;

void main() {
  late FeatureHarness h;
  late FakeConsolePort port;
  late ConsoleOwner owner;
  late McpRouter router;
  late McpSession session;
  late String profile, client;
  var request = 0, sequence = 0;
  Future<void> initialize(McpSession target) async {
    await target.handle(
      rpc(0, 'initialize', {
        'protocolVersion': '2025-11-25',
        'capabilities': {},
        'clientInfo': {},
      }),
    );
    await target.handle({
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    });
  }

  setUp(() async {
    h = FeatureHarness(onClientInvalidated: (id) => owner.invalidateClient(id));
    profile = await h.create();
    port = FakeConsolePort(h.state.versions);
    owner = ConsoleOwner(
      onFault: (actor, code) =>
          h.grants.recordFault(actor, McpFault.classify('console.open', code)),
      actors: h.actors,
      gate: h.gate,
      state: h.state,
      repository: h.repository,
      connections: port,
      configuration: () => const ConsoleConfiguration(),
      newId: h.newId,
      utcNow: h.clock.now,
      monotonicNow: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    final grant = await h.grants.issue(h.actors.ui, 'Agent', confirmed: true);
    client = grant.clientId;
    await h.grants.setEnabled(h.actors.ui, true);
    router = McpRouter(
      operations: h.operations,
      consoles: owner,
      grants: h.grants,
      schemas: ToolSchemas(
        jsonDecode(File('assets/mcp/tools.json').readAsStringSync())
            as Map<String, dynamic>,
      ),
      release: 'unit',
    );
    session = router.session(h.actors.mcp(clientId: client, grantVersion: 1));
    await initialize(session);
    request = 0;
    sequence = 0;
  });
  tearDown(() async {
    session.closed = true;
    await owner.dispose();
    await port.events.close();
    await h.dispose();
  });
  Future<Map> call(
    String name,
    Map<String, dynamic> input, {
    bool mutate = false,
  }) async {
    final reply = await session.handle(
      rpc(++request, 'tools/call', {
        'name': 'console.$name',
        'arguments': {
          ...input,
          if (mutate) ...{
            'ownerEpoch': h.actors.ownerEpoch,
            'operationSequence': ++sequence,
          },
        },
      }),
    );
    expect(reply!['error'], isNull, reason: jsonEncode(reply));
    final result = reply['result'] as Map;
    expect(
      jsonDecode((result['content'] as List).single['text'] as String),
      result['structuredContent'],
    );
    return result['structuredContent'] as Map;
  }

  Future<Map<String, dynamic>> open() async {
    final response = await call('open', {'profileId': profile}, mutate: true);
    expect(response['ok'], true, reason: jsonEncode(response));
    final value = response['value'] as Map;
    final count = owner.liveSessionsFor(profile).length;
    expect(
      value['capacityWarning'],
      count >= 8 ? contains('$count (порог 8)') : isNull,
    );
    await featureTurns();
    return {
      'profileId': profile,
      'sessionId': value['sessionId'],
      'generation': value['generation'],
      'leaseToken': value['leaseToken'],
    };
  }

  Future<Map> managed({
    String task = 'checks',
    bool autoClose = false,
    int idle = 90000,
    bool reuse = true,
  }) async {
    final result = await call('open', {
      'profileId': profile,
      'taskId': task,
      'autoClose': autoClose,
      'reuse': reuse,
      'idleTimeoutMs': idle,
    }, mutate: true);
    await featureTurns();
    return result;
  }

  Map<String, dynamic> targetOf(Map result) => {
    'profileId': profile,
    for (final field in ['sessionId', 'generation', 'leaseToken'])
      field: result['value'][field],
  };
  Future<Map> cleanup([String task = 'checks']) =>
      call('cleanup', {'profileId': profile, 'taskId': task}, mutate: true);

  test('managed reuse returns current lease, rejects drift and refreshes after EOF', () async {
    final first = targetOf(await managed());
    expect(targetOf(await managed()), first);
    expect((await managed(reuse: false))['error']['code'], 'CONFLICT');
    expect((await managed(idle: 30000))['error']['code'], 'CONFLICT');
    expect(port.openings, hasLength(1));
    final other = router.session(
      h.actors.mcp(clientId: client, grantVersion: 1),
    );
    await initialize(other);
    final conflict = await other.handle(
      rpc(1, 'tools/call', {
        'name': 'console.open',
        'arguments': {
          'profileId': profile,
          'taskId': 'checks',
          'autoClose': false,
          'idleTimeoutMs': 90000,
          'ownerEpoch': h.actors.ownerEpoch,
          'operationSequence': ++sequence,
        },
      }),
    );
    final content = (conflict!['result'] as Map)['structuredContent'];
    expect(content['error']['code'], 'CONSOLE_OWNED_BY_OTHER_CLIENT');
    session.closed = true;
    session = other;
    request = 1;
    final next = targetOf(await managed());
    expect(next['sessionId'], first['sessionId']);
    expect(next['leaseToken'], isNot(first['leaseToken']));
    expect(port.openings, hasLength(1));
    expect((await call('heartbeat', first, mutate: true))['ok'], false);
    expect((await call('release', next, mutate: true))['ok'], true);
    expect(owner.liveSessionsFor(profile), hasLength(1));
    expect((await cleanup())['value']['closedIds'], [first['sessionId']]);
    expect(owner.liveSessionsFor(profile), isEmpty);
  });

  test(
    'heartbeat, accepted input and idle deadline do not depend on output',
    () async {
      final target = targetOf(await managed(idle: 30000));
      h.clock.advance(const Duration(seconds: 25));
      final pulse = await call('heartbeat', target, mutate: true);
      expect(
        DateTime.parse(pulse['value']['expiresAt'] as String)
            .millisecondsSinceEpoch,
        h.clock.now() + 30000,
      );
      h.clock.advance(const Duration(seconds: 25));
      expect(
        (await call('write', {...target, 'text': 'test'}, mutate: true))['ok'],
        true,
      );
      h.clock.advance(const Duration(seconds: 29));
      expect(owner.liveSessionsFor(profile), hasLength(1));
      port.openings.single.channel.emit(utf8.encode('active'));
      h.clock.advance(const Duration(seconds: 1));
      expect(owner.liveSessionsFor(profile), isEmpty);
      expect(port.openings.single.channel.closed, true);
      expect(owner.historyFor(profile).single.reason, 'idleTimeout');
    },
  );

  test('cleanup skips active, ignores other tasks, releases only own expired lease', () async {
    final first = targetOf(await managed());
    final other = targetOf(await managed(task: 'other'));
    final manual = await open();
    expect((await cleanup())['value']['skippedIds'], [first['sessionId']]);
    h.clock.advance(const Duration(seconds: 61));
    final result = await cleanup();
    expect(result['value']['closedIds'], [first['sessionId']]);
    expect(
      owner.liveSessionsFor(profile).map((s) => s.sessionId),
      unorderedEquals([other['sessionId'], manual['sessionId']]),
    );
    final capacity = await call('capacity', {'profileId': profile});
    expect(capacity['value']['profileUsed'], 2);
    expect(capacity['value']['sshRemoteLimit'], isNull);
    expect(capacity['value']['appLimit'], 32);
  });

  test(
    'UI owns an opening PTY through EOF, grant revoke and late SSH ACK',
    () async {
      port.autoOpen = false;
      final id = targetOf(await managed())['sessionId'] as String;
      final pending = port.openings.single;
      final result = await owner.acquireConsole(
        ConsoleCaller.ui(h.actors.ui),
        profile,
        id,
        generation: 1,
      );
      expect(result.ok, isTrue);
      session.closed = true;
      await h.grants.revoke(h.actors.ui, client, confirmed: true);
      pending.channel.bindingGuard();
      pending.complete();
      await featureTurns();
      expect(pending.cancelled, isFalse);
      final current = owner.liveSessionsFor(profile).single;
      expect(current.state, 'active');
      expect(current.generation, 2);
      expect(current.inputOwner.kind, 'ui');
    },
  );

  for (final idle in [false, true]) {
    test(
      'normal EOF drains UTF-8 before ${idle ? "idle expiry" : "task cleanup"}',
      () async {
        final id = targetOf(await managed())['sessionId'] as String;
        final channel = port.openings.single.channel;
        channel.emit([...List.filled(16384 * 12 - 1, 13), ...utf8.encode('Я')]);
        channel.end(17);
        await Future<void>.value();
        if (idle) {
          h.clock.advance(const Duration(seconds: 90));
        } else {
          expect((await cleanup())['value']['skippedIds'], [id]);
        }
        await featureTurns(25);
        final history = owner.sessionsFor(profile).single;
        expect(history.exitCode, 17);
        expect(history.partial, isFalse);
        expect(owner.engine(id)!.screen.first.text, startsWith('Я'));
      },
    );
  }

  test('UI takeover fences managed input, timeout, reuse and revoke', () async {
    final first = targetOf(await managed());
    final id = first['sessionId'] as String;
    final acquired = await owner.acquireConsole(
      ConsoleCaller.ui(h.actors.ui),
      profile,
      id,
      generation: 1,
    );
    expect(acquired.ok, true);
    expect(owner.sessionsFor(profile).single.generation, 2);
    expect((await managed())['error']['code'], 'CONSOLE_OWNED_BY_USER');
    expect(
      (await call('write', {...first, 'text': 'test'}, mutate: true))['ok'],
      false,
    );
    expect((await cleanup())['value']['closedIds'], isEmpty);
    final second = targetOf(await managed(task: 'other'));
    expect(second['sessionId'], isNot(id));
    owner.invalidateClient(client);
    h.clock.advance(const Duration(hours: 1));
    expect(owner.liveSessionsFor(profile).single.sessionId, id);
    expect(port.openings.first.channel.closed, false);
    expect(port.openings.last.channel.closed, true);
  });

  test(
    'pending physical close fences reuse and cleanup replay stays immutable',
    () async {
      final first = targetOf(await managed());
      final receipt = port.openings.single.closeReceipt = Completer<void>();
      await call('release', first, mutate: true);
      final result = await cleanup();
      expect(result['value']['pendingIds'], [first['sessionId']]);
      final seq = sequence;
      h.clock.advance(const Duration(seconds: 5));
      expect((await managed())['error']['code'], 'CONSOLE_CLEANUP_PENDING');
      receipt.complete();
      await featureTurns();
      expect(
        (await call('cleanup', {
          'profileId': profile,
          'taskId': 'checks',
          'ownerEpoch': h.actors.ownerEpoch,
          'operationSequence': seq,
        }))['value'],
        result['value'],
      );
      expect((await cleanup())['value']['pendingIds'], isEmpty);
      expect(targetOf(await managed())['sessionId'], isNot(first['sessionId']));
    },
  );

  test(
    'terminal fault is attributed to the grant without recording the output',
    () async {
      await managed();
      port.openings.single.channel.emit(
        utf8.encode('private-output\x1b[9999999C'),
      );
      await featureTurns();
      final entries = h.grants.diagnostics.recent((client, 1), 10);
      expect(entries.single['code'], 'TERMINAL_PARSE_ERROR');
      expect(entries.single['stage'], 'parse');
      expect(jsonEncode(entries), isNot(contains('private-output')));
    },
  );

  for (final ackFirst in [false, true]) {
    test(
      'reuse transfers pending opening before former binding EOF, ackFirst=$ackFirst',
      () async {
        port.autoOpen = false;
        final target = targetOf(await managed());
        final first = session;
        expect((await call('release', target, mutate: true))['ok'], isTrue);
        session = router.session(
          h.actors.mcp(clientId: client, grantVersion: 1),
        );
        await initialize(session);
        final current = targetOf(await managed());
        expect(current['sessionId'], target['sessionId']);
        final pending = port.openings.single;
        if (ackFirst) {
          pending.complete();
          await featureTurns();
        }
        first.closed = true;
        if (!ackFirst) {
          pending.channel.bindingGuard();
          pending.complete();
        }
        await featureTurns();
        expect(pending.cancelled, isFalse);
        expect(owner.liveSessionsFor(profile).single.state, 'active');
        expect((await call('heartbeat', current, mutate: true))['ok'], isTrue);
      },
    );
  }

  for (final invalid in ['private\u0000payload', '\ud800'].indexed) {
    test(
      'invalid text ${invalid.$1} is rejected before ledger or SSH write',
      () async {
        final target = targetOf(await managed());
        final reply = await session.handle(
          rpc(++request, 'tools/call', {
            'name': 'console.write',
            'arguments': {
              ...target,
              'ownerEpoch': h.actors.ownerEpoch,
              'operationSequence': sequence + 1,
              'text': invalid.$2,
            },
          }),
        );
        final error = reply!['error'] as Map;
        expect(error['code'], -32602);
        expect(error['message'], r'INVALID_PARAMS $.text');
        expect(port.openings.single.channel.writes, isEmpty);
        expect(
          (await call('write', {...target, 'text': 'ok'}, mutate: true))['ok'],
          isTrue,
        );
        expect(port.openings.single.channel.writes.single, utf8.encode('ok'));
      },
    );
  }
  for (final invalidationFirst in [false, true]) {
    test(
      'lost unconfirmed SSH open records one fault, invalidationFirst=$invalidationFirst',
      () async {
        port.autoOpen = false;
        await managed();
        final pending = port.openings.single;
        port.connected = false;
        if (invalidationFirst)
          port.events.add(ConsoleInvalidation(profile, clear: false));
        if (!pending.ready.isCompleted)
          pending.ready.completeError(
            const ConsoleOpenFailure(ConsoleOpenFailureCode.networkError),
          );
        await featureTurns();
        if (!invalidationFirst)
          port.events.add(ConsoleInvalidation(profile, clear: false));
        expect(owner.historyFor(profile).single.reason, 'connectionLost');
        final fault = h.grants.diagnostics.recent((client, 1), 10).single;
        expect(fault['code'], 'SSH_CHANNEL_OPEN_FAILED');
        expect(fault['stage'], 'open_channel');
        expect(fault['reason'], 'UNKNOWN');
      },
    );
  }
  for (final active in [false, true]) {
    test(
      'loss after SSH confirmation is not open rejection, active=$active',
      () async {
        port.autoOpen = active;
        await managed();
        port.openings.single.channelConfirmed = true;
        port.connected = false;
        port.events.add(ConsoleInvalidation(profile, clear: false));
        await featureTurns();
        expect(h.grants.diagnostics.recent((client, 1), 10), isEmpty);
      },
    );
  }
  test(
    'context loss before queued parse cancels without parser fault',
    () async {
      await managed();
      final channel = port.openings.single.channel;
      channel.emit(utf8.encode('private'));
      port.trusted = false;
      await featureTurns();
      expect(channel.closed, isTrue);
      expect(owner.sessionsFor(profile), isEmpty);
      expect(h.grants.diagnostics.recent((client, 1), 10), isEmpty);
    },
  );

  test('invalid managed options fail before opening a channel', () async {
    for (final options in [
      {'reuse': true},
      {'autoClose': false},
      {'idleTimeoutMs': 30000},
      {'taskId': 'bad id'},
      {'taskId': 'a', 'idleTimeoutMs': 29999},
      {'taskId': 'a', 'idleTimeoutMs': 1800001},
    ]) {
      final reply = await session.handle(
        rpc(++request, 'tools/call', {
          'name': 'console.open',
          'arguments': {
            'profileId': profile,
            'ownerEpoch': h.actors.ownerEpoch,
            'operationSequence': ++sequence,
            ...options,
          },
        }),
      );
      expect((reply!['error'] as Map)['code'], -32602);
    }
    expect(port.openings, isEmpty);
  });

  test('disabling MCP retires tasks after binding loss', () async {
    await managed();
    session.closed = true;
    await h.grants.setEnabled(h.actors.ui, false);
    expect(port.openings.single.channel.closed, isTrue);
  });

  test('autoClose release aborts only the task and retains history', () async {
    final first = targetOf(await managed(autoClose: true));
    final result = await call('release', first, mutate: true);
    expect(result['value']['state'], 'closed');
    expect(owner.liveSessionsFor(profile), isEmpty);
    expect(port.openings.single.channel.closed, true);
    expect(owner.historyFor(profile).single.sessionId, first['sessionId']);
  });

  test('router lists nine live and eight archived consoles and authorizes archived reads', () async {
    final previous = [for (var i = 0; i < 8; i++) await open()];
    final target = previous.first;
    final readTarget = {...target}..remove('leaseToken');
    port.openings.first.channel.emit(utf8.encode('first row\r\nsaved output'));
    await featureTurns();
    final before = (await call('read', {...readTarget, 'limit': 1}))['value'];
    final cursor = before['nextCursor'] as String;

    port.connected = false;
    port.events.add(ConsoleInvalidation(profile, clear: false));
    port.connected = true;
    final live = [for (var i = 0; i < 9; i++) await open()];
    final listed =
        (await call('list', {'profileId': profile}))['value']['sessions']
            as List;
    expect(listed.map((entry) => entry['sessionId']), [
      ...live.map((entry) => entry['sessionId']),
      ...previous.reversed.map((entry) => entry['sessionId']),
    ]);
    expect(
      listed.take(live.length).map((entry) => entry['state']),
      everyElement('active'),
    );
    expect(
      listed.skip(live.length).map((entry) => entry['state']),
      everyElement('disconnected'),
    );
    expect(
      listed.skip(live.length).map((entry) => entry['inputOwner']['kind']),
      everyElement('free'),
    );
    final page = (await call('read', {
      ...readTarget,
      'cursor': cursor,
    }))['value'];
    expect(page['historyGap'], false);
    expect(page['historyVersion'], before['historyVersion']);
    expect(jsonEncode(page['rows']), contains('saved output'));

    for (final (action, payload) in [
      ('acquire', readTarget),
      ('release', target),
      ('write', {...target, 'text': 'no input'}),
    ]) {
      final rejected = await call(action, payload, mutate: true);
      expect(rejected['error']['code'], 'CONSOLE_INACTIVE');
    }
    expect(port.openings.first.channel.writes, isEmpty);

    final closed = await call('close', readTarget, mutate: true);
    expect(closed['value']['state'], 'closed');
    final replay = await call('close', {
      ...readTarget,
      'ownerEpoch': h.actors.ownerEpoch,
      'operationSequence': sequence,
    });
    expect(replay['value']['replayed'], true);
    expect(
      (await call('read', readTarget))['error']['code'],
      'CONSOLE_NOT_FOUND',
    );
    expect(
      port.openings.skip(previous.length).every((o) => !o.channel.closed),
      true,
    );

    await h.grants.revoke(h.actors.ui, client, confirmed: true);
    final denied = await session.handle(
      rpc(++request, 'tools/call', {
        'name': 'console.read',
        'arguments': {...previous.last}..remove('leaseToken'),
      }),
    );
    expect(denied!['error'], isNotNull);
  });

  test('router reads the same visible engine and writes corrections on one channel', () async {
    expect((await call('profiles', {}))['ok'], true);
    expect(
      (await call('list', {'profileId': profile}))['value']['sessions'],
      isEmpty,
    );
    expect(port.openings, isEmpty);
    final target = await open();
    final readTarget = {...target}..remove('leaseToken');
    port.openings.single.channel.emit(utf8.encode('shared-output\r\n'));
    await featureTurns();
    final page =
        (await call('read', {...readTarget, 'limit': 1}))['value'] as Map;
    expect(jsonEncode(page), contains('shared-output'));
    expect(
      owner.engine(target['sessionId'] as String)!.screen.first.text,
      contains('shared-output'),
    );
    for (final key in ['Ctrl+U', 'Backspace', 'Ctrl+C', 'Enter']) {
      expect(
        (await call('write', {...target, 'key': key}, mutate: true))['ok'],
        true,
      );
    }
    expect(port.openings.length, 1);
    expect(
      port.openings.single.channel.writes.map(utf8.decode).join(),
      '\x15\x7f\x03\r',
    );
    expect((await call('release', target, mutate: true))['ok'], true);
    final acquired = await call('acquire', readTarget, mutate: true);
    target['leaseToken'] = acquired['value']['leaseToken'];
    port.openings.single.channel.emit(utf8.encode('new-output'));
    await featureTurns();
    final gap =
        (await call('read', {
              ...readTarget,
              'cursor': page['nextCursor'],
            }))['value']
            as Map;
    expect(gap['historyGap'], true);
    expect(gap['rows'], isEmpty);
    expect(gap['nextCursor'], isNull);
    expect(
      (await call('close', {...target, 'confirmed': true}, mutate: true))['ok'],
      true,
    );
    expect(owner.sessionsFor(profile), isEmpty);
    expect(port.connected, true);
  });
  test('unknown outcome cached across reconnect never writes twice; old lease not restored', () async {
    final target = await open();
    port.openings.single.channel.outcome = const ConsoleWriteOutcome(
      2,
      'outcomeUnknown',
    );
    final input = {
      ...target,
      'text': 'abc',
      'ownerEpoch': h.actors.ownerEpoch,
      'operationSequence': ++sequence,
    };
    final first = await call('write', input);
    expect((first['value'] as Map)['status'], 'outcomeUnknown');
    session.closed = true;
    session = router.session(h.actors.mcp(clientId: client, grantVersion: 1));
    await initialize(session);
    request = 0;
    final replay = await call('write', input);
    expect((replay['value'] as Map)['replayed'], true);
    expect(port.openings.single.channel.writes.length, 1);
    expect(owner.sessionsFor(profile).single.inputOwner.kind, 'free');
    expect(
      (await call('write', {
        ...target,
        'key': 'Enter',
      }, mutate: true))['error']['code'],
      'CONSOLE_INPUT_BUSY',
    );
  });
  test(
    'target, Unicode, byte and multiline validation have no input effects',
    () async {
      final target = await open();
      final other = await h.create(host: 'other.invalid');
      final wrong = {...target, 'profileId': other}..remove('leaseToken');
      expect((await call('read', wrong))['error']['code'], 'CONSOLE_NOT_FOUND');
      expect(
        (await call('read', {
          ...wrong,
          'profileId': profile,
          'generation': 2,
        }))['error']['code'],
        'CONFLICT',
      );
      for (final text in ['echo one\necho two', '😀' * 20000]) {
        expect(
          (await call('write', {
            ...target,
            'text': text,
          }, mutate: true))['error']['code'],
          'INVALID_ARGUMENT',
        );
      }
      expect(port.openings.single.channel.writes, isEmpty);
    },
  );
  test(
    'evicted operation returns exact replay error and never reopens',
    () async {
      final target = await open();
      final acquire = {...target}..remove('leaseToken');
      for (var i = 0; i < 64; i++) {
        expect((await call('acquire', acquire, mutate: true))['ok'], true);
      }
      final old = await call('open', {
        'profileId': profile,
        'ownerEpoch': h.actors.ownerEpoch,
        'operationSequence': 1,
      });
      expect(old['error']['code'], 'CONSOLE_REPLAY_EXPIRED');
      expect(port.openings.length, 1);
    },
  );
  test('revoke cancels queued input and denies cached results without closing terminal', () async {
    final target = await open();
    final channel = port.openings.single.channel;
    channel.hold = Completer<void>();
    final pending = session.handle(
      rpc(++request, 'tools/call', {
        'name': 'console.write',
        'arguments': {
          ...target,
          'text': 'private',
          'ownerEpoch': h.actors.ownerEpoch,
          'operationSequence': ++sequence,
        },
      }),
    );
    await featureTurns();
    await h.grants.revoke(h.actors.ui, client, confirmed: true);
    expect(owner.sessionsFor(profile).single.inputOwner.kind, 'free');
    channel.hold!.complete();
    expect((await pending)!['error'], isNotNull);
    expect(channel.writes, isEmpty);
    expect(channel.closed, false);
    final denied = await session.handle(
      rpc(++request, 'tools/call', {
        'name': 'console.open',
        'arguments': {
          'profileId': profile,
          'ownerEpoch': h.actors.ownerEpoch,
          'operationSequence': 1,
        },
      }),
    );
    expect(denied!['error'], isNotNull);
  });
  test(
    'EOF cancels pending opening before late channel can become active',
    () async {
      port.autoOpen = false;
      await open();
      session.closed = true;
      port.openings.single.complete();
      await featureTurns();
      expect(owner.sessionsFor(profile).single.state, 'error');
      expect(port.openings.single.cancelled, true);
    },
  );
  for (final change in ['rotate', 'disable', 'expiry']) {
    test(
      '$change denies history and cached mutations and releases lease',
      () async {
        final target = await open();
        switch (change) {
          case 'rotate':
            await h.grants.rotate(h.actors.ui, client, confirmed: true);
          case 'disable':
            await h.grants.setEnabled(h.actors.ui, false);
          case 'expiry':
            h.clock.advance(const Duration(days: 90));
            await featureTurns();
        }
        expect(owner.sessionsFor(profile).single.inputOwner.kind, 'free');
        expect(port.openings.single.channel.closed, false);
        final read = {...target}..remove('leaseToken');
        final denied = await session.handle(
          rpc(++request, 'tools/call', {
            'name': 'console.read',
            'arguments': read,
          }),
        );
        expect(denied!['error'], isNotNull);
        final cached = await session.handle(
          rpc(++request, 'tools/call', {
            'name': 'console.open',
            'arguments': {
              'profileId': profile,
              'ownerEpoch': h.actors.ownerEpoch,
              'operationSequence': 1,
            },
          }),
        );
        expect(cached!['error'], isNotNull);
        expect(port.openings.length, 1);
      },
    );
  }
}
