import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse;

import 'package:serverdeck/preview.dart' show PreviewExit;
import 'package:serverdeck/runtime/runtime_coordinator.dart';

import 'fakes.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:serverdeck/app.dart';
import 'package:serverdeck/domain/mutation_receipts.dart';
import 'package:serverdeck/runtime/feature_runtime.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/unix_preview.dart';
import 'package:serverdeck/storage/store_manifest.dart';
import 'package:serverdeck/storage/workspace_store.dart';

import '../fixtures/domain_repository.dart';

class _Picker implements PlatformKeyPickerPort {
  @override
  Future<Uint8List?> pickPrivateKey() async => null;
}

void main() {
  test(
    'receipt retry reloads an existing key and keeps the original ciphertext',
    () async {
      final original = PreviewSecrets(Uint8List.fromList(List.filled(32, 3)));
      final plain = Uint8List.fromList(List.filled(32, 5));
      final cipher = await original.protect(plain, 'receipt-hmac.v1');
      original.dispose();
      final stale = Uint8List.fromList(List.filled(32, 1));
      final attempts = <bool>[];
      final secrets = PreviewSecrets(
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
    final metadata = PreviewMetadata(root.path, (path) {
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
    await previewKeyForData(path, provider);
    await File(path).create();
    await expectLater(
      previewKeyForData(path, provider),
      throwsA(isA<StoreFailure>()),
    );
    await File(path).delete();
    await Directory(path).create();
    await previewKeyForData(path, provider);
    await expectLater(
      previewKeyForData(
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
          capabilities: PlatformCapabilities.unixPreview,
        );
        addTearDown(runtime.dispose);
        var closes = 0;
        final exit = PreviewExit(runtime, () async {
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
  testWidgets('preview opens terminal settings without Windows services', (
    tester,
  ) async {
    final secrets = PreviewSecrets(Uint8List(32));
    final f = FeatureRuntime.unixPreview(
      secrets: secrets,
      keyPicker: _Picker(),
      ownerEpoch: FeatureRuntime.newId(),
      dataRoot: 'synthetic',
      repository: MemoryDomainRepository(),
      signer: ReceiptSigner(Uint8List(32)),
      isRunning: () => true,
      cryptoPath: '/synthetic/lib',
    );
    addTearDown(secrets.dispose);

    final starting = f.initialize();
    await tester.pump();
    await starting;
    expect(f.consoleOwner, isNotNull);
    expect(f.monitoringOwner, isNotNull);
    expect(f.journalsOwner, isNotNull);
    expect(f.grantOwner, isNull);
    expect(f.commandOwner, isNull);
    expect(f.updateOwner, isNull);
    expect(f.sync, isNull);
    expect(f.capabilities.supportsTray, isFalse);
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
      expect(find.text('Терминал'), findsOneWidget);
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
  });
  test('local protection binds purpose and authenticates before use', () async {
    final key = Uint8List.fromList(List.filled(32, 7));
    final secrets = PreviewSecrets(key);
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
