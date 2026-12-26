import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/runtime/owned_settings_route.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/sync/privacy_policy_link.dart';
import 'package:serverdeck/sync/privacy_settings.dart';
import 'package:serverdeck/sync/sync_wire.dart';

import '../fixtures/sync_lifecycle.dart';
import 'transport_test.dart' as wire;

void main() {
  late LifecycleHarness h;
  setUp(() async {
    h = LifecycleHarness();
    await h.setup();
    await h.lifecycle.disconnect(await h.lifecycle.preview());
  });
  tearDown(() => h.dispose());

  testWidgets(
    'retiring Android settings dismisses private account consent without erasing',
    (tester) async {
      final session = OwnedSettingsRoute();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => session.show(
                  context,
                  fullscreen: true,
                  child: PrivacySettings(owner: h.owner),
                  onChanged: () {},
                ),
                child: const Text('Settings'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        final button = find.text(label).last;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tap('Settings');
      expect(find.text('Получить код удаления'), findsNothing);
      await tap('Перейти к удалению аккаунта');
      await tap('Получить код удаления');
      await tap('Открыть сервис');
      final account = wire.id(1);
      await tester.enterText(
        find.byType(TextField).last,
        '$account.${wire.token(1)}',
      );
      await tap('Удалить аккаунт ServerDeck');
      expect(find.textContaining('Аккаунт $account'), findsOneWidget);
      session.retire();
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(PrivacySettings), findsNothing);
      expect(find.textContaining(account), findsNothing);
      expect(find.text('Удалить аккаунт'), findsNothing);
      expect(h.count('/v1/account/delete'), 0);
    },
  );

  testWidgets(
    'policy before login, browser failure and explicit retry on chosen origin',
    (tester) async {
      for (final origin in ['https://serverdeck.ru', 'https://private.test']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: BrandTheme.dark,
            home: Scaffold(
              body: PrivacyPolicyLink(owner: h.owner, origin: origin),
            ),
          ),
        );
        h.browser.onOpen = () => throw StateError('synthetic');
        await tester.tap(find.text('Политика конфиденциальности'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Не удалось открыть политику'),
          findsOneWidget,
        );
        h.browser.onOpen = null;
        await tester.tap(find.text('Политика конфиденциальности'));
        await tester.pumpAndSettle();
        expect(h.browser.pages.last, (
          Uri.parse(origin),
          Uri.parse('$origin/privacy'),
        ));
        expect(
          find.textContaining('Не удалось открыть политику'),
          findsNothing,
        );
      }
      expect(h.count('/v1/device-authorizations'), 0);
    },
  );

  testWidgets('unbound origin change clears code, cancel does not delete', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(body: PrivacySettings(owner: h.owner)),
      ),
    );
    await tester.tap(find.text('Перейти к удалению аккаунта'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Получить код удаления'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Открыть сервис'));
    await tester.pumpAndSettle();
    expect(h.browser.pages.last.$2.path, '/account/delete');
    final fields = find.byType(TextField);
    final code = '${wire.id(1)}.${wire.token(1)}';
    await tester.enterText(fields.last, code);
    final remove = find.widgetWithText(
      OutlinedButton,
      'Удалить аккаунт ServerDeck',
    );
    final action = remove.evaluate().isNotEmpty
        ? remove
        : find.text('Удалить аккаунт ServerDeck').last;
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.text('Удалить аккаунт'), findsOneWidget);
    expect(find.textContaining('VK ID сохранятся'), findsOneWidget);
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(h.count('/v1/account/delete'), 0);
    await tester.enterText(fields.first, 'https://other.test');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.last).controller!.text, isEmpty);
    expect(h.count('/v1/account/delete'), 0);
  });

  testWidgets(
    'a new VK confirmation for B cannot resolve a timed-out deletion of A',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: PrivacySettings(owner: h.owner)),
        ),
      );
      Future<void> tap(String label) async {
        final button = find.text(label).last;
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      Future<void> confirmIdentity(String account) async {
        await tap('Получить код удаления');
        await tap('Открыть сервис');
        await tester.enterText(
          find.byType(TextField).last,
          '$account.${wire.token(2)}',
        );
      }

      await tap('Перейти к удалению аккаунта');
      final a = wire.id(1);
      await confirmIdentity(a);
      h.handler = (_) async =>
          throw const OperationFailure(FailureCode.timeout);
      await tap('Удалить аккаунт ServerDeck');
      await tap('Удалить аккаунт');
      expect(h.count('/v1/account/delete'), 1);
      expect(
        find.textContaining('Результат удаления неизвестен'),
        findsOneWidget,
      );
      await confirmIdentity(wire.id(2));
      await tap('Удалить аккаунт ServerDeck');
      expect(h.count('/v1/account/delete'), 1);
      expect(
        find.textContaining(
          'Результат удаления аккаунта $a остаётся неизвестным',
        ),
        findsOneWidget,
      );
    },
  );
  test('deletion code requires exact uuid and canonical 32-byte secret', () {
    for (final value in ['', '${wire.id(1)}.x', '${wire.id(1)}.${'_' * 43}']) {
      expect(() => AccountDeletionProof.parse(value), throwsA(anything));
    }
  });
}
