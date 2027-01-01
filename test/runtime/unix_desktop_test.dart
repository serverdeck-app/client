import 'dart:async';

import '../mcp/codex_plugin_test.dart' show FakeCodex;

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/app.dart';
import 'package:serverdeck/desktop.dart'
    show UnixExit, startUnixOwnersWhenRunning;
import 'package:serverdeck/domain/mutation_receipts.dart';
import 'package:serverdeck/mcp/pipe_adapter.dart';
import 'package:serverdeck/mcp/unix_pipe.dart';
import 'package:serverdeck/runtime/feature_runtime.dart';
import 'package:serverdeck/runtime/native_platform.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/runtime_coordinator.dart';
import 'package:serverdeck/runtime/unix_desktop.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/storage/store_manifest.dart';
import 'package:serverdeck/storage/workspace_store.dart';
import 'package:serverdeck/updates/unix_updates.dart';
import 'package:serverdeck/updates/update_owner.dart';

import '../fixtures/domain_repository.dart';

import 'fakes.dart';

class _Picker implements PlatformKeyPickerPort {
  @override
  Future<Uint8List?> pickPrivateKey() async => null;
}

class _Ports extends Fake
    implements McpPipePort, UpdatePort, PlatformBrowserPort {
  @override
  Stream<PlatformEvent> get events => const Stream.empty();
  @override
  Future<void> remove() async {}
  @override
  Future<void> cancel() async {}
  int reads = 0;
  @override
  Future<UpdateSnapshot> snapshot() async {
    reads++;
    return const UpdateSnapshot(
      currentVersion: '1.0.0',
      mode: UpdateMode.manual,
    );
  }
}

class _BusyStore extends FakeStore {
  int count = 0;
  @override
  Future<void> open() async {
    count++;
    DesktopBusy.check(
      helperExit: count == 1 ? 75 : 0,
      lease: count == 2 ? -2 : 1,
    );
    return super.open();
  }
}

