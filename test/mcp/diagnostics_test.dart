import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/settings_controller.dart';
import 'package:serverdeck/mcp/settings_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';

import '../fixtures/feature_harness.dart';

import 'package:serverdeck/operations/models.dart';
import 'package:serverdeck/domain/models.dart';

void main() {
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
