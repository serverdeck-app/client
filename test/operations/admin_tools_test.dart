import 'dart:async';
import 'dart:convert';

import 'package:serverdeck/journals/journal_models.dart';
import 'package:serverdeck/journals/journal_owner.dart';
import 'package:serverdeck/journals/journal_protocol.dart';
import 'package:serverdeck/monitoring/monitoring_history.dart';
import 'package:serverdeck/monitoring/monitoring_owner.dart';
import 'package:serverdeck/mcp/router.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/operations/admin_tools.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/memory_files.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';
import '../fixtures/command_port.dart';
import '../journals/journal_owner_test.dart' show FakeJournalConnection;
import '../mcp/router_contract_test.dart' show rpc;

import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/sftp/sftp_packet.dart';
import 'package:dartssh2/src/ssh_channel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Synthetic v3 server. A competing writer creates the path after the check.
class _Channel extends Fake implements SSHChannel {
  _Channel(this.version);
  final String? version;
  int? forcedStatus;
  final _stream = StreamController<SSHChannelData>();
  final packets = <int>[];
  String? target;
  @override
  Stream<SSHChannelData> get stream => _stream.stream;
  @override
  Future<void> close() => _stream.close();
  @override
  void addData(Uint8List data, {int? type}) {
    final request = data[4];
    late Uint8List payload;
    if (request == 1) {
      payload = SftpVersionPacket(3, {
        if (version != null) 'posix-rename@openssh.com': version!,
      }).encode();
    } else {
      packets.add(request);
      final reject = request == 18 && target != null;
      if (!reject) target = 'new';
      payload = SftpStatusPacket(
        requestId: ByteData.sublistView(data).getUint32(5),
        code: forcedStatus ?? (reject ? 4 : 0),
        message: '',
      ).encode();
    }
    final size = ByteData(4)..setUint32(0, payload.length);
    _stream.add(
      SSHChannelData(
        Uint8List.fromList([...size.buffer.asUint8List(), ...payload]),
      ),
    );
  }
}

