import 'package:flutter/material.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/mcp/settings_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/settings_controller.dart';

import '../fixtures/feature_harness.dart';

void main() {
  testWidgets(
    'MCP grant names recipient, scope, expiry and revoke before consent',
    (tester) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showDialog<String>(
                    context: context,
                    builder: (_) => const McpGrantDialog(),
                  );
                },
                child: const Text('Выдать доступ'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Выдать доступ'));
      await tester.pumpAndSettle();
      expect(find.text('Имя не указано'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '  Demo  ');
      await tester.pumpAndSettle();
      expect(find.text('Demo'), findsOneWidget);
      for (final term in [
        '90 дней',
        'MCP → Отозвать',
        'подтверждать ключи',
        'управления вводом',
        'нескольких серверах',
        'перезапускать службы',
        'Закрытие чата',
      ]) {
        expect(find.textContaining(term), findsWidgets);
      }
      await tester.ensureVisible(find.text('Отмена'));
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(find.text('Разрешить доступ MCP'), findsNothing);
      expect(result, isNull);
      await tester.tap(find.text('Выдать доступ'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Demo');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Разрешить доступ'));
      await tester.tap(find.text('Разрешить доступ'));
      await tester.pumpAndSettle();
      expect(result, 'Demo');
    },
  );
  test(
    'disposed settings controller cannot dispatch delayed UI actions',
    () async {
      final h = FeatureHarness();
      var retries = 0;
      final c = McpSettingsController(
        owner: h.grants,
        actor: h.actors.ui,
        retryTransport: () async {
          retries++;
        },
        transportError: () => null,
        poll: false,
      );
      c.dispose();
      await c.refresh();
      await c.issue('Retired client', confirmed: true);
      await c.setEnabled(true);
      await c.retryMcp();
      expect(h.repository.state.grants, isEmpty);
      expect(h.transport.enabled, isFalse);
      expect(retries, 0);
      await h.dispose();
    },
  );
  test('settings require consent, produce token-free config and drive durable revoke', () async {
    final h = FeatureHarness();
    var retries = 0;
    final c = McpSettingsController(
      owner: h.grants,
      actor: h.actors.ui,
      retryTransport: () async {
        retries++;
      },
      transportError: () => null,
      poll: false,
    );
    try {
      await c.issue('Client', confirmed: false);
      expect(c.error, isNotNull);
      expect(c.grants, isEmpty);
      await c.issue('Client', confirmed: true);
      expect(c.error, isNull);
      expect(c.grants.length, 1);
      expect(c.configuration, isNotNull);
      final id = c.grants.single.clientId;
      expect(c.configuration!.args, ['--mcp-stdio', '--client', id]);
      await c.setEnabled(true);
      expect(c.enabled, isTrue);
      expect(h.transport.enabled, isTrue);
      await c.rotate(id, confirmed: true);
      expect(c.grants.single.version, 2);
      await c.revoke(id, confirmed: true);
      expect(c.grants.single.revoked, isTrue);
      expect(c.configuration, isNull);
      await c.retryMcp();
      expect(retries, 1);
    } finally {
      c.dispose();
      await h.dispose();
    }
  });
  test('failed export is recoverable without issuing another grant', () async {
    final h = FeatureHarness();
    final c = McpSettingsController(
      owner: h.grants,
      actor: h.actors.ui,
      retryTransport: () async {},
      transportError: () => null,
      poll: false,
    );
    try {
      h.transport.failWrite = true;
      await c.issue('Client', confirmed: true);
      expect(c.error, isNotNull);
      expect(c.grants.single.exportPending, isTrue);
      final id = c.grants.single.clientId;
      h.transport.failWrite = false;
      await c.retry(id);
      expect(c.grants.single.exportPending, isFalse);
      expect(c.grants.single.clientId, id);
      expect(c.grants.single.version, 1);
    } finally {
      c.dispose();
      await h.dispose();
    }
  });
}
