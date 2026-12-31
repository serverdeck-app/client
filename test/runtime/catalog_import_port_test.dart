import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/profiles/import_formats.dart';
import 'package:serverdeck/runtime/catalog_import_read.dart';
import 'package:serverdeck/runtime/native_platform.dart';
import 'package:serverdeck/runtime/owned_work.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/unix_desktop.dart';
import 'package:serverdeck/runtime/update_activity.dart';

class _Port implements PlatformCatalogImportPort {
  _Port(this.read);
  final Future<CatalogImportInput?> Function(WorkCancellation) read;
  @override
  bool get supportsPutty => true;
  @override
  Future<CatalogImportInput?> readCatalogImport(
    CatalogImportSource source,
    WorkCancellation cancellation,
  ) => read(cancellation);
}

const _source = CatalogImportSource.openSsh;

class _Cleanup {
  final pending = <Future<void>>[];
  late final token = WorkCancellation(trackCleanup: pending.add);
  bool drained = false;

  Future<void> drain() async {
    await Future.wait(pending.toList());
    drained = true;
  }
}

// Bypass the test messenger's serialization copy so we can inspect the
// original mutable channel reply after cancellation.
class _KeyChannel extends MethodChannel {
  _KeyChannel() : super('serverdeck/test-key-bytes');
  final file = Completer<Uint8List>();
  final started = Completer<void>();
  int stops = 0;

  @override
  Future<T?> invokeMethod<T>(String method, [dynamic arguments]) async {
    switch (method) {
      case 'credential.importKey.pick':
        return true as T;
      case 'credential.importKey.file':
        started.complete();
        return await file.future as T;
      case 'credential.importKey.cancel':
        stops++;
        return null;
      default:
        throw StateError('unexpected command');
    }
  }
}