void main() {
  test(
    'both Unix lease conflicts report temporary busy and allow retry',
    () async {
      final platform = FakePlatform();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: _BusyStore(),
        epoch: 'owner',
        capabilities: PlatformCapabilities.unixDesktop,
      );
      addTearDown(platform.controller.close);
      addTearDown(runtime.dispose);
      await runtime.start();
      for (var i = 0; i < 2; i++) {
        expect(runtime.openingBusy, isTrue);
        expect(runtime.state, RuntimeState.storageBlocked);
        expect(runtime.error, contains('повторите открытие'));
        await runtime.retryOpen();
      }
      expect(runtime.openingBusy, isFalse);
      expect(runtime.acceptsOperations, isTrue);
      await runtime.requestExit();
    },
  );
  test('a resumed bundle with inconsistent version stays blocked without another launch', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final marker = File('${dir.path}/version');
    await marker.writeAsString('2.0.0');
    var binds = 0;
    final updates = UnixUpdates(
      dir.path,
      dir.path,
      '1.0.0',
      resumed: true,
      control: (args) async {
        binds++;
        return '';
      },
    );
    expect(await updates.beforeOpen(), isFalse);
    for (var i = 0; i < 2; i++) {
      await expectLater(
        updates.bindOrRelaunch(exchanged: false),
        throwsA(isA<BundleMismatch>()),
      );
    }
    expect(binds, 0);
    await marker.writeAsString('1.0.0');
    expect(await updates.bindOrRelaunch(exchanged: false), isFalse);
    expect(binds, 1);
  });

  test('hidden owner starts monitoring and updates without a frame, reopening is idempotent', () async {
    final platform = FakePlatform()..visible = false;
    final store = FakeStore()..opening = Completer<void>();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
      capabilities: PlatformCapabilities.unixDesktop,
    );
    final tracking = <bool>[];
    final port = _Ports();
    final owner = UpdateOwner(
      port: port,
      currentVersion: '1.0.0',
      schedule: (_, _) => () {},
    );
    addTearDown(platform.controller.close);
    addTearDown(runtime.dispose);
    addTearDown(owner.dispose);
    runtime.register(owner);
    startUnixOwnersWhenRunning(runtime, () => owner, tracking.add);
    final starting = runtime.start();
    await settleEvents();
    expect(runtime.window, WindowState.trayHidden);
    expect(tracking, isEmpty);
    expect(port.reads, 0);
    store.opening!.complete();
    await starting;
    expect(tracking, [true]);
    expect(port.reads, 1);
    platform.emit('trayOpen');
    await settleEvents();
    await owner.start();
    expect(tracking, [true]);
    expect(port.reads, 1);
    await runtime.requestExit();
    expect(tracking, [true, false]);
  });

  test('desktop system dialogs wait for admission and release on cancellation and error', () async {
    final activity = UpdateActivity();
    addTearDown(activity.dispose);
    final waiting = Completer<String?>();
    activity.closeAdmission();
    var calls = 0;
    final result = desktopUserDialog(activity, () {
      calls++;
      return waiting.future;
    });
    expect(calls, 0);
    activity.resolveAdmission(true);
    await Future<void>.delayed(Duration.zero);
    expect(activity.blocker, UpdateBlocker.dialog);
    waiting.complete(null);
    expect(await result, isNull);
    expect(activity.blocker, isNull);
    await expectLater(
      desktopUserDialog<void>(activity, () async {
        throw StateError('failed');
      }),
      throwsStateError,
    );
    expect(activity.blocker, isNull);
    activity.closeAdmission();
    final denied = desktopUserDialog(activity, () async {
      calls++;
    });
    activity.resolveAdmission(false);
    await expectLater(denied, throwsA(isA<PlatformException>()));
    expect(calls, 1);
    expect(activity.blocker, isNull);
  });
  test(
    'Unix tray open fences shutdown before either native response',
    () async {
      final intent = UnixWindowIntent();
      expect(await intent.hide(() async => true), isTrue);
      final available = Completer<bool>(), show = Completer<bool>();
      final confirming = intent.confirm(() => available.future);
      intent.observe('trayOpen');
      expect(intent.hidden, isFalse);
      final opening = intent.restore(() => show.future);
      available.complete(true);
      expect(await confirming, isFalse);
      show.complete(true);
      expect(await opening, isTrue);
      final hiding = Completer<bool>();
      final pending = intent.hide(() => hiding.future);
      intent.observe('activationRequested');
      hiding.complete(true);
      expect(await pending, isFalse);
      expect(intent.hidden, isFalse);
    },
  );
  test('Unix terminal denial waits for its own receipt or releases on timeout and stop', () async {
    for (final denial in [UnixFrameWriter.denied, UnixFrameWriter.capacity]) {
      final flushed = Completer<void>();
      final writer = UnixFrameWriter((_) async {
        flushed.complete();
      }, () {});
      expect(writer.consume(UnixFrameWriter.receipt), isFalse);
      var completed = false;
      final future = writer.send(denial).then((_) => completed = true);
      await flushed.future;
      await Future<void>.delayed(Duration.zero);
      expect(writer.consume('{}'), isTrue);
      expect(completed, isFalse);
      expect(writer.consume(UnixFrameWriter.receipt), isTrue);
      await future;
      expect(completed, isTrue);
      writer.close();
      final stalled = UnixFrameWriter(
        (_) async {},
        () {},
        timeout: Duration.zero,
      );
      await expectLater(stalled.send(denial), throwsA(isA<TimeoutException>()));
      final stopped = UnixFrameWriter((_) async {}, () {});
      final sending = stopped.send(denial);
      await Future<void>.delayed(Duration.zero);
      stopped.close();
      await expectLater(sending, throwsA(isA<SocketException>()));
    }
  });
  test('Unix writer serializes simultaneous responses and fences pending writes on revoke', () async {
    for (final revoke in [false, true]) {
      final gate = Completer<void>();
      final sent = <String>[];
      var closed = 0;
      final writer = UnixFrameWriter((frame) async {
        sent.add(frame);
        if (frame == 'a') await gate.future;
      }, () => closed++);
      final first = writer.send('a');
      final second = writer.send('b');
      await Future<void>.delayed(Duration.zero);
      expect(sent, ['a']);
      if (revoke) writer.close();
      gate.complete();
      if (revoke) {
        await expectLater(first, throwsA(isA<SocketException>()));
        await expectLater(second, throwsA(isA<SocketException>()));
        expect(sent, ['a']);
      } else {
        await Future.wait([first, second]);
        expect(sent, ['a', 'b']);
      }
      writer.close();
      expect(closed, 1);
    }
  });
  test('Unix writer closes on stalled or failed flush', () async {
    for (final stall in [true, false]) {
      var closed = 0;
      final writer = UnixFrameWriter(
        (_) => stall
            ? Completer<void>().future
            : Future.error(StateError('failed')),
        () => closed++,
        timeout: Duration.zero,
      );
      await expectLater(
        writer.send('x'),
        throwsA(stall ? isA<TimeoutException>() : isA<StateError>()),
      );
      expect(closed, 1);
      await expectLater(writer.send('y'), throwsA(isA<SocketException>()));
    }
  });
  test('lease recheck fences old executables even after busy retry', () {
    expect(UnixUpdates.needsRelaunch('1.0.0', '1.0.0', false), isFalse);
    expect(UnixUpdates.needsRelaunch('1.0.0', '1.0.1', false), isTrue);
    expect(UnixUpdates.needsRelaunch('1.0.0', '1.0.1', true), isTrue);
    expect(UnixUpdates.needsRelaunch('1.0.0', '1.0.0', true), isTrue);
  });
  test('Unix automatic restart restores the tray unless opened or explicitly exited', () {
    final intent = UnixRestartIntent();
    expect(intent.value, 'visible');
    intent.automatic = true;
    expect(intent.value, 'tray');
    intent.observe('trayOpen');
    expect(intent.value, 'visible');
    intent.observe('trayExit');
    intent.observe('activationRequested');
    expect(intent.value, 'quit');
    final lost = UnixRestartIntent()
      ..automatic = true
      ..observe('trayLost')
      ..seal()
      ..observe('trayExit');
    expect(lost.value, 'visible');
  });
  test(
    'Unix MCP frames split on LF, reject truncated and oversized messages',
    () async {
      expect(
        await unixFrames(
          Stream.fromIterable([
            Uint8List.fromList([97]),
            Uint8List.fromList([10, 98, 10]),
          ]),
        ).toList(),
        ['a', 'b'],
      );
      for (final bytes in [Uint8List(1), Uint8List(2097152)]) {
        await expectLater(
          unixFrames(Stream.value(bytes)).toList(),
          throwsFormatException,
        );
      }
    },
  );
  test(
    'Unix browser follows the same service origin and activation restrictions',
    () {
      final origin = Uri.parse('https://serverdeck.ru');
      expect(
        validatedServicePage(
          origin,
          origin.resolve('/activate?user_code=ABCDEFGHJK'),
        ),
        endsWith('ABCDEFGHJK'),
      );
      for (final path in [
        'https://other.invalid/account',
        '/account?secret=x',
        '/activate?user_code=abc',
      ]) {
        expect(
          () => validatedServicePage(origin, origin.resolve(path)),
          throwsFormatException,
        );
      }
    },
  );

  test(
    'receipt retry reloads an existing key and keeps the original ciphertext',
    () async {
      final original = UnixSecrets(Uint8List.fromList(List.filled(32, 3)));
      final plain = Uint8List.fromList(List.filled(32, 5));
      final cipher = await original.protect(plain, 'receipt-hmac.v1');
      original.dispose();
      final stale = Uint8List.fromList(List.filled(32, 1));
      final attempts = <bool>[];
      final secrets = UnixSecrets(
        stale,
        load: (create) async {
          attempts.add(create);
          return Uint8List.fromList(List.filled(32, 3));
        },
      );
      addTearDown(secrets.dispose);
      await expectLater(
        secrets.openReceipt(cipher),
        throwsA(isA<StoreFailure>()),
      );
      expect(stale, everyElement(0));
      await expectLater(
        secrets.protect(plain, 'key'),
        throwsA(isA<StoreFailure>()),
      );
      expect(await secrets.openReceipt(cipher), plain);
      expect(attempts, [false]);
    },
  );
  test('retry syncs the visible CURRENT before admission without replacing the store', () async {
    final root = await Directory.systemTemp.createTemp('desktop-publication-');
    addTearDown(() => root.delete(recursive: true));
    final data = '${root.path}/data';
    final id = newStoreId();
    await Directory('$data/staging-$id').create(recursive: true);
    var attempts = 0;
    final metadata = UnixMetadata(root.path, (path) {
      if (path == data && ++attempts <= 2)
        throw const StoreFailure('STORAGE_IO');
    });
    await expectLater(
      metadata.flushAtomic('data/publish/$id', StoreManifest(id).encode()),
      throwsA(isA<StoreFailure>()),
    );
    expect(metadata.finishPublication, throwsA(isA<StoreFailure>()));
    metadata.finishPublication();
    metadata.finishPublication();
    expect(attempts, 3);
    expect(
      StoreManifest.decode(await File('$data/CURRENT.json').readAsBytes())
          .storeId,
      id,
    );
  });
  test('only an absent data path can create a key, links and files fail before vault access', () async {
    final root = await Directory.systemTemp.createTemp('desktop-key-');
    addTearDown(() => root.delete(recursive: true));
    final calls = <bool>[];
    Future<Uint8List> provider(bool create) async {
      calls.add(create);
      return Uint8List(32);
    }

    final path = '${root.path}/data';
    await unixKeyForData(path, provider);
    await File(path).create();
    await expectLater(
      unixKeyForData(path, provider),
      throwsA(isA<StoreFailure>()),
    );
    await File(path).delete();
    await Directory(path).create();
    await unixKeyForData(path, provider);
    await expectLater(
      unixKeyForData(
        path,
        provider,
        inspect: (_) async => FileSystemEntityType.link,
      ),
      throwsA(isA<StoreFailure>()),
    );
    expect(calls, [true, false]);
  });
  for (final failure in [true, false]) {
    test(
      'exit closes only once, including after failed cleanup: $failure',
      () async {
        final platform = FakePlatform()..failExit = failure;
        final runtime = RuntimeCoordinator(
          platform: platform,
          store: FakeStore(),
          epoch: 'owner',
          capabilities: PlatformCapabilities.unixDesktop,
        );
        addTearDown(runtime.dispose);
        var closes = 0;
        final exit = UnixExit(runtime, () async {
          closes++;
        });
        await runtime.start();
        expect(
          await exit.didRequestAppExit(),
          failure ? AppExitResponse.cancel : AppExitResponse.exit,
        );
        expect(closes, 0);
        if (failure) {
          platform.failExit = false;
          await runtime.requestExit();
          expect(closes, 1);
        }
        expect(runtime.state, RuntimeState.terminated);
      },
    );
  }
  testWidgets(
    'Unix desktop registers the complete owner graph and opens settings',
    (tester) async {
      final secrets = UnixSecrets(Uint8List(32));
      final cli = FakeCodex();
      final f = FeatureRuntime.unixDesktop(
        codexCli: cli,
        secrets: secrets,
        keyPicker: _Picker(),
        ownerEpoch: FeatureRuntime.newId(),
        dataRoot: 'synthetic',
        repository: MemoryDomainRepository(),
        signer: ReceiptSigner(Uint8List(32)),
        isRunning: () => true,
        cryptoPath: '/synthetic/lib',
        context: const PlatformContext(
          epoch: 'owner',
          dataRoot: 'synthetic',
          runtimeRoot: '/',
          exePath: '/serverdeck-mcp',
          userSid: '1',
          logonSid: '1',
          release: '1.0.0',
        ),
        pipePort: _Ports(),
        updatePort: _Ports(),
      );
      addTearDown(secrets.dispose);

      f.configureSync(
        browser: _Ports(),
        availableStorageBytes: () async => 1000000000,
        monotonicMicros: () => 0,
      );
      var initialized = false;
      final init = f.initialize().whenComplete(() => initialized = true);
      for (var i = 0; i < 100 && !initialized; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(initialized, isTrue);
      await init;
      expect(f.mcpError, isNull);
      expect(f.consoleOwner, isNotNull);
      expect(f.monitoringOwner, isNotNull);
      expect(f.journalsOwner, isNotNull);
      expect(f.grantOwner, isNotNull);
      expect(f.commandOwner, isNotNull);
      expect(f.updateOwner, isNotNull);
      expect(f.sync, isNotNull);
      expect(f.capabilities.supportsTray, isTrue);
      final store = FakeStore();
      final runtime = RuntimeCoordinator(
        platform: FakePlatform(),
        store: store,
        epoch: 'owner',
        capabilities: f.capabilities,
      );
      await runtime.start();
      try {
        await tester.pumpWidget(
          ServerDeckApp(
            runtime: runtime,
            store: store,
            features: () => f,
            capabilities: f.capabilities,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Настройки приложения'));
        await tester.pumpAndSettle();
        expect(find.text('Обновления'), findsWidgets);
        for (final label in ['Аккаунт', 'Синхронизация', 'Устройства']) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('MCP'), findsOneWidget);
        expect(cli.reads, 1);
        expect(cli.adds, 0);
        await tester.tap(find.text('Терминал'));
        await tester.pumpAndSettle();
        expect(find.text('Добавить профиль'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        var done = false;
        final disposal = f.dispose().whenComplete(() => done = true);
        for (var i = 0; i < 20 && !done; i++) {
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump();
        }
        expect(done, isTrue);
        await disposal;
        await runtime.requestExit();
        runtime.dispose();
      }
    },
  );
  test('local protection binds purpose and authenticates before use', () async {
    final key = Uint8List.fromList(List.filled(32, 7));
    final secrets = UnixSecrets(key);
    final plain = Uint8List.fromList([1, 2, 3, 4, 5]);
    final a = await secrets.protect(plain, 'credential');
    final b = await secrets.protect(plain, 'credential');
    expect(a, isNot(orderedEquals(b)));
    expect(await secrets.unprotect(a, 'credential'), plain);
    await expectLater(
      secrets.unprotect(a, 'receipt'),
      throwsA(isA<StoreFailure>()),
    );
    a.last ^= 1;
    await expectLater(
      secrets.unprotect(a, 'credential'),
      throwsA(isA<StoreFailure>()),
    );
    secrets.dispose();
    expect(key, everyElement(0));
    await expectLater(
      secrets.protect(plain, 'credential'),
      throwsA(isA<StoreFailure>()),
    );
  });
  for (final abi in [Abi.linuxX64, Abi.macosArm64, Abi.macosX64]) {
    test('$abi resolves only the supplied Isar library', () async {
      final backend = IsarStoreBackend(
        currentAbi: () => abi,
        initializeCore: (libraries, download) async {
          expect(libraries, {abi: '/bundle/libisar'});
          expect(download, isFalse);
        },
      );
      await backend.initialize('/bundle/libisar');
      expect(() => backend.initialize(null), throwsA(isA<StoreFailure>()));
    });
  }
}