void main() {
  test(
    'create uses v3 no-replace even if POSIX replace is available',
    () async {
      final channel = _Channel('1');
      final client = SftpClient(channel);
      addTearDown(client.close);
      await client.handshake;
      channel.target = 'competitor';
      await expectLater(
        client.renameNoReplace('/tmp', '/target'),
        throwsA(isA<SftpStatusError>()),
      );
      expect(channel.packets, [18]);
      expect(channel.target, 'competitor');
      await client.renamePosix('/tmp', '/target');
      expect(channel.packets, [18, 200]);
      expect(channel.target, 'new');
    },
  );
  test('EOF is not affirmative rename acknowledgement', () async {
    final channel = _Channel('1')..forcedStatus = 1;
    final client = SftpClient(channel);
    addTearDown(client.close);
    await expectLater(
      client.renameNoReplace('/tmp', '/target'),
      throwsA(isA<SftpError>()),
    );
    await expectLater(
      client.renamePosix('/tmp', '/target'),
      throwsA(isA<SftpError>()),
    );
  });
  for (final version in [null, '2']) {
    test('no fallback with extension version $version', () async {
      final channel = _Channel(version);
      final client = SftpClient(channel);
      addTearDown(client.close);
      await expectLater(
        client.renamePosix('/tmp', '/target'),
        throwsA(isA<SftpExtensionError>()),
      );
      expect(channel.packets, isEmpty);
      await client.renameNoReplace('/tmp', '/target');
      expect(channel.packets, [18]);
    });
  }

  group('local administration', () {
    late FeatureHarness h;
    late OperationOwner commands;
    late FakeCommands port;
    late List<String> faults;
    late MonitoringOwner monitoring;
    late JournalsOwner journals;
    late FakeJournalConnection connection;
    late String profile, source, client;
    late McpSession session;
    var seq = 0;
    Future<Uint8List> mask(Uint8List data, String purpose) async =>
        Uint8List.fromList(data);
    setUp(() async {
      h = FeatureHarness(
        onClientInvalidated: (id) => commands.invalidateClient(id),
      );
      profile = await h.create();
      source = h.newId();
      final store = OperationStore(
        repository: h.repository,
        utcNow: h.clock.now,
        newId: h.newId,
        protect: mask,
        unprotect: mask,
      );
      await store.initialize();
      faults = [];
      commands = OperationOwner(
        recordFault: (actor, fault) {
          faults.add(fault.code);
          h.grants.recordFault(actor, fault);
        },
        store: store,
        port: port = FakeCommands(),
        state: h.state,
        actors: h.actors,
        now: h.clock.monotonic,
        schedule: h.clock.schedule,
      );
      connection = FakeJournalConnection();
      journals = JournalsOwner(
        repository: h.repository,
        actor: h.actors.ui,
        connections: connection,
        newId: h.newId,
        utcNow: h.clock.now,
        monotonicNow: h.clock.monotonic,
        schedule: h.clock.schedule,
      );
      monitoring = MonitoringOwner(
        historyStore: h.repository,
        operations: h.operations,
        actor: h.actors.ui,
        connections: h.connections,
        isSyncAutoBlocked: (_) => false,
        utcNow: h.clock.now,
        monotonicNow: h.clock.monotonic,
        schedule: h.clock.schedule,
      );
      client = await issueOperationGrant(h);
      session = McpRouter(
        operations: h.operations,
        grants: h.grants,
        schemas: ToolSchemas(operationRegistry()),
        release: 'unit',
        commands: commands,
        admin: AdminTools(commands, journals, monitoring),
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
      await commands.stopAdmission();
      await commands.dispose();
      commands.store.dispose();
      await monitoring.dispose();
      await journals.dispose();
      await connection.stream.close();
      await h.dispose();
    });
    Future<dynamic> call(
      String name,
      Map<String, dynamic> args, {
      McpResponseScope? scope,
    }) async {
      final frame = await session.handle(
        rpc(++seq, 'tools/call', {
          'name': name,
          'arguments': {'profileId': profile, ...args},
        }),
        responseScope: scope,
      );
      return frame?['result'] is Map
          ? (frame!['result'] as Map)['structuredContent']
          : frame;
    }

    late MemoryFiles fs;
    const path = '/tmp/demo.cfg';
    Future<dynamic> readFile([Map<String, dynamic> args = const {}]) =>
        call('files.read', {'path': path, ...args});
    Future<dynamic> writeFile(
      String key, {
      String? tag,
      String data = 'AQI=',
    }) => call('files.write', {
      'path': path,
      'idempotencyKey': key,
      'expectedTag': tag,
      'data': data,
    });
    setUp(() {
      fs = MemoryFiles();
      port.startFiles = fs.start;
    });
    test('absolute POSIX path, base64, UTF-8 bytes and continuation are validated before SSH', () async {
      for (final p in [
        'foo',
        '/',
        '//test',
        '/a/../b',
        '/./a',
        '/x/',
        '/a\x00b',
        '/${'я' * 2048}',
      ]) {
        expect((await readFile({'path': p}))['error']['code'], -32602);
      }
      for (final data in ['Zg', 'Zg=', 'Zm==', 'a' * 87384]) {
        expect((await writeFile('key', data: data))['error']['code'], -32602);
      }
      expect((await readFile({'offset': 1}))['error']['code'], -32602);
      expect(fs.starts, 0);
    });
    test('whole-file tag protects paged reads, stat and 64 KiB cap', () async {
      final bytes = Uint8List(65536)..[65535] = 42;
      fs.files[path] = bytes;
      final stat = (await readFile({'statOnly': true}))['value'];
      expect(stat['size'], 65536);
      expect(stat['data'], isNull);
      final first = (await readFile())['value'];
      expect(first['nextOffset'], 16384);
      final next = {'offset': 65535, 'expectedTag': stat['tag']};
      expect((await readFile(next))['value']['data'], 'Kg==');
      bytes[0] = 1;
      expect((await readFile(next))['error']['code'], 'REVISION_CONFLICT');
      fs.files[path] = Uint8List(65537);
      expect((await readFile())['error']['code'], 'FILE_TOO_LARGE');
      fs.links.add(path);
      expect((await readFile())['error']['code'], 'UNSUPPORTED');
      fs.denied = true;
      expect((await readFile())['error']['code'], 'PERMISSION_DENIED');
    });
    test('create, replace, strict tag and empty target', () async {
      final write = (await writeFile('new'))['value'];
      expect(write['state'], 'completed');
      expect(write['exitCode'], isNull);
      expect(write['kind'], 'write');
      expect(fs.files[path], [1, 2]);
      expect(
        (await writeFile('again'))['value']['reason'],
        'REVISION_CONFLICT',
      );
      final tag = (await readFile())['value']['tag'] as String;
      fs.replace = false;
      expect(
        (await writeFile('missing', tag: tag))['value']['reason'],
        'UNSUPPORTED',
      );
      fs.replace = true;
      expect(
        (await writeFile('replace', tag: tag, data: ''))['value']['state'],
        'completed',
      );
      expect(fs.files[path], isEmpty);
      expect(
        (await readFile())['value']['tag'],
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        (await writeFile('stale', tag: tag))['value']['reason'],
        'REVISION_CONFLICT',
      );
      expect(fs.files, hasLength(1));
    });
    test(
      'lost rename confirmation remains unknown even on duplicate',
      () async {
        fs.lose = true;
        final row = (await writeFile('uncertain'))['value'];
        expect(row['state'], 'unknown');
        expect(
          (await writeFile('uncertain'))['value']['operationId'],
          row['operationId'],
        );
        expect(fs.renames, 1);
        expect((await readFile())['value']['data'], 'AQI=');
      },
    );
    test(
      'second check preserves competitor and removes only owned temporary file',
      () async {
        fs.beforeRename = () {
          fs.files[path] = Uint8List(8);
        };
        expect(
          (await writeFile('race'))['value']['reason'],
          'REVISION_CONFLICT',
        );
        expect(fs.files.keys, [path]);
        fs.files.clear();
        fs.collide = true;
        expect((await writeFile('collision'))['value']['state'], 'failed');
        expect(fs.files[fs.lastTemp], hasLength(3));
        expect(fs.renames, 0);
      },
    );
    test(
      'same profile and path serialize through rename and retirement',
      () async {
        fs.delay = Completer<void>();
        final one = writeFile('one');
        await featureTurns();
        final two = writeFile('two');
        await featureTurns();
        expect(fs.starts, 1);
        fs.delay!.complete();
        expect((await one)['value']['state'], 'completed');
        expect((await two)['value']['reason'], 'REVISION_CONFLICT');
        expect(fs.renames, 1);
      },
    );
    test('maximum-size file roundtrip and idempotent retry after permission denial', () async {
      final data = base64.encode(Uint8List(65536));
      fs.denied = true;
      expect(
        (await writeFile('no', data: data))['value']['reason'],
        'PERMISSION_DENIED',
      );
      fs.denied = false;
      expect(
        (await writeFile('no', data: data))['value']['reason'],
        'PERMISSION_DENIED',
      );
      expect(fs.starts, 1);
      expect(
        (await writeFile('ok', data: data))['value']['state'],
        'completed',
      );
      expect((await readFile({'maxBytes': 65536}))['value']['data'], data);
    });
    test('cancel before the rename packet prevents the effect', () async {
      fs.delay = Completer<void>();
      final row = (await call('files.write', {
        'path': path,
        'idempotencyKey': 'stop',
        'data': 'AQI=',
        'expectedTag': null,
        'waitMs': 0,
      }))['value'];
      await featureTurns();
      expect(fs.starts, 1);
      await commands.cancel(h.actors.ui, row['operationId']);
      fs.delay!.complete();
      await featureTurns();
      expect(commands.read(h.actors.ui, row['operationId']).state, 'cancelled');
      expect(fs.renames, 0);
      expect(fs.files.containsKey(path), false);
    });
    test(
      'disappearing between lstat and open respects read and replacement tags',
      () async {
        fs.files[path] = Uint8List(1);
        final tag = (await readFile())['value']['tag'] as String;
        fs.disappearOnOpen = true;
        expect((await readFile())['error']['code'], 'NOT_FOUND');
        fs.files[path] = Uint8List(1);
        expect(
          (await readFile({'offset': 1, 'expectedTag': tag}))['error']['code'],
          'REVISION_CONFLICT',
        );
        fs.disappearOnOpen = false;
        fs.files[path] = Uint8List(1);
        fs.beforeRename = () {
          fs.disappearOnOpen = true;
        };
        expect(
          (await writeFile('gone', tag: tag))['value']['reason'],
          'REVISION_CONFLICT',
        );
        expect(fs.renames, 0);
        expect(fs.files, isEmpty);
      },
    );
    test(
      'file errors preserve the remote stage in tools and diagnostics',
      () async {
        final missing = (await readFile())['error'];
        expect(missing['code'], 'NOT_FOUND');
        expect(missing['stage'], 'read');
        fs.files[path] = Uint8List(0);
        final stale = (await readFile({'expectedTag': '0' * 64}))['error'];
        expect(stale['code'], 'REVISION_CONFLICT');
        expect(stale['stage'], 'read');
        final tag = (await readFile())['value']['tag'] as String;
        fs.beforeRename = () {
          fs.files[path] = Uint8List(3);
        };
        expect(
          (await writeFile('collision.2', tag: tag))['value']['reason'],
          'REVISION_CONFLICT',
        );
        final frame = await session.handle(
          rpc(++seq, 'tools/call', {
            'name': 'system.diagnostics',
            'arguments': <String, dynamic>{},
          }),
        );
        final payload = frame!['result'] as Map;
        final rows = payload['structuredContent']['value']['items'] as List;
        expect(rows.map((r) => [r['code'], r['stage']]), [
          ['REVISION_CONFLICT', 'run'],
          ['REVISION_CONFLICT', 'read'],
          ['NOT_FOUND', 'read'],
        ]);
        expect(jsonEncode(frame), isNot(contains(path)));
      },
    );
    Future<dynamic> listing(
      String stdout, {
      Map<String, dynamic> args = const {},
      int exit = 0,
      String stderr = '',
    }) async {
      final result = call('services.list', args);
      await featureTurns();
      final channel = port.channels.last;
      expect(channel.command, contains('list-units --plain'));
      channel.sink(utf8.encode(stdout), false);
      channel.sink(utf8.encode(stderr), true);
      channel.finish(exit: exit);
      return result;
    }

    const units =
        'z.service loaded inactive dead Z\na.service loaded active running A\n';
    test('service identities are validated before dispatch and pages detect changes', () async {
      for (final unit in [
        '--bad.service',
        'a;id.service',
        'x.service\n',
        'a.socket',
        '${'a' * 248}.service',
      ]) {
        expect(
          (await call('services.restart', {
            'unit': unit,
            'idempotencyKey': 'k',
          }))['error']['code'],
          -32602,
        );
      }
      expect(port.channels, isEmpty);
      final first = (await listing(units, args: {'limit': 1}))['value'];
      expect(first['items'].single['unit'], 'a.service');
      final next = {'cursor': first['nextCursor']};
      expect(
        (await listing(units, args: next))['value']['items'].single['sub'],
        'dead',
      );
      expect(
        (await listing(
          units.replaceFirst('dead', 'failed'),
          args: next,
        ))['error']['code'],
        'HISTORY_GAP',
      );
      expect(
        (await listing(
          units,
          args: {'unit': 'z.service'},
        ))['value']['items'].single['active'],
        'inactive',
      );
      expect((await listing('broken'))['error']['code'], 'INVALID_RESPONSE');
      expect((await listing('', exit: 127))['error']['code'], 'UNSUPPORTED');
      expect(
        (await listing('', exit: 1, stderr: 'Access denied'))['error']['code'],
        'PERMISSION_DENIED',
      );
    });
    test(
      'service read bounds include stderr and release the channel',
      () async {
        expect(
          (await listing(units, stderr: ' ' * (1048576 - units.length)))['ok'],
          true,
        );
        expect(
          (await listing(units, stderr: ' ' * 1048576))['error']['code'],
          'OUTPUT_BUFFER_FULL',
        );
        final pending = call('services.list', {});
        await featureTurns();
        h.clock.advance(const Duration(seconds: 15));
        expect((await pending)['error']['code'], 'TIMEOUT');
        expect(port.channels.last.isRetired, true);
        port.available = false;
        expect(
          (await call('services.list', {}))['error']['code'],
          'SSH_LOCAL_CAPACITY',
        );
      },
    );
    test(
      'restart uses durable key, preserves exit evidence and never retries',
      () async {
        final args = {'unit': 'test@a.service', 'idempotencyKey': 'restart.1'};
        final pending = call('services.restart', args);
        await featureTurns();
        final channel = port.channels.single;
        expect(channel.command, endsWith("restart -- 'test@a.service'"));
        channel.sink(utf8.encode('Access denied'), true);
        channel.finish(exit: 1);
        final row = (await pending)['value'];
        expect(row['kind'], 'restart');
        expect(row['exitCode'], 1);
        expect(row['reason'], 'PERMISSION_DENIED');
        port.available = false;
        expect(
          (await call('services.restart', args))['value']['operationId'],
          row['operationId'],
        );
        expect(
          (await call('services.restart', {
            ...args,
            'unit': 'other.service',
          }))['ok'],
          false,
        );
        expect(port.channels, hasLength(1));
      },
    );
    test('lost service output is not proof of an exhausted buffer', () async {
      final pending = call('services.list', {});
      await featureTurns();
      port.channels.single.finish(exit: 0, truncated: true);
      expect((await pending)['error']['code'], 'INVALID_RESPONSE');
    });
    test('revocation interrupts outstanding service reads', () async {
      final pending = call('services.list', {});
      await featureTurns();
      final ch = port.channels.single;
      ch.sink(utf8.encode(units), false);
      await h.grants.revoke(h.actors.ui, client, confirmed: true);
      final result = await pending;
      expect(result['error'], isNotNull);
      expect(jsonEncode(result), isNot(contains('z.service')));
      expect(ch.isRetired, true);
    });
    test(
      'after send, missing exit survives loss of the connection binding',
      () async {
        var lost = false;
        port.checkBinding = () {
          if (lost) throw const OperationException('CONFLICT');
        };
        final pending = call('services.list', {});
        await featureTurns();
        lost = true;
        port.channels.single.finish(
          failure: 'COMMAND_RESULT_UNKNOWN',
          truncated: true,
        );
        expect((await pending)['error']['code'], 'NETWORK_ERROR');
      },
    );
    for (final truncated in [true, false]) {
      test(
        'disconnect with exit after service read, truncated=$truncated',
        () async {
          var lost = false;
          port.checkBinding = () {
            if (lost) throw const OperationException('CONFLICT');
          };
          final pending = call('services.list', {});
          await featureTurns();
          port.channels.single.sink(utf8.encode(units), false);
          lost = true;
          port.channels.single.finish(exit: 0, truncated: truncated);
          final result = await pending;
          expect(
            result['error']['code'],
            truncated ? 'INVALID_RESPONSE' : 'CONFLICT',
          );
          expect(jsonEncode(result), isNot(contains('z.service')));
        },
      );
    }
    test('late CLOSE records one diagnostic, timely retirement none', () async {
      for (final timely in [true, false]) {
        final pending = call('services.list', {});
        await featureTurns();
        final ch = port.channels.last;
        ch.finish(exit: 0, retire: false);
        expect((await pending)['ok'], true);
        h.clock.advance(const Duration(seconds: 4));
        expect(faults, isEmpty);
        if (timely) ch.closed.complete();
        await featureTurns();
        h.clock.advance(const Duration(seconds: 1));
        expect(faults, timely ? isEmpty : ['CLEANUP_REQUIRED']);
        if (!timely) ch.closed.complete();
        await featureTurns();
        h.clock.advance(const Duration(seconds: 10));
        expect(faults, timely ? isEmpty : ['CLEANUP_REQUIRED']);
      }
    });
    for (final revoke in [false, true]) {
      test('cancelled request, delayed close and revoke=$revoke', () async {
        final pending = call('services.list', {});
        await featureTurns();
        final ch = port.channels.single..retireOnAbort = false;
        await session.handle({
          'jsonrpc': '2.0',
          'method': 'notifications/cancelled',
          'params': {'requestId': seq},
        });
        expect((await pending)['error']['code'], -32800);
        if (revoke) await h.grants.revoke(h.actors.ui, client, confirmed: true);
        h.clock.advance(const Duration(seconds: 5));
        expect(faults, revoke ? isEmpty : ['CLEANUP_REQUIRED']);
        expect(ch.isRetired, false);
        await expectLater(commands.drain(), throwsA(isA<OperationException>()));
        ch.closed.complete();
        await featureTurns();
        await commands.drain();
      });
    }
    JournalEntry entry(String id, String text) =>
        JournalEntry(id: id, receivedAt: h.clock.utc, text: text);
    Future<void> seed(List<JournalEntry> rows, {bool partial = false}) =>
        h.repository.write((r) {
          r.putJournalSource(
            JournalSource()
              ..sourceId = source
              ..profileId = profile
              ..target = 'sample.service'
              ..name = 'Fixture'
              ..payload = JournalPayload(
                entries: rows,
                partial: partial,
              ).encode(),
          );
        });
    Future<dynamic> logs([Map<String, dynamic> args = const {}]) =>
        call('logs.read', {'sourceId': source, ...args});
    test(
      'logs fit both RPC representations with heavily escaped cursors',
      () async {
        await seed([
          for (var i = 0; i < 100; i++)
            entry('${'\\' * 4090}${i.toString().padLeft(3, '0')}', 'line'),
        ]);
        final frame = await session.handle(
          rpc(++seq, 'tools/call', {
            'name': 'logs.read',
            'arguments': {
              'profileId': profile,
              'sourceId': source,
              'limit': 100,
            },
          }),
        );
        expect(
          utf8.encode(jsonEncode(frame)).length,
          lessThanOrEqualTo(1048576),
        );
        final payload = frame!['result'] as Map;
        final rows = payload['structuredContent']['value'];
        expect(
          jsonDecode(payload['content'].single['text']),
          payload['structuredContent'],
        );
        expect(rows['items'].length, inInclusiveRange(1, 99));
        final next = await logs({'cursor': rows['nextCursor'], 'limit': 100});
        expect(
          next['value']['items'].first['id'],
          isNot(rows['items'].last['id']),
        );
      },
    );
    test(
      'sources, three UTF-8 fragments, empty tail and selection fence',
      () async {
        await seed([entry('a', 'old'), entry('b', '🟢🟡🔴')]);
        final listing = await call('logs.read', {});
        expect(listing['value']['sources'].single['name'], 'Fixture');
        String? cursor;
        for (final symbol in ['🟢', '🟡', '🔴']) {
          final r = await logs({
            'maxBytes': 4,
            'limit': 1,
            if (cursor != null) 'cursor': cursor,
          });
          expect(r['ok'], isTrue, reason: '$r');
          final v = r['value'], item = v['items'].single;
          expect(item['id'], 'b');
          expect(item['text'], symbol);
          expect(item['truncated'], false);
          expect(v['truncated'], symbol != '🔴');
          expect(v['historyGap'], symbol == '🟢');
          expect(
            item['at'],
            DateTime.fromMillisecondsSinceEpoch(
              h.clock.utc,
              isUtc: true,
            ).toIso8601String(),
          );
          cursor = v['nextCursor'] as String;
        }
        expect((await logs({'cursor': cursor}))['value']['items'], isEmpty);
        expect(
          (await logs({'cursor': cursor, 'query': 'other'}))['error']['code'],
          'INVALID_CURSOR',
        );
        expect(connection.requests, isEmpty);
      },
    );
    test(
      'eviction, filter and partial do not silently skip a lost fragment',
      () async {
        await seed([entry('a', 'abcdef')]);
        final first = await logs({'maxBytes': 4});
        await seed([entry('b', 'next')]);
        final page = (await logs({
          'cursor': first['value']['nextCursor'],
        }))['value'];
        expect(page['historyGap'], true);
        expect(page['items'].single['text'], 'next');
        await seed([entry('z', 'Other'), entry('b', 'Next')], partial: true);
        final partial = (await logs({'query': 'neXT'}))['value'];
        expect(partial['items'].single['id'], 'b');
        expect(partial['historyGap'], true);
      },
    );
    test(
      'wait observes committed arrival order within one timestamp',
      () async {
        await seed([entry('base', 'before')], partial: true);
        await journals.start();
        await h.repository.write((r) {
          final e = r.endpoint(r.profile(profile)!.endpointId)!;
          r.putEndpoint(e..acceptedKeyBytes = [1]);
        });
        final cursor = (await logs())['value']['nextCursor'];
        final pending = logs({'cursor': cursor, 'waitMs': 1000});
        await featureTurns();
        expect(commands.feed.waiters, 1);
        connection.respond = (q) async => q.target == 'sample.service'
            ? JournalReply(events: [entry('z', '1'), entry('a', '2')])
            : JournalReply();
        await journals.reconcile();
        await journals.drain();
        await featureTurns();
        h.clock.advance(const Duration(seconds: 1));
        final r = await pending;
        expect((r['value']['items'] as List).map((e) => e['id']), ['z', 'a']);
      },
    );
    test(
      'a second eviction below an earlier hole restarts the filtered tail',
      () async {
        await seed([]);
        await journals.start();
        await h.repository.write((r) {
          final e = r.endpoint(r.profile(profile)!.endpointId)!;
          r.putEndpoint(e..acceptedKeyBytes = [1]);
        });
        await logs();
        connection.respond = (_) async => JournalReply(
          events: [entry('z', 'match this'), entry('a', 'ignored')],
        );
        await journals.reconcile();
        await journals.drain();
        final original = journals.entries(source);
        h.clock.utc += 100;
        final rest = [for (var i = 0; i < 199; i++) entry('row-$i', 'ignore')];
        await seed([...original, ...rest]);
        h.clock.utc += 3600000;
        const selection = {'limit': 1, 'maxBytes': 4, 'query': 'match'};
        final page = (await logs(selection))['value'];
        expect(page['items'].single['id'], 'z');
        expect(page['truncated'], true);
        await seed([
          ...original,
          ...rest,
          entry('new1', 'match 1'),
          entry('new2', 'match 2'),
        ]);
        final recovered = (await logs({
          ...selection,
          'cursor': page['nextCursor'],
        }))['value'];
        expect(recovered['historyGap'], true);
        expect(recovered['items'].single['id'], 'new2');
      },
    );
    test(
      'response guard redacts deleted source, cross-profile reads fail',
      () async {
        await seed([entry('a', 'private')]);
        final scope = McpResponseScope();
        final frame = await session.handle(
          rpc(++seq, 'tools/call', {
            'name': 'logs.read',
            'arguments': {'profileId': profile, 'sourceId': source},
          }),
          responseScope: scope,
        );
        expect(jsonEncode(frame), contains('private'));
        final other = await h.create(host: 'second.invalid');
        expect((await logs({'profileId': other}))['ok'], false);
        await h.repository.write((r) => r.deleteJournalSource(source));
        expect(
          jsonEncode(session.checkResponse(scope, frame!)),
          isNot(contains('private')),
        );
      },
    );
    test('embedded BOM survives line pagination in both modes', () async {
      const original = 'abcd\uFEFFZ';
      await seed([entry('bom', original)]);
      for (final plain in [true, false]) {
        final args = {'plain': plain, 'maxBytes': 4};
        final first = (await logs(args))['value'];
        final second = (await logs({
          ...args,
          'cursor': first['nextCursor'],
        }))['value'];
        expect(
          first['items'].single['text'] + second['items'].single['text'],
          original,
        );
      }
    });
    test('wait releases on revoke without returning source data', () async {
      await seed([]);
      final pending = logs({'waitMs': 25000});
      await featureTurns();
      expect(commands.feed.waiters, 1);
      await h.grants.revoke(h.actors.ui, client, confirmed: true);
      await featureTurns();
      expect(commands.feed.waiters, 0);
      expect((await pending)['error'], isNotNull);
    });
    test(
      'paused monitoring, saved hour, numeric samples and missing reason',
      () async {
        final now = h.clock.utc;
        await h.repository.saveHistory(
          profile,
          1,
          HistoryCodec.encode([
            HistoryPoint(utcMs: now - 3600000, segment: 'old', cpu: 5),
            HistoryPoint(utcMs: now, segment: 'latest', cpu: 80.25, disk: 0),
          ]),
          () => true,
        );
        final current = await call('metrics.current', {});
        expect(current['value']['items'], hasLength(3));
        expect(current['value']['items'].first['percent'], isNull);
        expect(current['value']['items'].first['reason'], isNotNull);
        final first = await call('metrics.current', {
          'history': true,
          'limit': 2,
        });
        expect(first['value']['items'].first['percent'], 80.25);
        expect(first['value']['items'].last['reason'], isNotNull);
        h.clock.advance(const Duration(seconds: 5));
        await h.repository.saveHistory(
          profile,
          1,
          HistoryCodec.encode([
            HistoryPoint(utcMs: now, segment: 'latest', cpu: 80.25, disk: 0),
            HistoryPoint(utcMs: h.clock.utc, segment: 'new', cpu: 10),
          ]),
          () => true,
        );
        final last = await call('metrics.current', {
          'history': true,
          'cursor': first['value']['nextCursor'],
        });
        expect(last['value']['items'].single['percent'], 0);
        expect(last['value']['nextCursor'], isNull);
        final pending = (await call('metrics.current', {
          'history': true,
          'limit': 3,
        }))['value']['nextCursor'];
        h.clock.utc = now + 3600000;
        expect(
          (await call('metrics.current', {
            'history': true,
            'cursor': pending,
          }))['error']['code'],
          'HISTORY_GAP',
        );
      },
    );
  });
}