Map<String, Object?> _directSession() => {
  'displayName': 'Dev Box',
  'protocol': 'ssh',
  'host': 'host',
  'port': 22,
  'username': '',
  'proxyMethod': 0,
  'addressFamily': 0,
  'logHostEmpty': true,
  'preConnectEmpty': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('serverdeck/test-catalog');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late NativePlatform platform;
  late WorkCancellation cancel;
  setUp(() {
    platform = NativePlatform(epoch: 'test-owner', channel: channel);
    cancel = WorkCancellation();
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  test('batch key picker is separate and never reads a cancelled choice', () {
    fakeAsync((time) {
      final cleanup = _Cleanup();
      final picked = Completer<bool>();
      final stopped = Completer<void>();
      final methods = <String>[];
      final ids = <Object?>[];
      final activity = UpdateActivity();
      platform.updateActivity = activity;
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        ids.add(call.arguments['request']);
        switch (call.method) {
          case 'credential.importKey.pick':
            return await picked.future;
          case 'credential.importKey.cancel':
            await stopped.future;
            return null;
          default:
            throw StateError('unexpected command');
        }
      });
      final PlatformImportKeyPort keys = platform;
      var cancelled = false;
      unawaited(
        keys.pickImportKey(cleanup.token).then((value) {
          cancelled = value == null;
        }),
      );
      time.elapse(const Duration(minutes: 1));
      expect(cancelled, isFalse);
      expect(methods, ['credential.importKey.pick']);
      cleanup.token.cancel();
      unawaited(cleanup.drain());
      time.flushMicrotasks();
      expect(cancelled, isTrue);
      expect(cleanup.drained, isFalse);
      expect(activity.blocker, isNotNull);
      picked.complete(true);
      time.flushMicrotasks();
      expect(cleanup.drained, isFalse);
      stopped.complete();
      time.flushMicrotasks();
      expect(cleanup.drained, isTrue);
      expect(activity.blocker, isNull);
      expect(ids.first, isNotNull);
      expect(ids.toSet(), hasLength(1));
      expect(methods, [
        'credential.importKey.pick',
        'credential.importKey.cancel',
      ]);
      activity.dispose();
    });
  });

  test(
    'batch key admission rejects a pre-cancelled plan before the picker',
    () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return true;
      });
      final PlatformImportKeyPort unix = UnixPlatform('test-owner');
      cancel.cancel();
      expect(await platform.pickImportKey(cancel), isNull);
      expect(await unix.pickImportKey(cancel), isNull);
      expect(calls, 0);
    },
  );

  test('batch key is a writable copy of the complete original bytes', () async {
    final methods = <String>[];
    final file = Uint8List(1048576)..fillRange(0, 1048576, 0xff);
    file[0] = 13;
    messenger.setMockMethodCallHandler(channel, (call) async {
      methods.add(call.method);
      if (call.method == 'credential.importKey.pick') return true;
      return file;
    });
    final key = (await platform.pickImportKey(cancel))!;
    expect(key, file);
    key.fillRange(0, key.length, 0);
    expect(file.first, 13);
    expect(methods, ['credential.importKey.pick', 'credential.importKey.file']);
  });

  test(
    'cancelled Windows read wipes the late channel buffer before drain',
    () async {
      final keyChannel = _KeyChannel();
      addTearDown(() => keyChannel.setMethodCallHandler(null));
      final keys = NativePlatform(epoch: 'test-owner', channel: keyChannel);
      final cleanup = _Cleanup();
      final picked = keys.pickImportKey(cleanup.token);
      await keyChannel.started.future;
      cleanup.token.cancel();
      expect(await picked, isNull);
      expect(keyChannel.stops, 1);
      final drained = cleanup.drain();
      await Future<void>.delayed(Duration.zero);
      expect(cleanup.drained, isFalse);
      final bytes = Uint8List.fromList([0x42, 0x24]);
      keyChannel.file.complete(bytes);
      await drained;
      expect(bytes, everyElement(0));
    },
  );

  test(
    'batch key selection rejects empty, oversized and failed reads safely',
    () async {
      for (final value in <Object>[
        Uint8List(0),
        Uint8List(1048577),
        PlatformException(code: 'unexpected', message: 'private/path'),
      ]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'credential.importKey.pick') return true;
          if (call.method == 'credential.importKey.cancel') return null;
          if (value is PlatformException) throw value;
          return value;
        });
        await expectLater(
          platform.pickImportKey(cancel),
          throwsA(
            isA<PlatformException>()
                .having((e) => e.code, 'code', 'KEY_PICKER_FAILED')
                .having(
                  (e) => e.toString(),
                  'details',
                  isNot(contains('private')),
                ),
          ),
        );
      }
    },
  );

  for (final timeout in [false, true]) {
    test('late key read is wiped before drain, timeout = $timeout', () {
      fakeAsync((time) {
        final cleanup = _Cleanup();
        final bytes = Uint8List.fromList([0xff, 0x71]);
        final worker = Completer<Uint8List>();
        late WorkCancellation readToken;
        Object? answer;
        final key = guardImportKey(
          cleanup.token,
          (work) => readSelectedImportFile<String>(
            work,
            choose: () async => '/synthetic',
            read: (path, token) {
              readToken = token;
              return worker.future;
            },
          ),
        );
        unawaited(
          key.then<void>(
            (value) {
              answer = value ?? 'cancel';
            },
            onError: (Object error) {
              answer = error;
            },
          ),
        );
        time.flushMicrotasks();
        if (timeout) {
          time.elapse(const Duration(seconds: 30));
          expect(answer, isA<PlatformException>());
        } else {
          cleanup.token.cancel();
          time.flushMicrotasks();
          expect(answer, 'cancel');
        }
        expect(readToken.isCancelled, isTrue);
        unawaited(cleanup.drain());
        time.flushMicrotasks();
        expect(cleanup.drained, isFalse);
        worker.complete(bytes);
        time.flushMicrotasks();
        expect(bytes, everyElement(0));
        expect(cleanup.drained, isTrue);
      });
    });
  }

  test(
    'choice is explicit, before and during picker cancellation skips read',
    () async {
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        expect(call.arguments['ownerEpoch'], 'test-owner');
        return false;
      });
      final stopped = WorkCancellation()..cancel();
      expect(await readImportCandidates(platform, _source, stopped), isNull);
      expect(methods, isEmpty);
      expect(await readImportCandidates(platform, _source, cancel), isNull);
      expect(methods, ['catalog.pick']);
    },
  );

  test('file clock begins only after picker, cancellation signals request and ignores late result', () {
    fakeAsync((time) {
      final picked = Completer<bool>();
      final read = Completer<Uint8List>();
      final methods = <String>[];
      final ids = <Object?>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        ids.add(call.arguments['request']);
        return switch (call.method) {
          'catalog.pick' => await picked.future,
          'catalog.file' => await read.future,
          'catalog.cancel' => null,
          _ => throw StateError('unexpected command'),
        };
      });
      Object? answer;
      unawaited(
        readImportCandidates(platform, _source, cancel).then<void>(
          (rows) {
            answer = rows ?? 'cancelled';
          },
          onError: (Object error) {
            answer = error;
          },
        ),
      );
      time.elapse(const Duration(minutes: 1));
      expect(methods, ['catalog.pick']);
      expect(answer, isNull);
      picked.complete(true);
      time.elapse(const Duration(seconds: 29));
      expect(methods, ['catalog.pick', 'catalog.file']);
      expect(answer, isNull);
      time.elapse(const Duration(seconds: 1));
      expect(
        answer,
        isA<ImportFailure>().having(
          (e) => e.reason,
          'reason',
          ImportFailureKind.timeout,
        ),
      );
      expect(methods.last, 'catalog.cancel');
      expect(ids.first, isNotNull);
      expect(ids.toSet(), hasLength(1));
      read.complete(utf8.encode('Host late'));
      time.flushMicrotasks();
      expect(answer, isA<ImportFailure>());
    });
  });

  test('PuTTY clock starts immediately and late snapshot cannot publish', () {
    fakeAsync((time) {
      final cleanup = _Cleanup();
      final read = Completer<CatalogImportInput?>();
      late WorkCancellation request;
      final port = _Port((token) {
        request = token;
        return read.future;
      });
      Object? answer;
      unawaited(
        readImportCandidates(
          port,
          CatalogImportSource.putty,
          cleanup.token,
        ).then<void>(
          (rows) {
            answer = rows ?? 'cancelled';
          },
          onError: (Object error) {
            answer = error;
          },
        ),
      );
      time.elapse(const Duration(seconds: 29));
      expect(request.isCancelled, isFalse);
      time.elapse(const Duration(seconds: 1));
      expect(request.isCancelled, isTrue);
      expect(
        answer,
        isA<ImportFailure>().having(
          (e) => e.reason,
          'reason',
          ImportFailureKind.timeout,
        ),
      );
      unawaited(cleanup.drain());
      time.flushMicrotasks();
      expect(cleanup.drained, isFalse);
      read.complete(const CatalogPuttyInput([]));
      time.flushMicrotasks();
      expect(answer, isA<ImportFailure>());
      expect(cleanup.drained, isTrue);
    });
  });

  test('a stop listener may cancel the owner during timeout', () {
    fakeAsync((time) {
      final cleanup = _Cleanup();
      final read = Completer<CatalogImportInput?>();
      final port = _Port((token) {
        token.listen(cleanup.token.cancel);
        return read.future;
      });
      var cancelled = false;
      unawaited(
        readImportCandidates(
          port,
          CatalogImportSource.putty,
          cleanup.token,
        ).then((rows) {
          cancelled = rows == null;
        }),
      );
      time.elapse(const Duration(seconds: 30));
      expect(cancelled, isTrue);
      read.complete(null);
      unawaited(cleanup.drain());
      time.flushMicrotasks();
      expect(cleanup.drained, isTrue);
    });
  });

  test(
    'explicit cancellation invalidates late data and disposes source bytes',
    () async {
      final pending = Completer<CatalogImportInput?>();
      final bytes = utf8.encode('Host private');
      final cleanup = _Cleanup();
      final work = readImportCandidates(
        _Port((_) => pending.future),
        _source,
        cleanup.token,
      );
      cleanup.token.cancel();
      expect(await work, isNull);
      final closed = cleanup.drain();
      await Future<void>.delayed(Duration.zero);
      expect(cleanup.drained, isFalse);
      pending.complete(CatalogImportFile(bytes));
      await closed;
      expect(bytes, everyElement(0));
    },
  );

  test('drain includes a nested file worker after the picker has returned', () {
    fakeAsync((time) {
      final cleanup = _Cleanup();
      final picked = Completer<void>();
      final worker = Completer<CatalogImportFile>();
      final bytes = utf8.encode('Host private');
      late WorkCancellation reading;
      final port = _Port((token) async {
        await picked.future;
        return boundedCatalogRead(token, (child) {
          reading = child;
          return worker.future;
        });
      });
      var cancelled = false;
      unawaited(
        readImportCandidates(port, _source, cleanup.token).then((value) {
          cancelled = value == null;
        }),
      );
      picked.complete();
      time.flushMicrotasks();
      cleanup.token.cancel();
      unawaited(cleanup.drain());
      time.flushMicrotasks();
      expect(reading.isCancelled, isTrue);
      expect(cancelled, isTrue);
      expect(cleanup.drained, isFalse);
      worker.complete(CatalogImportFile(bytes));
      time.flushMicrotasks();
      expect(cleanup.drained, isTrue);
      expect(bytes, everyElement(0));
    });
  });

  for (final stoppedFirst in [true, false]) {
    test(
      'Windows timeout reports immediately and drains both channel calls, cancel first = $stoppedFirst',
      () {
        fakeAsync((time) {
          final cleanup = _Cleanup();
          final activity = UpdateActivity();
          platform.updateActivity = activity;
          final file = Completer<Uint8List>();
          final stopped = Completer<void>();
          messenger.setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'catalog.pick':
                return true;
              case 'catalog.file':
                return await file.future;
              case 'catalog.cancel':
                await stopped.future;
                return null;
              default:
                throw StateError('unexpected command');
            }
          });
          Object? answer;
          unawaited(
            readImportCandidates(platform, _source, cleanup.token).then<void>(
              (rows) {
                answer = rows ?? 'cancelled';
              },
              onError: (Object error) {
                answer = error;
              },
            ),
          );
          time.elapse(const Duration(seconds: 30));
          expect(
            answer,
            isA<ImportFailure>().having(
              (e) => e.reason,
              'reason',
              ImportFailureKind.timeout,
            ),
          );
          unawaited(cleanup.drain());
          time.flushMicrotasks();
          expect(cleanup.drained, isFalse);
          void failRead() => file.completeError(
            PlatformException(code: 'CANCELLED', message: 'private'),
          );
          if (stoppedFirst) {
            stopped.complete();
          } else {
            failRead();
          }
          time.flushMicrotasks();
          expect(cleanup.drained, isFalse);
          expect(activity.blocker, isNotNull);
          if (stoppedFirst) {
            failRead();
          } else {
            stopped.complete();
          }
          time.flushMicrotasks();
          expect(cleanup.drained, isTrue);
          expect(activity.blocker, isNull);
          expect(answer, isA<ImportFailure>());
          activity.dispose();
        });
      },
    );
  }

  test('cancelled picker cannot read after a new source was selected', () {
    fakeAsync((time) {
      final old = Completer<bool>();
      final cleanup = _Cleanup();
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        return switch (call.method) {
          'catalog.pick' => methods.length == 1 ? await old.future : true,
          'catalog.file' => utf8.encode('Host current'),
          'catalog.cancel' => null,
          _ => throw StateError('unexpected command'),
        };
      });
      var cancelled = false;
      unawaited(
        readImportCandidates(platform, _source, cleanup.token).then((value) {
          cancelled = value == null;
        }),
      );
      time.flushMicrotasks();
      cleanup.token.cancel();
      unawaited(cleanup.drain());
      time.flushMicrotasks();
      expect(cancelled, isTrue);
      expect(cleanup.drained, isFalse);
      expect(methods, ['catalog.pick', 'catalog.cancel']);
      String? host;
      unawaited(
        readImportCandidates(platform, _source, WorkCancellation()).then((
          value,
        ) {
          host = value?.single.host;
        }),
      );
      time.flushMicrotasks();
      old.complete(true);
      time.flushMicrotasks();
      expect(cleanup.drained, isTrue);
      expect(host, 'current');
      expect(methods, [
        'catalog.pick',
        'catalog.cancel',
        'catalog.pick',
        'catalog.file',
      ]);
    });
  });

  test(
    'discard raw bytes after both a successful and a malformed input',
    () async {
      for (final (text, valid) in [
        ('Host app', true),
        ('Host app\nInclude secret', false),
      ]) {
        final bytes = utf8.encode(text);
        final work = readImportCandidates(
          _Port((_) async => CatalogImportFile(bytes)),
          _source,
          cancel,
        );
        if (valid) {
          expect((await work)!.single.host, 'app');
        } else {
          await expectLater(work, throwsA(isA<ImportFailure>()));
        }
        expect(bytes, everyElement(0));
      }
    },
  );

  test(
    'unexpected errors and fields do not leak paths or private values',
    () async {
      for (final unexpected in [
        () => throw PlatformException(code: 'raw', message: 'hidden/path'),
        () => [
          <String, Object?>{..._directSession(), 'private': 'hidden/path'},
        ],
        () => [
          <String, Object?>{..._directSession(), 'logHostEmpty': 'hidden/path'},
        ],
        () => [_directSession()..remove('preConnectEmpty')],
      ]) {
        messenger.setMockMethodCallHandler(
          channel,
          (call) async => unexpected(),
        );
        await expectLater(
          readImportCandidates(platform, CatalogImportSource.putty, cancel),
          throwsA(
            isA<ImportFailure>().having(
              (e) => e.message,
              'message',
              isNot(contains('hidden')),
            ),
          ),
        );
      }
      await expectLater(
        readImportCandidates(
          _Port((_) => throw StateError('hidden/path')),
          _source,
          cancel,
        ),
        throwsA(
          isA<ImportFailure>().having(
            (e) => e.message,
            'message',
            isNot(contains('hidden')),
          ),
        ),
      );
    },
  );

  test(
    'PuTTY snapshot can be empty, direct or blocked without extra fields',
    () async {
      var rows = <Map<String, Object?>>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'catalog.putty');
        return rows;
      });
      Future<List<ImportCandidate>?> read() =>
          readImportCandidates(platform, CatalogImportSource.putty, cancel);
      expect(await read(), isEmpty);
      rows = [_directSession(), _directSession()..['preConnectEmpty'] = false];
      final result = (await read())!;
      expect(result.first.displayName, 'Dev Box');
      expect(result.last.errors, isNotEmpty);
    },
  );

  test('Unix offers no PuTTY and refuses it before invoking dialogs', () async {
    final unix = UnixPlatform('test-owner');
    expect(unix.supportsPutty, isFalse);
    await expectLater(
      unix.readCatalogImport(CatalogImportSource.putty, cancel),
      throwsA(isA<ImportFailure>()),
    );
  });

  test(
    'file response is bounded, read errors contain only safe reason and line',
    () async {
      Object reply = Uint8List(1048576);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'catalog.pick') return true;
        if (reply is PlatformException) throw reply;
        return reply;
      });
      Future<CatalogImportInput?> read() =>
          platform.readCatalogImport(_source, cancel);
      expect(((await read())! as CatalogImportFile).bytes, hasLength(1048576));
      reply = Uint8List(1048577);
      await expectLater(
        read(),
        throwsA(
          isA<ImportFailure>().having(
            (e) => e.reason,
            'reason',
            ImportFailureKind.bytes,
          ),
        ),
      );
      reply = PlatformException(
        code: 'IMPORT_LINE',
        message: 'hidden/path',
        details: 7,
      );
      await expectLater(
        read(),
        throwsA(
          isA<ImportFailure>()
              .having((e) => e.line, 'line', 7)
              .having((e) => e.message, 'message', isNot(contains('hidden'))),
        ),
      );
    },
  );
}
