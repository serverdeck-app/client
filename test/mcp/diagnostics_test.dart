import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/settings_controller.dart';
import 'package:serverdeck/mcp/settings_view.dart';
import 'package:serverdeck/mcp/codex_plugin.dart';
import 'package:serverdeck/ui/deck_components.dart';

import 'codex_plugin_test.dart' show FakeCodex;

import 'dart:async';

import 'package:serverdeck/theme/brand_theme.dart';

import '../fixtures/feature_harness.dart';

import 'package:serverdeck/operations/models.dart';
import 'package:serverdeck/domain/models.dart';

void main() {
  testWidgets(
    'revoke distinguishes the plugin from an identically named client',
    (tester) async {
      final h = FeatureHarness();
      final ui = h.actors.ui;
      await h.grants.setEnabled(ui, true);
      final plugin = await h.grants.issueCodex(ui, confirmed: true);
      final manual = await h.grants.issue(ui, plugin.name, confirmed: true);
      final c = McpSettingsController(
        owner: h.grants,
        actor: ui,
        retryTransport: () async {},
        transportError: () => null,
        poll: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: McpSettingsView(controller: c)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Назначение · Плагин Codex'), findsOneWidget);
      expect(find.text('Назначение · Ручной клиент'), findsOneWidget);
      tester
          .widget<DeckButton>(
            find.widgetWithText(DeckButton, 'Отозвать доступ Codex'),
          )
          .onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Отозвать доступ плагина Codex?'), findsOneWidget);
      expect(
        find.textContaining('${plugin.name} · ${plugin.clientId}'),
        findsOneWidget,
      );
      await tester.tap(find.text('Отозвать').last);
      await tester.pumpAndSettle();
      final list = await h.grants.list(ui);
      expect(
        list.singleWhere((g) => g.clientId == plugin.clientId).revoked,
        isTrue,
      );
      expect(
        list.singleWhere((g) => g.clientId == manual.clientId).revoked,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      c.dispose();
      await h.dispose();
    },
  );
  testWidgets('plugin install requires no MCP access or second click', (
    tester,
  ) async {
    final h = FeatureHarness();
    final cli = FakeCodex()..wait = Completer();
    final plugin = CodexPlugin('data', cli: cli, publish: (_) async {});
    final c = McpSettingsController(
      owner: h.grants,
      actor: h.actors.ui,
      retryTransport: () async {},
      transportError: () => null,
      poll: false,
      codex: plugin,
    );
    final enabled = c.enabled;
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(body: McpSettingsView(controller: c)),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.widgetWithText(
      DeckButton,
      'Установить или обновить плагин Codex',
    );
    await tester.tap(button);
    await tester.pump();
    expect(tester.widget<DeckButton>(button).onPressed, isNull);
    cli.wait!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Плагин установлен.'), findsOneWidget);
    expect(find.textContaining('Установленная версия · 0.6.0'), findsOneWidget);
    expect(find.textContaining('Источник · ServerDeck'), findsOneWidget);
    cli.version = '0.5.0';
    cli.confirm = false;
    await tester.tap(find.text('Проверить обновления'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Последние сведения. Установленная версия · 0.5.0'),
      findsOneWidget,
    );
    cli.confirm = true;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Установленная версия · 0.6.0'), findsOneWidget);
    expect(c.enabled, enabled);
    expect(await h.grants.list(h.actors.ui), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
    c.dispose();
    await plugin.dispose();
    await h.dispose();
  });
  testWidgets(
    'MCP settings show local capacity, scope and sanitized failures',
    (tester) async {
      final h = FeatureHarness();
      final controller = McpSettingsController(
        owner: h.grants,
        actor: h.actors.ui,
        retryTransport: () async {},
        transportError: () => null,
        poll: false,
      );
      final grant = await h.grants.issue(h.actors.ui, 'Unit', confirmed: true);
      h.grants.diagnostics.reject(McpRejection.capacity);
      h.grants.diagnostics.record(
        (grant.clientId, 1),
        h.clock.now(),
        const McpFault('SSH_CHANNEL_LIMIT', 'open_channel'),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: McpSettingsView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Сессии MCP 0 из 16'), findsOneWidget);
      expect(find.textContaining('произвольные команды'), findsOneWidget);
      expect(find.textContaining('читать и менять файлы'), findsOneWidget);
      expect(find.textContaining('журналы и историю метрик'), findsOneWidget);
      expect(find.textContaining('MCP_SESSION_LIMIT'), findsOneWidget);
      expect(find.textContaining('SSH_CHANNEL_LIMIT'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await h.dispose();
    },
  );
  test(
    'diagnostics isolate client and grant, cap and forget without payloads',
    () {
      final log = McpDiagnostics();
      const key = ('first', 1);
      for (var i = 0; i < 105; i++) {
        log.record(
          key,
          i,
          const McpFault(
            'SSH_CHANNEL_OPEN_FAILED',
            'open_channel',
            known: false,
          ),
        );
      }
      expect(log.recent(key, 100), hasLength(100));
      expect(log.recent(key, 1).single, {
        'at': '1970-01-01T00:00:00.104Z',
        'code': 'SSH_CHANNEL_OPEN_FAILED',
        'stage': 'open_channel',
        'reason': 'UNKNOWN',
      });
      expect(log.recent(('first', 2), 20), isEmpty);
      expect(log.recent(('second', 1), 20), isEmpty);
      log.reject(McpRejection.capacity);
      expect(log.rejections, {'MCP_SESSION_LIMIT': 1});
      expect(log.recent(key, 1).single['code'], 'SSH_CHANNEL_OPEN_FAILED');
      log.forget('first');
      expect(log.recent(key, 20), isEmpty);
    },
  );

  test('retry is limited to temporary read overload, mutations reconcile', () {
    final busy = const OperationFailure(
      FailureCode.resourceExhausted,
      retryable: true,
    ).toJson();
    expect(McpFault.enrich('profiles.list', busy)['retryAfterMs'], 5000);
    final write = McpFault.enrich('console.write', busy);
    expect(write['retryable'], isFalse);
    expect(write['suggestedAction'], 'reconcile');
    expect(write.containsKey('retryAfterMs'), isFalse);
    final ambiguous = McpFault.enrich(
      'connections.get',
      const OperationFailure(
        FailureCode.networkError,
        retryable: true,
      ).toJson(),
    );
    expect(ambiguous['reason'], 'UNKNOWN');
    expect(ambiguous['retryable'], isFalse);
    expect(ambiguous.containsKey('retryAfterMs'), isFalse);
  });
}
