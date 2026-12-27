import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/sync/account_view.dart';
import 'package:serverdeck/sync/sync_http.dart';
import 'package:serverdeck/sync/sync_recovery.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import 'device_auth_test.dart' as auth;
import 'recovery_test.dart' as recovery;
import 'transport_test.dart' as wire;

Future<auth.Harness> signedIn(WidgetTester tester) async {
  // Fixed monotonic clock; these functional form tests do not assess expiry.
  final h = auth.Harness(FakeAsync());
  final login = h.owner.beginLogin(
    origin: wire.origin,
    platform: 'windows',
    name: 'Desktop',
  );
  await tester.pump();
  await login;
  await tester.pump(const Duration(seconds: 5));
  await tester.pump();
  return h;
}

Future<void> show(WidgetTester tester, auth.Harness h) => tester.pumpWidget(
  MaterialApp(
    theme: BrandTheme.dark,
    home: Scaffold(
      body: SingleChildScrollView(
        child: SyncRecoveryView(owner: h.owner.vault),
      ),
    ),
  ),
);
Future<void> finish(WidgetTester tester, auth.Harness h) async {
  await tester.pumpWidget(const SizedBox.shrink());
  h.owner.dispose();
  await tester.pumpAndSettle();
}

Finder get input => find.byKey(const ValueKey('vault-key-input'));
void main() {
  testWidgets('empty vault creates a protected key without any code dialog', (
    tester,
  ) async {
    final h = await signedIn(tester);
    await show(tester, h);
    await tester.tap(find.text('Проверить хранилище'));
    await tester.pumpAndSettle();
    expect(h.owner.vault.view.phase, SyncVaultPhase.ready);
    expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNotNull);
    expect(find.textContaining('SD1-'), findsNothing);
    expect(find.text('Передать ключ'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(h.count('/v1/vault/uploads'), 0);
    await finish(tester, h);
  });
  testWidgets(
    'unlock field obscures recovery input; invalid code retains saved data',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final h = await signedIn(tester);
      recovery.serveRoot(
        h,
        recovery.encryptedRoot(h.repository.capture().identity),
      );
      await show(tester, h);
      await tester.tap(find.text('Проверить хранилище'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ввести ключ'));
      await tester.pumpAndSettle();
      expect(tester.widget<DeckTextField>(input).secret, isTrue);
      await tester.enterText(input, 'synthetic invalid recovery sentinel');
      await tester.pump();
      await tester.tap(find.text('Разблокировать'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ключ хранилища не подходит. Скопируйте строку целиком.'),
        findsWidgets,
      );
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      await tester.enterText(
        input,
        SyncRecoveryCodec.encode(recovery.recoveryKey()),
      );
      await tester.pump();
      await tester.tap(find.text('Разблокировать'));
      await tester.pumpAndSettle();
      expect(h.owner.vault.view.phase, SyncVaultPhase.ready);
      expect(find.byKey(const ValueKey('vault-key-input')), findsNothing);
      expect(h.count('/v1/vault/uploads'), 0);
      await finish(tester, h);
    },
  );

  testWidgets(
    'closing section during a pending head read cancels initialization',
    (tester) async {
      final h = await signedIn(tester);
      final pending = Completer<SyncHttpResponse>();
      h.handler = (request) async =>
          request.uri.path == '/v1/vault/head' ? pending.future : null;
      await show(tester, h);
      await tester.tap(find.text('Проверить хранилище'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(h.owner.vault.view.phase, SyncVaultPhase.unavailable);
      pending.complete(
        wire.jsonResponse({
          'vault_id': wire.id(3),
          'revision': 0,
          'manifest': null,
        }),
      );
      await tester.pumpAndSettle();
      expect(h.owner.vault.view.phase, SyncVaultPhase.unavailable);
      expect(h.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      h.owner.dispose();
      await tester.pump();
    },
  );

  testWidgets(
    'owner replacement leaves the first key protected without affecting new owner',
    (tester) async {
      final first = await signedIn(tester), second = await signedIn(tester);
      await show(tester, first);
      await tester.tap(find.text('Проверить хранилище'));
      await tester.pumpAndSettle();
      await show(tester, second);
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
      expect(first.domain.state.syncSecrets.protectedVaultRootKey, isNotNull);
      expect(second.domain.state.syncSecrets.protectedVaultRootKey, isNull);
      first.owner.dispose();
      await finish(tester, second);
    },
  );
}
