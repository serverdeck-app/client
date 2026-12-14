import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';

import '../fixtures/command_port.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';
import '../mcp/router_contract_test.dart' show rpc, RouterOperations;

import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/storage/records.dart';

void main() {
  late FeatureHarness h;
  late FakeCommands port;
  late OperationStore store;
  late OperationOwner owner;
  late McpSession session;
  late McpRouter router;
  late String profile, client, card, check;
  late SoftwareOwner software;
  int sequence = 0;
  Completer<void>? protecting, resume, reading;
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
    protecting = resume = reading = null;
    port = FakeCommands();
    store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: (data, purpose) async {
        if (protecting != null && purpose.contains('/check/')) {
          protecting!.complete();
          await resume!.future;
        }
        return mask(data, purpose);
      },
      unprotect: (data, purpose) async {
        if (reading != null &&
            !reading!.isCompleted &&
            purpose.contains('/check/')) {
          reading!.complete();
          await resume!.future;
        }
        return mask(data, purpose);
      },
    );
    await store.initialize();
    h.repository.now = h.clock.now;
    card = h.newId();
    check = h.newId();
    await h.repository.write((r) {
      final p = r.profile(profile)!;
      r.putSoftwareCard(
        SoftwareCardRecord()
          ..profileId = profile
          ..endpointId = p.endpointId
          ..username = p.username
          ..host = p.normalizedHost
          ..port = p.port
          ..softwareId = card
          ..name = 'Fixture'
          ..version = '1'
          ..service = 'unit',
      );
    });
    software = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    owner = OperationOwner(
      software: software,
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
    await software.dispose();
    store.dispose();
    await h.dispose();
  });
  Future<dynamic> invoke(String name, Map<String, dynamic> args) async {
    final r = await session.handle(
      rpc(++sequence, 'tools/call', {'name': name, 'arguments': args}),
    );
    return r?['result'] is Map ? (r!['result'] as Map)['structuredContent'] : r;
  }

  Future<dynamic> report(
    int n,
    String state, {
    Map<String, Object?>? facts,
    String? op,
    String? reason,
    bool os = false,
  }) => invoke('updates.report', {
    'profileId': profile,
    if (!os) 'cardId': card,
    'checkId': check,
    'sequence': n,
    'state': state,
    if (n == 1 && !os) 'expectedRevision': 1,
    if (facts != null) 'observation': facts,
    if (op != null) 'operationId': op,
    if (reason != null) 'blockedReason': reason,
  });
  const release = {
    'availableVersion': '2',
    'releaseSource': 'https://example.org/releases',
  };
  const healthy = {
    'healthStatus': 'healthy',
    'runningVersion': '2',
    'restartRequired': false,
  };
  Future<void> plan() async {
    expect((await report(1, 'checking'))['ok'], true);
    expect((await report(2, 'detected', facts: release))['ok'], true);
    expect((await report(3, 'verified'))['ok'], true);
    expect(
      (await report(
        4,
        'planned',
        facts: {'installationMethod': 'package'},
      ))['ok'],
      true,
    );
  }

  Future<dynamic> install([String key = 'install']) =>
      invoke('commands.execute', {
        'command': 'update',
        'profileId': profile,
        'idempotencyKey': key,
        'checkId': check,
        'waitMs': 0,
      });
  Future<String> dispatch({int? exit = 0}) async {
    final r = await install();
    expect(r['ok'], true, reason: '$r');
    await featureTurns();
    port.channels.single.finish(exit: exit);
    await featureTurns();
    return r['value']['operationId'] as String;
  }

  SoftwareCardRecord current() =>
      h.repository.read((r) => r.softwareCard(card)!);
  Future<dynamic> history({String? cursor, int limit = 20}) =>
      invoke('updates.history', {
        'profileId': profile,
        'limit': limit,
        if (cursor != null) 'cursor': cursor,
      });
  test(
    'SC08 one exec, fresh process and atomic version commit, exact replay',
    () async {
      await plan();
      final op = await dispatch();
      expect((await install())['value']['operationId'], op);
      expect((await install('second'))['ok'], false);
      expect(port.channels, hasLength(1));
      expect(
        (await report(
          6,
          'installed',
          op: h.newId(),
          facts: {'installedVersion': '2'},
        ))['ok'],
        false,
      );
      expect(
        (await report(
          6,
          'installed',
          op: op,
          facts: {'installedVersion': '1'},
        ))['ok'],
        false,
      );
      expect(
        (await report(
          6,
          'installed',
          op: op,
          facts: {'installedVersion': '2'},
        ))['ok'],
        true,
      );
      expect(
        (await report(
          7,
          'healthy',
          facts: {...healthy, 'runningVersion': '1'},
        ))['ok'],
        false,
      );
      expect((await report(7, 'healthy', facts: healthy))['ok'], true);
      expect(current().version, '1');
      final first = (await history(limit: 1))['value'];
      h.repository.failAfterWrite = 6;
      expect((await report(8, 'recorded'))['ok'], false);
      h.repository.failAfterWrite = null;
      expect(current().version, '1');
      final result = await report(8, 'recorded');
      expect(result['ok'], true, reason: '$result');
      expect((await report(8, 'recorded'))['value'], result['value']);
      expect(current().version, '2');
      expect(current().revision, 2);
      expect(current().service, 'unit');
      final page = (await history(
        cursor: first['nextCursor'] as String,
        limit: 1,
      ))['value'];
      expect(page['items'].single['sequence'], 6);
      expect((await history())['value']['items'], hasLength(8));
    },
  );
  test('unknown outcome cannot prove installed, no implicit repeat', () async {
    await plan();
    final id = await dispatch(exit: null);
    expect(
      (await report(
        6,
        'installed',
        op: id,
        facts: {'installedVersion': '2'},
      ))['ok'],
      false,
    );
    expect((await report(6, 'blocked', reason: 'UNKNOWN_RESULT'))['ok'], true);
    expect((await install())['value']['operationId'], id);
    expect(port.channels, hasLength(1));
    expect(current().version, '1');
  });
  test('expiry and external edit stop queued installation', () async {
    await plan();
    port.available = false;
    final id = (await install())['value']['operationId'] as String;
    await h.repository.write((r) => r.putSoftwareCard(current()..revision = 2));
    port.available = true;
    h.clock.advance(const Duration(seconds: 1));
    await featureTurns();
    expect(store.get(id)!.state, 'cancelled');
    expect(port.channels, isEmpty);
    expect(
      (await history())['value']['items'].first['blockedReason'],
      'CONFLICT',
    );
    check = h.newId();
    expect((await report(1, 'checking', os: true))['ok'], true);
    h.clock.utc += 7200000;
    expect(
      (await report(2, 'detected', os: true, facts: release))['ok'],
      false,
    );
    expect(
      h.repository.read((r) => r.updateCheck(check)!.stages.last.blockedReason),
      'REPORT_TIMEOUT',
    );
  });
  test(
    'no change needs fresh proof, prior observation cannot prove next check',
    () async {
      await report(1, 'checking');
      expect(
        (await report(
          2,
          'unchanged',
          facts: {...release, ...healthy, 'installedVersion': '2'},
        ))['ok'],
        true,
      );
      expect(current().revision, 2);
      expect((await report(2, 'blocked', reason: 'SOURCE'))['ok'], false);
    },
  );
  test(
    'negative observations preserve unknowns without updating card',
    () async {
      for (final running in ['1', null]) {
        check = h.newId();
        await report(1, 'checking');
        final data = {
          'installedVersion': '2',
          'runningVersion': running,
          'healthStatus': running == null ? 'unknown' : 'unhealthy',
          'restartRequired': running == null ? null : true,
        };
        final r = await report(
          2,
          'blocked',
          reason: running == null ? 'HEALTH' : 'RESTART',
          facts: data,
        );
        expect(r['ok'], true, reason: '$r');
        expect(r['value']['observation']['runningVersion'], running);
        expect(current().version, '1');
      }
    },
  );
  test('scope, duplicate attempts and source credentials', () async {
    await report(1, 'checking');
    expect(
      (await report(
        2,
        'detected',
        facts: {...release, 'releaseSource': 'https://user:pw@example.org'},
      ))['ok'],
      false,
    );
    final other = await issueOperationGrant(h);
    session = await open(other);
    expect((await history())['value']['items'], isEmpty);
    expect((await report(1, 'checking'))['ok'], false);
    check = h.newId();
    expect((await report(1, 'checking'))['error']['code'], 'CONFLICT');
    await h.grants.revoke(h.actors.ui, client, confirmed: true);
    expect(
      h.repository.read(
        (r) => r.latestObservation(profile, card)!.blockedReason,
      ),
      'CANCELLED',
    );
  });

  for (final name in ['fleet.snapshot', 'events.wait']) {
    test(
      '$name cancelled between two protected observations returns no data',
      () async {
        expect((await report(1, 'checking'))['ok'], true);
        check = h.newId();
        expect((await report(1, 'checking', os: true))['ok'], true);
        await featureTurns();
        expect(h.repository.read((r) => r.observationCount()), 2);
        final revision = (await invoke(
          'fleet.snapshot',
          {},
        ))['value']['revision'];
        reading = Completer<void>();
        resume = Completer<void>();
        final pending = invoke(name, {
          if (name == 'events.wait') 'changedSince': revision,
        });
        await reading!.future;
        final id = sequence;
        await session.handle({
          'jsonrpc': '2.0',
          'method': 'notifications/cancelled',
          'params': {'requestId': id},
        });
        resume!.complete();
        expect(await pending, {
          'jsonrpc': '2.0',
          'id': id,
          'error': {'code': -32800, 'message': 'REQUEST_CANCELLED'},
        });
        expect(owner.feed.waiters, 0);
      },
    );
  }
  test('OS uses its own target and no software revision', () async {
    expect((await report(1, 'checking', os: true))['ok'], true);
    expect(
      (await report(
        2,
        'unchanged',
        os: true,
        facts: {
          ...release,
          'installedVersion': '2',
          'healthStatus': 'notApplicable',
          'restartRequired': true,
        },
      ))['ok'],
      true,
    );
    expect(current().revision, 1);
    check = h.newId();
    await report(1, 'checking', os: true);
    await h.repository.write((r) {
      final p = r.profile(profile)!;
      p.connectionRevision++;
      r.putProfile(p);
    });
    expect(
      (await report(
        2,
        'blocked',
        reason: 'NO_METHOD',
        os: true,
      ))['error']['code'],
      'REVISION_CONFLICT',
    );
    expect(
      h.repository.read(
        (r) => r.latestObservation(profile, null)!.blockedReason,
      ),
      'TARGET_CHANGED',
    );
  });
  test('failed install and duplicate stages preserve history', () async {
    await plan();
    expect(
      (await report(2, 'detected', facts: release))['value']['sequence'],
      2,
    );
    expect(
      (await report(
        2,
        'detected',
        facts: {...release, 'availableVersion': '3'},
      ))['ok'],
      false,
    );
    final id = await dispatch(exit: 7);
    expect(
      (await report(
        6,
        'installed',
        op: id,
        facts: {'installedVersion': '2'},
      ))['ok'],
      false,
    );
    expect((await report(6, 'blocked', reason: 'INSTALL'))['ok'], true);
    check = h.newId();
    await report(1, 'checking');
    await report(2, 'blocked', reason: 'NO_METHOD');
    final facts = await owner.checks!.local(h.actors.ui, profile, card, 1);
    expect(facts!['blockedReason'], 'NO_METHOD');
    expect(facts['availableVersion'], isNull);
  });
  test('stopped service after install preserves installed evidence only in history', () async {
    await plan();
    final id = await dispatch();
    await report(6, 'installed', op: id, facts: {'installedVersion': '2'});
    expect(
      (await report(
        7,
        'blocked',
        reason: 'HEALTH',
        facts: {
          'installedVersion': null,
          'runningVersion': null,
          'restartRequired': null,
          'healthStatus': 'unhealthy',
        },
      ))['ok'],
      true,
    );
    final items = (await history())['value']['items'] as List;
    expect(items.first['observation']['installedVersion'], isNull);
    expect(items[1]['observation']['installedVersion'], '2');
    expect(current().version, '1');
  });
  test(
    'failed linking transaction never dispatches, retry links once',
    () async {
      await plan();
      h.repository.failAfterWrite = 3;
      expect((await install())['ok'], false);
      h.repository.failAfterWrite = null;
      expect(port.channels, isEmpty);
      expect(
        h.repository.read((r) => r.updateCheck(check)!.stages.last.state),
        'planned',
      );
      await dispatch();
      expect(port.channels, hasLength(1));
    },
  );

  for (final service in ['', null]) {
    test(
      'public image digest with no service ($service), two attempts visible after revoke',
      () async {
        await h.repository.write(
          (r) => r.putSoftwareCard(current()..service = service),
        );
        final first = check;
        await report(1, 'checking');
        final data = {
          'availableVersion': '1',
          'installedVersion': '1',
          'releaseSource': 'registry.example.org/team/app@sha256:${'a' * 64}',
          'healthStatus': 'notApplicable',
          'restartRequired': false,
        };
        expect((await report(2, 'unchanged', facts: data))['ok'], true);
        check = h.newId();
        await report(1, 'checking');
        await h.grants.revoke(h.actors.ui, client, confirmed: true);
        final page = await software.checkHistory!(
          h.actors.ui,
          profile,
          card,
          null,
        );
        final list = page['items'] as List;
        expect(list, hasLength(4));
        expect(
          list.where((v) => v['checkId'] == first).first['state'],
          'unchanged',
        );
        expect(
          list.where((v) => v['checkId'] == check).first['blockedReason'],
          'CANCELLED',
        );
        expect(current().revision, 1);
      },
    );
  }

  test(
    'authorization headers cannot be published as release sources',
    () async {
      await report(1, 'checking');
      for (final secret in [
        'access_token:fixture',
        'refresh_token:fixture',
        'client_secret:fixture',
        'accessToken:fixture',
        'X-API-Key:fixture',
        'private_key:fixture',
        '{"password":"fixture"}',
        '{"token":"fixture"}',
        '%7B%22token%22%3A%22fixture%22%7D',
        'Authorization: Basic dW5pdDpmYWtl',
        'Basic dW5pdDpmYWtl',
        'Proxy-Authorization: Bearer synthetic',
        'Cookie: session=fixture',
        'https://user:pw@example.org/path',
      ]) {
        expect(
          (await report(
            2,
            'detected',
            facts: {...release, 'releaseSource': secret},
          ))['ok'],
          false,
        );
      }
      expect((await history())['value']['items'], hasLength(1));
      final published = await owner.checks!.local(
        h.actors.ui,
        profile,
        card,
        1,
      );
      expect(published!['updateState'], 'checking');
      expect(published['releaseSource'], isNull);
    },
  );

  for (final os in [true, false]) {
    test(
      'replace trust during initial protection, no previous observation, os=$os',
      () async {
        final endpoint = current().endpointId;
        await h.repository.write(
          (r) =>
              r.putEndpoint(r.endpoint(endpoint)!..acceptedFingerprint = 'old'),
        );
        protecting = Completer<void>();
        resume = Completer<void>();
        final pending = report(1, 'checking', os: os);
        await protecting!.future;
        await h.repository.write((r) {
          final e = r.endpoint(endpoint)!;
          e.trustRevision++;
          e.acceptedFingerprint = 'new';
          r.putEndpoint(e);
        });
        resume!.complete();
        expect((await pending)['error']['code'], 'REVISION_CONFLICT');
        expect(h.repository.read((r) => r.updateCheck(check)), isNull);
        expect(
          h.repository.read(
            (r) => r.latestObservation(profile, os ? null : card),
          ),
          isNull,
        );
      },
    );
  }

  for (final suffix in ['', '@sha256:${'a' * 64}']) {
    test('public short image tag with digest=${suffix.isNotEmpty}', () async {
      await report(1, 'checking');
      final source = 'fixture:1.27$suffix';
      final result = await report(
        2,
        'detected',
        facts: {...release, 'releaseSource': source},
      );
      expect(result['value']['observation']['releaseSource'], source);
    });
  }

  test(
    'repository path segments do not turn public references into secret fields',
    () async {
      for (final source in [
        'registry.example.org/team/user-service:1.2',
        'https://downloads.example.org/end-user-tools',
        'https://github.com/Azure/azure-key-vault',
      ]) {
        check = h.newId();
        await report(1, 'checking');
        final result = await report(
          2,
          'detected',
          facts: {...release, 'releaseSource': source},
        );
        expect(result['value']['observation']['releaseSource'], source);
        await report(3, 'blocked', reason: 'POLICY');
      }
    },
  );
}
