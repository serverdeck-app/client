import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:serverdeck/sync/account_view.dart';
import 'package:serverdeck/sync/sync_key_transfer.dart';
import 'package:serverdeck/sync/sync_recovery.dart';
import 'package:serverdeck/theme/brand_theme.dart';

import '../fixtures/qr_camera.dart';
import 'device_auth_test.dart' as auth;
import 'recovery_actions_test.dart' as actions;
import 'recovery_test.dart' as recovery;

Future<auth.Harness> prepare(
  WidgetTester tester, {
  bool unlocked = false,
  String platform = 'windows',
  FakeQrCamera? camera,
}) async {
  final h = await actions.signedIn(tester);
  recovery.serveRoot(
    h,
    recovery.encryptedRoot(h.repository.capture().identity),
  );
  final operation = unlocked
      ? h.owner.vault.unlock(SyncRecoveryCodec.encode(recovery.recoveryKey()))
      : h.owner.vault.inspect();
  await tester.pumpAndSettle();
  await operation;
  await tester.pumpWidget(
    MaterialApp(
      theme: BrandTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SyncRecoveryView(
            owner: h.owner.vault,
            platform: platform,
            createCameraDriver: camera == null ? null : () => camera,
          ),
        ),
      ),
    ),
  );
  return h;
}

String qr(auth.Harness h) {
  final transfer = SyncKeyTransfer.fromKey(
    h.repository.capture().identity,
    recovery.recoveryKey(),
  );
  try {
    return transfer.payload;
  } finally {
    transfer.dispose();
  }
}

