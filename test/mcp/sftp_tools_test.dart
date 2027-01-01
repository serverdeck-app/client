import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';

import '../files/fakes.dart';
import '../files/config_owner_test.dart' show testCard;
import '../files/test_server.dart';

void main() {
  final schemas = ToolSchemas(
    jsonDecode(File('assets/mcp/tools.json').readAsStringSync()),
  );
  late TestServer server;
  late TestFiles h;
  late FilesOwner ui;
  late SftpSession tools;
  late Map<String, dynamic> session;
  setUp(() {
    server = TestServer();
    h = server.host;
    ui = h.owner();
    final actor = h.actors.mcp(clientId: fileId(10), grantVersion: 1);
    h.agent = actor;
    tools = SftpSession(
      ui,
      actor,
      (_) async => h.profile,
      (_) async => h.card,
      () => h.allowed,
    );
    session = {'profileId': h.profile.profileId, 'sessionId': h.session};
  });
  tearDown(() async {
    tools.close();
    await tick();
    await ui.dispose();
  });
  Future<Map<String, dynamic>> run(
    String method,
    Map<String, dynamic> a,
  ) async {
    final name = 'sftp.$method';
    final result = await tools.call(
      name,
      schemas.arguments(name, a),
      (guard) => guard(),
    );
    schemas.output(name, {
      'ok': true,
      'value': result,
      'meta': {'ownerEpoch': fileId(1), 'dataRevision': 1},
    });
    return result;
  }

  Future<Map<String, dynamic>> home() async {
    final page = await run('list', {...session, 'home': true});
    return {
      ...session,
      'snapshotId': page['snapshotId'],
      if (page['items'].isNotEmpty) 'entryId': page['items'].first['entryId'],
    };
  }

  test('config response guard checks software again and a second session cannot read the open preview', () async {
    h.card = testCard();
    server.files['/home/conf'] = Uint8List.fromList(
      utf8.encode('private-test-marker'),
    );
    final other = SftpSession(
      ui,
      h.agent!,
      (_) async => h.profile,
      (_) async => h.card,
      () => true,
    );
    addTearDown(other.close);
    final open = await run('open', {
      ...session,
      'mode': 'preview',
      'path': '/home/conf',
      'softwareId': fileId(7),
      'revision': 1,
    });
    final args = {'actionId': open['actionId'], 'offset': 0, 'count': 16384};
    await expectLater(
      other.call('sftp.chunk', args, (_) {}),
      throwsA(isA<FileIssue>()),
    );
    await expectLater(
      other.call('sftp.list', {...session, 'home': true}, (_) {}),
      throwsA(isA<FileIssue>()),
    );
    late void Function() check;
    await tools.call('sftp.chunk', args, (g) => check = g);
    h.card = testCard(revision: 2);
    expect(check, throwsA(isA<FileIssue>()));
    h.changed();
    await tick();
    expect(ui.busy, isFalse);
  });
  test(
    '5000 entries page by stable IDs and obsolete session is rejected',
    () async {
      for (var i = 0; i < 5000; i++) {
        server.files['/home/f$i'] = Uint8List(0);
      }
      var page = await run('list', {...session, 'home': true});
      final ids = <String>{};
      while (true) {
        for (final entry in page['items']) {
          ids.add(entry['entryId']);
        }
        if (page['nextCursor'] == null) break;
        page = await run('list', {...session, 'cursor': page['nextCursor']});
      }
      expect(ids, hasLength(5000));
      h.session = fileId(5);
      await expectLater(
        run('open', {
          ...session,
          'mode': 'preview',
          'entryId': ids.first,
          'snapshotId': page['snapshotId'],
        }),
        throwsA(isA<FileIssue>()),
      );
    },
  );
  test('lost acknowledgement does not repeat remove', () async {
    server.files['/home/file'] = Uint8List(1);
    final plan = await run('change', {...await home(), 'kind': 'remove'});
    server.lose = true;
    final args = {'actionId': plan['actionId'], 'confirmed': true};
    final result = await run('confirm', args);
    expect(result['outcome'], 'unknown');
    expect(await run('confirm', args), result);
    expect(server.applied, 1);
  });
  test('idle timeout cancels preview even with polling', () async {
    server.files['/home/p'] = Uint8List.fromList(
      List.filled(filePreviewLimit, 65),
    );
    final open = await run('open', {...await home(), 'mode': 'preview'});
    final ref = {'actionId': open['actionId']};
    expect(open['size'], filePreviewLimit);
    await expectLater(
      run('chunk', {...ref, 'offset': 1, 'count': 1}),
      throwsA(isA<FileIssue>()),
    );
    h.clock.advance(const Duration(seconds: 29));
    expect((await run('status', ref))['phase'], 'transfer');
    h.clock.advance(const Duration(seconds: 1));
    await tick();
    expect((await run('status', ref))['issue'], 'TIMEOUT');
    expect(ui.busy, isFalse);
  });
  test('maximum-size upload and download use bounded chunks', () async {
    final plan = await run('open', {
      ...await home(),
      'mode': 'upload',
      'size': fileTransferLimit,
      'name': 'blob',
    });
    final ref = {'actionId': plan['actionId']};
    await run('confirm', {...ref, 'confirmed': true});
    final data = base64Encode(
      Uint8List.fromList(List.generate(fileChunkLimit, (i) => i % 251)),
    );
    for (var offset = 0; offset < fileTransferLimit; offset += fileChunkLimit) {
      final ack = await run('chunk', {
        ...ref,
        'offset': offset,
        'bytesBase64': data,
      });
      expect(ack['nextOffset'], offset + fileChunkLimit);
    }
    expect((await run('finish', ref))['outcome'], 'ok');
    final d = await run('open', {...await home(), 'mode': 'download'});
    final read = {'actionId': d['actionId']};
    for (var offset = 0; offset < fileTransferLimit; offset += fileChunkLimit) {
      final chunk = await run('chunk', {
        ...read,
        'offset': offset,
        'count': fileChunkLimit,
      });
      expect(chunk['bytesBase64'], data);
      expect(chunk['eof'], offset + fileChunkLimit == fileTransferLimit);
    }
    expect((await run('finish', read))['outcome'], 'ok');
  }, timeout: const Timeout(Duration(minutes: 2)));
  for (final mode in ['download', 'preview']) {
    for (final size in [0, 5, 16385]) {
      test('$mode $size EOF, replay and release', () async {
        server.files['/home/a'] = Uint8List.fromList([
          if (mode == 'preview') ...utf8.encode('\ufeff'),
          ...List.filled(size, 65),
        ]);
        final open = await run('open', {...await home(), 'mode': mode});
        expect(open['size'], size);
        final ref = {'actionId': open['actionId']};
        expect((await ui.enter(h.profile)).issue, 'BUSY');
        await expectLater(run('finish', ref), throwsA(isA<FileIssue>()));
        var offset = 0;
        while (true) {
          final args = {...ref, 'offset': offset, 'count': 4096};
          final chunk = await run('chunk', args);
          final calls = server.calls.length;
          expect(await run('chunk', args), chunk);
          expect(server.calls.length, calls);
          offset += base64Decode(chunk['bytesBase64']).length;
          expect(chunk['nextOffset'], offset);
          if (chunk['eof']) break;
        }
        expect(offset, size);
        expect(server.calls.last, 'close');
        expect(h.current.isRetired, isTrue);
        final done = await run('finish', ref);
        expect(done['outcome'], 'ok');
        expect(await run('finish', ref), done);
        expect(ui.busy, isFalse);
        await expectLater(
          run('chunk', {...ref, 'offset': 0, 'count': 1}),
          throwsA(isA<FileIssue>()),
        );
      });
    }
  }
  for (final size in [0, 4]) {
    test('upload $size once with explicit publication', () async {
      final start = await run('open', {
        ...await home(),
        'mode': 'upload',
        'size': size,
        'name': 'file',
      });
      expect(server.files, isEmpty);
      final ref = {'actionId': start['actionId']};
      final ok = {...ref, 'confirmed': true};
      expect((await run('confirm', ok))['phase'], 'transfer');
      if (size > 0) {
        await expectLater(run('finish', ref), throwsA(isA<FileIssue>()));
        final data = {
          ...ref,
          'offset': 0,
          'bytesBase64': base64Encode([1, 2, 3, 4]),
        };
        expect((await run('chunk', data))['nextOffset'], 4);
        await run('chunk', data);
        expect(server.calls.where((op) => op == 'write'), hasLength(1));
      }
      expect(server.files.containsKey('/home/file'), isFalse);
      final result = await run('finish', ref);
      expect(result['outcome'], 'ok', reason: result.toString());
      expect(await run('confirm', ok), result);
      expect(server.files['/home/file'], hasLength(size));
      expect(server.applied, 1);
    });
  }
  test(
    'approval times out, status does not renew or create a folder',
    () async {
      final change = await run('change', {
        ...await home(),
        'kind': 'mkdir',
        'name': 'new',
      });
      final ref = {'actionId': change['actionId']};
      for (var i = 0; i < 20; i++) {
        await run('status', ref);
        h.clock.advance(const Duration(seconds: 30));
      }
      await tick();
      expect(
        (await run('confirm', {...ref, 'confirmed': true}))['issue'],
        'TIMEOUT',
      );
      expect(server.applied, 0);
    },
  );
  test('mkdir and rename replay, explicit cancellation', () async {
    for (final kind in ['mkdir', 'rename', 'remove']) {
      final action = await run('change', {
        ...await home(),
        'kind': kind,
        if (kind != 'remove') 'name': kind,
      });
      final ref = {'actionId': action['actionId']};
      if (kind == 'remove') {
        expect((await run('cancel', ref))['outcome'], 'cancelled');
      } else {
        final confirm = {...ref, 'confirmed': true};
        final done = await run('confirm', confirm);
        expect(done['outcome'], 'ok');
        expect(await run('confirm', confirm), done);
      }
    }
    expect(server.applied, 2);
  });
  test('revocation interrupts active lease, no stale bytes', () async {
    server.files['/home/a'] = Uint8List(20);
    final open = await run('open', {...await home(), 'mode': 'download'});
    h.allowed = false;
    h.changed();
    await tick();
    expect(ui.busy, isFalse);
    await expectLater(
      run('chunk', {'actionId': open['actionId'], 'count': 1, 'offset': 0}),
      throwsA(isA<FileIssue>()),
    );
  });
}
