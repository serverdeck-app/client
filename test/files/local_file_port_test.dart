import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/local_file_port.dart';
import 'package:serverdeck/files/models.dart';

const epoch = '00000000-0000-4000-8000-000000000001';
const action = '00000000-0000-4000-8000-000000000002';
const other = '00000000-0000-4000-8000-000000000003';
const token = '0123456789abcdef0123456789abcdef';
const selected = {'token': token, 'name': 'config (1).txt', 'size': null};

Matcher issue(String code) =>
    throwsA(isA<FileIssue>().having((e) => e.code, 'code', code));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('serverdeck/files.v1');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late PlatformLocalFiles port;
  late FutureOr<Object?> Function(MethodCall) respond;
  setUp(() {
    port = PlatformLocalFiles(epoch, android: true);
    calls.clear();
    respond = (call) => switch (call.method) {
      'pick' => selected,
      'verifySource' => {'size': null},
      'read' => null,
      'finish' || 'cancel' => true,
      _ => throw StateError('unexpected call'),
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return respond(call);
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'Android reports only the display name and clarified size before reading',
    () async {
      respond = (call) => switch (call.method) {
        'pick' => selected,
        'verifySource' => {'size': 2},
        'read' =>
          call.arguments['offset'] == 2 ? null : Uint8List.fromList([0xff]),
        'finish' => true,
        _ => throw StateError('unexpected call'),
      };
      final chosen = await port.pick(action, upload: true);
      expect(chosen!.name, 'config (1).txt');
      expect(chosen.size, isNull);
      expect(chosen.token, token);
      expect(await port.verifySource(action, token), 2);
      expect(await port.read(action, token, 0, 2), [255]);
      expect(await port.read(action, token, 1, 1), [255]);
      expect(await port.read(action, token, 2, 1), isNull);
      await port.finish(action, token);
      await expectLater(port.finish(action, token), issue('STALE'));
      expect(calls.map((c) => c.method), [
        'pick',
        'verifySource',
        'read',
        'read',
        'read',
        'finish',
      ]);
      const header = {'version': 1, 'ownerEpoch': epoch, 'actionId': action};
      expect(calls.map((c) => c.arguments), [
        {...header, 'direction': 'upload'},
        {...header, 'token': token},
        {...header, 'token': token, 'offset': 0, 'count': 2},
        {...header, 'token': token, 'offset': 1, 'count': 1},
        {...header, 'token': token, 'offset': 2, 'count': 1},
        {...header, 'token': token},
      ]);
    },
  );

  for (final android in [false, true]) {
    test(
      'download with android=$android supports empty finish and sequential writes',
      () async {
        port = PlatformLocalFiles(epoch, android: android);
        respond = (call) => switch (call.method) {
          'pick' => {...selected, 'size': android ? 0 : null},
          'write' => (call.arguments['bytes'] as Uint8List).length,
          'finish' => true,
          _ => throw StateError('unexpected call'),
        };
        await port.pick(action, upload: false);
        await port.finish(action, token);
        expect(calls.map((c) => c.method), ['pick', 'finish']);
        await port.pick(other, upload: false);
        await expectLater(
          port.verifySource(other, token),
          issue('INVALID_RESPONSE'),
        );
        await expectLater(
          port.read(other, token, 0, 1),
          issue('INVALID_RESPONSE'),
        );
        for (final count in [0, fileChunkLimit + 1]) {
          await expectLater(
            port.write(other, token, 0, Uint8List(count)),
            issue('INVALID_RESPONSE'),
          );
        }
        await port.write(other, token, 0, Uint8List.fromList([2, 4, 0]));
        await expectLater(
          port.write(other, token, 0, Uint8List(1)),
          issue('INVALID_RESPONSE'),
        );
        await port.write(other, token, 3, Uint8List(1));
        await port.finish(other, token);
        expect(calls[2].arguments['direction'], 'download');
        expect(calls[3].arguments, {
          'version': 1,
          'ownerEpoch': epoch,
          'actionId': other,
          'token': token,
          'offset': 0,
          'bytes': [2, 4, 0],
        });
        expect(calls[4].arguments['offset'], 3);
      },
    );
  }

  test(
    'action, ticket, direction, verification and EOF gate every call',
    () async {
      await expectLater(port.pick('invalid', upload: true), issue('STALE'));
      await expectLater(
        PlatformLocalFiles('invalid').pick(action, upload: true),
        issue('STALE'),
      );
      await port.pick(action, upload: true);
      await expectLater(port.pick(other, upload: false), issue('BUSY'));
      await expectLater(port.verifySource(other, token), issue('STALE'));
      await expectLater(port.verifySource(action, 'foreign'), issue('STALE'));
      await expectLater(
        port.read(action, token, 0, 1),
        issue('INVALID_RESPONSE'),
      );
      await expectLater(
        port.write(action, token, 0, Uint8List(1)),
        issue('INVALID_RESPONSE'),
      );
      await port.cancel(other);
      expect(await port.verifySource(action, token), isNull);
      await expectLater(
        port.verifySource(action, token),
        issue('INVALID_RESPONSE'),
      );
      await expectLater(port.finish(action, token), issue('INVALID_RESPONSE'));
      for (final (offset, count) in [
        (-1, 1),
        (1, 1),
        (0, 0),
        (0, fileChunkLimit + 1),
      ]) {
        await expectLater(
          port.read(action, token, offset, count),
          issue('INVALID_RESPONSE'),
        );
      }
      expect(await port.read(action, token, 0, 1), isNull);
      await expectLater(
        port.read(action, token, 0, 1),
        issue('INVALID_RESPONSE'),
      );
      await port.finish(action, token);
      expect(calls.map((c) => c.method), [
        'pick',
        'verifySource',
        'read',
        'finish',
      ]);
    },
  );

  test(
    'rejects unsafe names, foreign fields, size, token and platform mismatches',
    () async {
      for (final value in [
        {...selected, 'name': 'a/b'},
        {...selected, 'name': '\u202econfig'},
        {...selected, 'name': 'я' * 128},
        {...selected, 'uri': 'private'},
        {...selected, 'token': token.toUpperCase()},
        {...selected, 'token': '1'},
        {...selected, 'size': -1},
        {...selected, 'size': 0.0},
        {'name': 'test', 'token': token},
      ]) {
        respond = (c) => c.method == 'cancel' ? true : value;
        await expectLater(
          port.pick(action, upload: true),
          issue('INVALID_RESPONSE'),
        );
        expect(calls.last.method, 'cancel');
      }
      respond = (c) => c.method == 'cancel' ? true : selected;
      await expectLater(
        port.pick(action, upload: false),
        issue('INVALID_RESPONSE'),
      );
      await expectLater(
        PlatformLocalFiles(epoch).pick(action, upload: true),
        issue('INVALID_RESPONSE'),
      );
      respond = (c) => c.method == 'cancel' ? true : {...selected, 'size': 0};
      await expectLater(
        PlatformLocalFiles(epoch).pick(action, upload: false),
        issue('INVALID_RESPONSE'),
      );
    },
  );

  test(
    'verifySource rejects changes before the first read and revokes the token',
    () async {
      for (final (size, reply, code) in [
        (1, {'size': 2}, 'CONFLICT'),
        (1, {'size': null}, 'CONFLICT'),
        (null, {'size': fileTransferLimit + 1}, 'LIMIT'),
        (null, {'size': -1}, 'INVALID_RESPONSE'),
        (null, {'size': false}, 'INVALID_RESPONSE'),
        (null, {'size': 1, 'name': 'x'}, 'INVALID_RESPONSE'),
        (null, 1, 'INVALID_RESPONSE'),
      ]) {
        respond = (c) => switch (c.method) {
          'pick' => {...selected, 'size': size},
          'verifySource' => reply,
          _ => true,
        };
        await port.pick(action, upload: true);
        await expectLater(port.verifySource(action, token), issue(code));
        await expectLater(port.read(action, token, 0, 1), issue('STALE'));
        expect(calls.last.method, 'cancel');
      }
      expect(calls.any((c) => c.method == 'read'), isFalse);
    },
  );

  test(
    'neither early EOF, excess, empty progress nor a short write can succeed',
    () async {
      for (final (value, code) in [
        (null, 'CONFLICT'),
        (Uint8List(2), 'CONFLICT'),
        (Uint8List(3), 'INVALID_RESPONSE'),
        (Uint8List(0), 'INVALID_RESPONSE'),
        ([1], 'INVALID_RESPONSE'),
      ]) {
        respond = (c) => switch (c.method) {
          'pick' => selected,
          'verifySource' => {'size': 1},
          'read' => value,
          _ => true,
        };
        await port.pick(action, upload: true);
        await port.verifySource(action, token);
        await expectLater(port.read(action, token, 0, 2), issue(code));
        expect(calls.last.method, 'cancel');
      }
      respond = (c) => switch (c.method) {
        'pick' => {...selected, 'size': 0},
        'write' => 1,
        'finish' => false,
        _ => true,
      };
      await port.pick(action, upload: false);
      await expectLater(
        port.write(action, token, 0, Uint8List(2)),
        issue('INVALID_RESPONSE'),
      );
      await port.pick(other, upload: false);
      await expectLater(port.finish(other, token), issue('INVALID_RESPONSE'));
    },
  );

  test(
    'system cancellation is terminal and drops late replies on owner timeout',
    () async {
      final pending = Completer<Object?>();
      respond = (c) => c.method == 'cancel'
          ? true
          : c.arguments['actionId'] == action
          ? pending.future
          : null;
      final picking = port.pick(action, upload: true);
      final completion = expectLater(picking, issue('STALE'));
      await port.cancel(action);
      await completion;
      await port.cancel(action);
      expect(await port.pick(other, upload: true), isNull);
      pending.complete(selected);
      await Future<void>.delayed(Duration.zero);
      await expectLater(port.verifySource(action, token), issue('STALE'));
      expect(calls.map((c) => c.method), ['pick', 'cancel', 'pick']);
      expect(calls[1].arguments, {
        'version': 1,
        'ownerEpoch': epoch,
        'actionId': action,
      });
    },
  );

  test(
    'cancel interrupts a blocked read without waiting for the provider',
    () async {
      await port.pick(action, upload: true);
      await port.verifySource(action, token);
      final pending = Completer<Object?>();
      respond = (call) => call.method == 'read' ? pending.future : true;
      final completion = expectLater(
        port.read(action, token, 0, 1),
        issue('STALE'),
      );
      await expectLater(port.read(action, token, 0, 1), issue('BUSY'));
      await port.cancel(action);
      await completion;
      pending.complete(Uint8List(1));
      await Future<void>.delayed(Duration.zero);
      expect(calls.map((c) => c.method), [
        'pick',
        'verifySource',
        'read',
        'cancel',
      ]);
    },
  );

  test('platform failures expose only allowlisted codes', () async {
    for (final code in [
      'PERMISSION_DENIED',
      'UNSUPPORTED',
      'BUSY',
      'private',
    ]) {
      respond = (call) {
        if (call.method == 'cancel') return true;
        throw PlatformException(
          code: code,
          message: 'private',
          details: 'private',
        );
      };
      await expectLater(
        port.pick(action, upload: false),
        issue(code == 'private' ? 'LOCAL_IO' : code),
      );
    }
  });
}