void main() {
  for (final platform in ['android', 'windows']) {
    testWidgets('$platform explains automatic download before unlocking', (
      tester,
    ) async {
      final h = await prepare(tester, platform: platform);
      expect(find.textContaining('загрузятся автоматически'), findsOneWidget);
      expect(find.textContaining('подтвердить отдельно'), findsNothing);
      await actions.finish(tester, h);
    });
    testWidgets(
      '$platform displays matching QR and text and only copies on request',
      (tester) async {
        final h = await prepare(tester, platform: platform, unlocked: true);
        String? copied;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData')
            copied = (call.arguments as Map)['text'] as String;
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(find.text('Передать ключ'));
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsOneWidget);
        final key = SyncRecoveryCodec.encode(recovery.recoveryKey());
        expect(find.text(key), findsOneWidget);
        expect(copied, isNull);
        final button = find.text('Копировать ключ');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(copied, key);
        await tester.pump(const Duration(seconds: 60));
        await tester.pumpAndSettle();
        expect(find.text(key), findsNothing);
        await actions.finish(tester, h);
      },
    );
  }

  for (final scan in [false, true]) {
    testWidgets('Back retires pending protection before disposal, scan=$scan', (
      tester,
    ) async {
      final camera = FakeQrCamera();
      final h = await prepare(
        tester,
        platform: scan ? 'android' : 'windows',
        camera: camera,
      );
      await tester.tap(find.text(scan ? 'Сканировать QR' : 'Ввести ключ'));
      await tester.pumpAndSettle();
      if (scan) {
        camera.send(qr(h));
      } else {
        await tester.enterText(
          find.byKey(const ValueKey('vault-key-input')),
          SyncRecoveryCodec.encode(recovery.recoveryKey()),
        );
      }
      await tester.pumpAndSettle();
      final gate = Completer<void>();
      h.secrets.protecting = gate;
      final inputs = h.secrets.inputs.length;
      await tester.tap(find.text('Разблокировать'));
      await tester.pump();
      expect(h.secrets.inputs.length, greaterThan(inputs));
      expect(h.owner.vault.view.phase, SyncVaultPhase.unlocking);
      await tester.binding.handlePopRoute();
      expect(h.owner.vault.view.phase, SyncVaultPhase.unavailable);
      gate.complete();
      await tester.pump();
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      await tester.pumpAndSettle();
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      await actions.finish(tester, h);
    });
  }

  for (final resumeBeforeReply in [false, true]) {
    testWidgets(
      'Windows late QR preparation is retired after focus loss; resume=$resumeBeforeReply',
      (tester) async {
        final h = await prepare(tester, unlocked: true);
        final reply = Completer<void>(), original = h.handler!;
        h.handler = (request) async {
          await reply.future;
          return original(request);
        };
        await tester.tap(find.text('Передать ключ'));
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        if (resumeBeforeReply)
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        reply.complete();
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsNothing);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        h.handler = original;
        await tester.tap(find.text('Передать ключ'));
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsOneWidget);
        await tester.ensureVisible(find.text('Скрыть ключ'));
        await tester.tap(find.text('Скрыть ключ'));
        await tester.pumpAndSettle();
        await actions.finish(tester, h);
      },
    );
  }
  setUp(
    () => TestWidgetsFlutterBinding.ensureInitialized()
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed),
  );
  for (final unknown in [false, true]) {
    testWidgets(
      'Windows transfer (unknown: $unknown) explains refusal and needs a fresh click',
      (tester) async {
        final h = await prepare(tester, unlocked: true);
        final calls = h.http.requests.length;
        if (unknown) {
          tester.binding.resetInternalState();
        } else {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
        }
        await tester.tap(find.text('Передать ключ'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Активируйте окно ServerDeck'),
          findsOneWidget,
        );
        expect(h.http.requests.length, calls);
        expect(find.byType(QrImageView), findsNothing);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(h.http.requests.length, calls);
        expect(find.byType(QrImageView), findsNothing);
        await tester.tap(find.text('Передать ключ'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Активируйте окно ServerDeck'),
          findsNothing,
        );
        expect(find.byType(QrImageView), findsOneWidget);
        await tester.ensureVisible(find.text('Скрыть ключ'));
        await tester.tap(find.text('Скрыть ключ'));
        await tester.pumpAndSettle();
        await actions.finish(tester, h);
      },
    );
  }
  testWidgets('Windows explicit QR hides after60s without locking the vault', (
    tester,
  ) async {
    final h = await prepare(tester, unlocked: true);
    expect(find.byType(QrImageView), findsNothing);
    await tester.tap(find.text('Передать ключ'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('SDQR1:'), findsNothing);
    expect(find.textContaining('сохранённая копия'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    expect(h.owner.vault.view.phase, SyncVaultPhase.ready);
    await actions.finish(tester, h);
  });
  testWidgets('Windows hides secret QR immediately on focus loss', (
    tester,
  ) async {
    final h = await prepare(tester, unlocked: true);
    await tester.tap(find.text('Передать ключ'));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    await actions.finish(tester, h);
  });
  testWidgets(
    'Android decodes privately, stops camera and requires explicit unlock',
    (tester) async {
      final camera = FakeQrCamera();
      final h = await prepare(tester, platform: 'android', camera: camera);
      expect(find.text('Передать ключ'), findsNothing);
      await tester.tap(find.text('Сканировать QR'));
      await tester.pumpAndSettle();
      final payload = qr(h);
      camera.send(payload);
      camera.send(payload);
      await tester.pumpAndSettle();
      expect(camera.disposals, 1);
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      expect(find.textContaining('QR проверен'), findsOneWidget);
      expect(find.textContaining('SDQR1:'), findsNothing);
      await tester.tap(find.text('Разблокировать'));
      await tester.pumpAndSettle();
      expect(h.owner.vault.view.phase, SyncVaultPhase.ready);
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNotNull);
      expect(h.count('/v1/vault/uploads'), 0);
      await actions.finish(tester, h);
    },
  );
  testWidgets('invalid input and cancellation never persist a scanned key', (
    tester,
  ) async {
    final camera = FakeQrCamera();
    final h = await prepare(tester, platform: 'android', camera: camera);
    await tester.tap(find.text('Сканировать QR'));
    await tester.pumpAndSettle();
    camera.send('synthetic secret invalid');
    await tester.pumpAndSettle();
    expect(find.textContaining('QR не подходит'), findsOneWidget);
    expect(find.textContaining('synthetic secret'), findsNothing);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
    await actions.finish(tester, h);
  });
  testWidgets(
    'scan cancellation and manual fallback keep manual recovery available',
    (tester) async {
      final camera = FakeQrCamera()..failStart = true;
      final h = await prepare(tester, platform: 'android', camera: camera);
      await tester.tap(find.text('Сканировать QR'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ввести вручную'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vault-key-input')), findsOneWidget);
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      await actions.finish(tester, h);
    },
  );
  testWidgets('candidate is retired by pause and cannot unlock afterward', (
    tester,
  ) async {
    final camera = FakeQrCamera();
    final h = await prepare(tester, platform: 'android', camera: camera);
    await tester.tap(find.text('Сканировать QR'));
    await tester.pumpAndSettle();
    camera.send(qr(h));
    await tester.pumpAndSettle();
    h.owner.pause();
    await tester.pumpAndSettle();
    expect(find.text('Разблокировать'), findsNothing);
    expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
    await actions.finish(tester, h);
  });
  testWidgets('scan dialog has a total120s lifetime', (tester) async {
    final camera = FakeQrCamera();
    final h = await prepare(tester, platform: 'android', camera: camera);
    await tester.tap(find.text('Сканировать QR'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 120));
    await tester.pumpAndSettle();
    expect(find.text('Сканировать ключ хранилища'), findsNothing);
    expect(camera.disposals, 1);
    await actions.finish(tester, h);
  });
}
