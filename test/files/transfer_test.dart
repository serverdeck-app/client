import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/runtime/update_activity.dart';

import 'fakes.dart';
import 'test_server.dart';

void main() {
  late TestServer server;
  late TestFiles h;
  late TestLocal local;
  late FilesOwner owner;
  void setup({bool android = false, Future<Duration> Function()? pickerClock}) {
    server = TestServer();
    h = server.host;
    local = h.local;
    owner = h.owner(android: android, pickerClock: pickerClock);
    if (android) owner.lifecycle(AppLifecycleState.resumed);
    addTearDown(owner.dispose);
  }

  Future<void> start({int? remoteSize, bool android = false}) async {
    setup(android: android);
    if (remoteSize != null) server.files['/home/a'] = Uint8List(remoteSize);
    expect((await owner.enter(h.profile)).outcome, FileOutcome.ok);
  }

  Future<void> approve({String name = 'saved'}) async {
    await tick();
    final p = owner.prompt!;
    owner.confirm(p, name: name);
    await tick();
  }

  Future<FileResult> send() async {
    final result = owner.upload();
    if (owner.android) await approve();
    await approve();
    return result;
  }

  Future<FileResult> get() async {
    final result = owner.download(owner.directory!.entries.first);
    await approve();
    return result;
  }

  for (final size in [0, 1, 16383, 16384, 16385, fileTransferLimit]) {
    test(
      'byte exact round trip $size, sequential and finish even when empty',
      () async {
        await start();
        local.input = Uint8List(size);
        for (var i = 0; i < size; i++) {
          local.input[i] = (i * 13 + i ~/ 16384) % 251;
        }
        local.unknown = true;
        final upload = await send();
        expect(upload.outcome, FileOutcome.ok, reason: upload.issue);
        expect(upload.bytes, size);
        expect(server.applied, 1);
        expect(server.files.keys, ['/home/saved']);
        expect(
          server.calls.where((op) => op == 'write').length,
          (size + 16383) ~/ 16384,
        );
        expect(local.events.last, 'finish');
        final download = await get();
        expect(download.outcome, FileOutcome.ok, reason: download.issue);
        expect(download.bytes, size);
        expect(local.events.last, 'finish');
        expect(
          local.events.where((op) => op == 'write').length,
          (size + 16383) ~/ 16384,
        );
        final received = local.out.takeBytes();
        expect(received.length, size);
        for (var i = 0; i < size; i++) {
          if (received[i] != (i * 13 + i ~/ 16384) % 251)
            fail('byte $i differs');
        }
      },
    );
  }
  test('actual byte after limit never reaches the temporary file', () async {
    await start();
    local.unknown = true;
    local.input = Uint8List(fileTransferLimit + 1);
    final upload = await send();
    expect(upload.issue, 'LIMIT');
    expect(server.applied, 0);
    expect(upload.partial, isTrue);
    expect(server.files[upload.temporaryPath]!.length, fileTransferLimit);
  });
  for (final size in [null, fileTransferLimit + 1]) {
    test('download size $size rejected before local pick', () async {
      setup();
      server.attrs['/home/a'] = SftpFileAttrs(
        size: size,
        mode: const SftpFileMode.value(0x8180),
      );
      await owner.enter(h.profile);
      expect(
        (await owner.download(owner.directory!.entries.single)).issue,
        size == null ? 'UNSUPPORTED' : 'LIMIT',
      );
      expect(local.events, isEmpty);
    });
  }
  for (final issue in ['LIMIT', 'CONFLICT', 'PERMISSION_DENIED']) {
    test('source verification $issue before all network work', () async {
      await start();
      local.unknown = true;
      if (issue == 'LIMIT') {
        local.verified = fileTransferLimit + 1;
      } else {
        local.verifyFailure = issue;
      }
      final result = await send();
      expect(result.issue, issue);
      expect(h.leases.length, 1);
      expect(local.events, ['pick', 'verify', 'cancel']);
    });
  }
  test(
    'known size cannot change on verify, updated size is shown before connect',
    () async {
      await start();
      local.verified = 5;
      expect((await send()).issue, 'CONFLICT');
      expect(h.leases.length, 1);
      await owner.list('/home');
      local.unknown = true;
      local.input = Uint8List(5);
      int? earlyTotal;
      server.onCall = (op) {
        earlyTotal ??= owner.total;
      };
      expect((await send()).outcome, FileOutcome.ok);
      expect(earlyTotal, 5);
    },
  );
  test('parent changed during upload confirmation', () async {
    await start();
    final upload = owner.upload();
    await tick();
    server.attrs['/home'] = _parent(uid: 4);
    await approve();
    expect((await upload).issue, 'CONFLICT');
    expect(server.files, isEmpty);
    expect(owner.stale, isTrue);
  });
  for (final secondChange in [false, true]) {
    test(
      'creation may change parent mtime with subsequent change=$secondChange',
      () async {
        await start();
        server.onCall = (op) {
          if (op.startsWith('open '))
            server.attrs['/home'] = _parent(mtime: 11);
          if (op == 'close' && secondChange)
            server.attrs['/home'] = _parent(mtime: 12);
        };
        final result = await send();
        expect(
          result.outcome,
          secondChange ? FileOutcome.failed : FileOutcome.ok,
        );
        expect(result.partial, secondChange);
        expect(server.applied, secondChange ? 0 : 1);
      },
    );
  }
  for (final atClose in [true, false]) {
    test('destination collision atClose=$atClose', () async {
      await start();
      void collide() => server.files['/home/saved'] = Uint8List.fromList([42]);
      if (atClose) {
        server.onCall = (op) {
          if (op == 'close') collide();
        };
      } else {
        collide();
      }
      final result = await send();
      expect(result.issue, 'CONFLICT');
      expect(result.partial, atClose);
      expect(server.files['/home/saved'], [42]);
      expect(server.applied, 0);
    });
  }
  test('temporary file with excess permissions receives no data', () async {
    await start();
    local.input = Uint8List(1);
    server.onCall = (op) {
      if (op.startsWith('open '))
        server.attrs[op.substring(5)] = SftpFileAttrs(
          size: 0,
          mode: const SftpFileMode.value(0x81a4),
        );
    };
    final result = await send();
    expect(result.issue, 'PERMISSION_DENIED');
    expect(result.partial, isTrue);
    expect(local.events, isNot(contains('read')));
    expect(server.applied, 0);
  });
  test(
    'OPEN failure after creation retains warning and path without cleanup',
    () async {
      await start();
      server.failAfterCreation = true;
      final result = await send();
      expect(result.issue, 'SFTP_FAILED');
      expect(result.outcome, FileOutcome.failed);
      expect(result.partial, isTrue);
      expect(result.temporaryPath, startsWith('/home/.sd-'));
      expect(server.files.keys, [result.temporaryPath]);
      expect(server.applied, 0);
      expect(
        server.calls.any(
          (s) => s.startsWith('rename ') || s.startsWith('remove '),
        ),
        isFalse,
      );
      expect(local.events, ['pick', 'verify', 'cancel']);
    },
  );
  test(
    'failed final source check never publishes; lost response is unknown',
    () async {
      await start();
      local.finishFailure = 'CONFLICT';
      final failed = await send();
      expect(failed.issue, 'CONFLICT');
      expect(failed.partial, isTrue);
      expect(server.applied, 0);
      await owner.list('/home');
      local.finishFailure = null;
      server.lose = true;
      final result = await send();
      expect(result.outcome, FileOutcome.unknown);
      expect(result.partial, isTrue);
      expect(server.applied, 1);
      expect(owner.stale, isTrue);
    },
  );
  for (final n in [0, 1]) {
    test('download failure at finish leaves possible copy for $n', () async {
      await start(remoteSize: n);
      local.finishFailure = 'LOCAL_IO';
      final result = await get();
      expect(result.issue, 'LOCAL_IO');
      expect(result.partial, isTrue);
      expect(result.outcome, FileOutcome.failed);
    });
  }
  test(
    'cancelled choice no transfer, profile rename invalidates old pick',
    () async {
      await start();
      local.cancelPick = true;
      expect((await owner.upload()).outcome, FileOutcome.cancelled);
      local.cancelPick = false;
      local.choosing = Completer<void>();
      final open = owner.upload();
      await tick();
      h.profile = testProfile(revision: 2);
      h.changed();
      expect((await open).issue, 'STALE');
      local.choosing!.complete();
      await tick();
      expect(owner.prompt, isNull);
      expect(h.leases.length, 1);
      expect(local.events, ['pick', 'pick', 'cancel']);
    },
  );
  for (final choice in [false, true]) {
    test(
      'ten minutes per picker or confirmation, late results fenced: $choice',
      () async {
        await start();
        if (choice) local.choosing = Completer<void>();
        final upload = owner.upload();
        await tick();
        h.clock.advance(const Duration(milliseconds: 599999));
        expect(owner.busy, isTrue);
        expect(h.updates.blocker, UpdateBlocker.data);
        h.clock.advance(const Duration(milliseconds: 1));
        expect((await upload).issue, 'TIMEOUT');
        local.choosing?.complete();
        await tick();
        expect(local.events, ['pick', 'cancel']);
        expect(owner.prompt, isNull);
        expect(h.leases.length, 1);
        expect(h.updates.blocker, isNull);
      },
    );
  }
  test('30 s without progress while waiting for local close', () async {
    await start(remoteSize: 1);
    local.closing = Completer<void>();
    final download = get();
    await tick();
    await tick();
    expect(owner.phase, FilePhase.closing);
    h.clock.advance(const Duration(milliseconds: 29999));
    expect(owner.busy, isTrue);
    h.clock.advance(const Duration(milliseconds: 1));
    expect((await download).issue, 'TIMEOUT');
    local.closing!.complete();
    await tick();
    expect(owner.result!.outcome, FileOutcome.failed);
  });
  test('absolute thirty minutes even while progress advances', () async {
    await start(remoteSize: 91 * fileChunkLimit);
    var n = 0;
    local.beforeWrite = () {
      n++;
      h.clock.advance(const Duration(seconds: 20));
    };
    final result = await get();
    expect(n, 90);
    expect(result.bytes, 89 * fileChunkLimit);
    expect(result.issue, 'TIMEOUT');
    expect(result.partial, isTrue);
  });
  for (final resultFirst in [true, false]) {
    for (final rejected in [true, false]) {
      test(
        'initial sample across overlay, first=$resultFirst rejected=$rejected',
        () async {
          final first = Completer<Duration>();
          var calls = 0;
          setup(
            android: true,
            pickerClock: () =>
                ++calls == 1 ? first.future : Future.value(h.clock.elapsed),
          );
          await owner.enter(h.profile);
          final upload = owner.upload();
          await approve();
          expect(calls, 1);
          owner.lifecycle(AppLifecycleState.inactive);
          if (!resultFirst) owner.lifecycle(AppLifecycleState.resumed);
          if (rejected) {
            first.completeError(StateError('obsolete'));
          } else {
            first.complete(Duration.zero);
          }
          await tick();
          if (resultFirst) {
            expect(local.events, isEmpty);
            expect(owner.busy, isTrue);
            owner.lifecycle(AppLifecycleState.resumed);
          }
          await tick();
          expect(local.events, ['pick']);
          expect(owner.phase, FilePhase.confirm);
          await approve();
          expect((await upload).outcome, FileOutcome.ok);
          expect(local.events.where((v) => v == 'pick'), hasLength(1));
        },
      );
    }
  }
  for (final state in [AppLifecycleState.hidden, AppLifecycleState.paused]) {
    test('real background before native pick cancels request $state', () async {
      final first = Completer<Duration>();
      setup(android: true, pickerClock: () => first.future);
      await owner.enter(h.profile);
      final upload = owner.upload();
      await approve();
      owner.lifecycle(AppLifecycleState.inactive);
      owner.lifecycle(state);
      first.complete(Duration.zero);
      owner.lifecycle(AppLifecycleState.resumed);
      await tick();
      expect(owner.busy, isFalse);
      expect((await upload).outcome, FileOutcome.cancelled);
      expect(local.events, isEmpty);
      expect(h.leases, hasLength(1));
    });
  }
  test('clock retry keeps the original deadline during inactive', () async {
    final first = Completer<Duration>();
    setup(android: true, pickerClock: () => first.future);
    await owner.enter(h.profile);
    final upload = owner.upload();
    await approve();
    owner.lifecycle(AppLifecycleState.inactive);
    first.completeError(StateError('obsolete'));
    await tick();
    h.clock.advance(const Duration(milliseconds: 599999));
    expect(owner.busy, isTrue);
    h.clock.advance(const Duration(milliseconds: 1));
    expect((await upload).issue, 'TIMEOUT');
    owner.lifecycle(AppLifecycleState.resumed);
    await tick();
    expect(local.events, isEmpty);
  });
  test('obsolete failure from a preceding resume cannot cancel the current selection', () async {
    final stale = Completer<Duration>();
    var calls = 0;
    setup(
      android: true,
      pickerClock: () =>
          ++calls == 2 ? stale.future : Future.value(h.clock.elapsed),
    );
    await owner.enter(h.profile);
    local.choosing = Completer<void>();
    final upload = owner.upload();
    await approve();
    for (var i = 0; i < 2; i++) {
      owner.lifecycle(AppLifecycleState.inactive);
      owner.lifecycle(AppLifecycleState.resumed);
      await tick();
    }
    stale.completeError(StateError('obsolete'));
    await tick();
    expect(owner.busy, isTrue);
    local.choosing!.complete();
    await approve();
    expect((await upload).outcome, FileOutcome.ok);
    expect(local.events.where((v) => v == 'pick'), hasLength(1));
  });
  test('Android pause during own picker delays verify until resumed', () async {
    await start(android: true);
    local.choosing = Completer<void>();
    final upload = owner.upload();
    await approve();
    owner.lifecycle(AppLifecycleState.paused);
    local.choosing!.complete();
    await tick();
    expect(local.events, ['pick']);
    expect(h.leases.length, 1);
    expect(owner.prompt, isNull);
    owner.lifecycle(AppLifecycleState.resumed);
    await approve();
    expect((await upload).outcome, FileOutcome.ok);
  });
  test('detached while picking revokes the ticket', () async {
    await start(remoteSize: 1, android: true);
    local.choosing = Completer<void>();
    final download = get();
    await tick();
    await tick();
    owner.lifecycle(AppLifecycleState.detached);
    expect((await download).partial, isTrue);
    local.choosing!.complete();
    await tick();
    expect(local.events, ['pick', 'cancel']);
  });
  for (final pending in [true, false]) {
    test(
      'Android elapsed picker deadline includes sleep, result pending=$pending',
      () async {
        var sleep = Duration.zero;
        setup(android: true, pickerClock: () async => h.clock.elapsed + sleep);
        server.files['/home/a'] = Uint8List(1);
        await owner.enter(h.profile);
        local.choosing = Completer<void>();
        final download = get();
        await tick();
        await tick();
        expect(owner.phase, FilePhase.pick);
        h.clock.advance(const Duration(seconds: 1));
        owner.lifecycle(AppLifecycleState.paused);
        sleep = const Duration(seconds: 599);
        if (!pending) local.choosing!.complete();
        await tick();
        owner.lifecycle(AppLifecycleState.resumed);
        await tick();
        expect(owner.busy, isFalse);
        expect((await download).issue, 'TIMEOUT');
        if (pending) local.choosing!.complete();
        await tick();
        expect(local.events, ['pick', 'cancel']);
        expect(h.leases, hasLength(2));
        expect(server.calls, isNot(contains('read')));
      },
    );
  }
  test(
    'Android re-arms the remaining picker time before the boundary',
    () async {
      var elapsed = Duration.zero;
      setup(android: true, pickerClock: () async => elapsed);
      await owner.enter(h.profile);
      local.choosing = Completer<void>();
      final upload = owner.upload();
      await approve();
      owner.lifecycle(AppLifecycleState.paused);
      elapsed = const Duration(milliseconds: 599999);
      owner.lifecycle(AppLifecycleState.resumed);
      await tick();
      expect(owner.busy, isTrue);
      h.clock.advance(const Duration(milliseconds: 1));
      expect((await upload).issue, 'TIMEOUT');
      local.choosing!.complete();
      await tick();
      expect(local.events, ['pick', 'cancel']);
      expect(h.leases, hasLength(1));
    },
  );
  for (final link in [true, false]) {
    test('parent lost after create, link=$link, requires refresh', () async {
      await start();
      local.input = Uint8List(1);
      server.onCall = (op) {
        if (op.startsWith('open ')) {
          server.folders.remove('/home');
          if (link)
            server.attrs['/home'] = SftpFileAttrs(
              mode: const SftpFileMode.value(0xa180),
            );
        }
      };
      final result = await send();
      expect(result.issue, 'CONFLICT');
      expect(result.partial, isTrue);
      expect(owner.stale, isTrue);
      expect(local.events, isNot(contains('read')));
      expect(server.calls, isNot(contains('write')));
      expect(server.applied, 0);
    });
  }
  for (final android in [true, false]) {
    for (final count in [0, 1]) {
      test(
        'exclusive create collision with $count bytes Android=$android',
        () async {
          await start(android: android, remoteSize: count);
          local.writeFailure = local.finishFailure = 'CONFLICT';
          final result = await get();
          expect(result.issue, 'CONFLICT');
          expect(result.existingDestination, !android);
          expect(result.partial, android);
          expect(local.out.length, 0);
        },
      );
    }
  }
  for (final pause in [false, true]) {
    test('Android inactive then pause=$pause during writing', () async {
      await start(remoteSize: 1, android: true);
      local.writing = Completer<void>();
      final download = get();
      await tick();
      await tick();
      expect(owner.phase, FilePhase.write);
      owner.lifecycle(AppLifecycleState.inactive);
      if (pause) owner.lifecycle(AppLifecycleState.paused);
      owner.lifecycle(AppLifecycleState.resumed);
      local.writing!.complete();
      final result = await download;
      expect(result.outcome, pause ? FileOutcome.cancelled : FileOutcome.ok);
      expect(result.partial, pause);
      expect(local.events.last, pause ? 'cancel' : 'finish');
    });
  }
}

SftpFileAttrs _parent({int mtime = 10, int uid = 10}) => SftpFileAttrs(
  mode: const SftpFileMode.value(0x41c0),
  modifyTime: mtime,
  userID: uid,
  groupID: 1,
);
