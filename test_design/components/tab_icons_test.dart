import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

void main() {
  testWidgets('C16 vertical navigation preserves actions with long labels', (
    tester,
  ) async {
    int? requested;
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: SizedBox(
            width: 248,
            child: DeckTabs(
              vertical: true,
              labels: const [
                'Обновления',
                'MCP',
                'Терминал',
                'Аккаунт и синхронизация',
              ],
              icons: const [
                Icons.system_update_alt,
                Icons.hub_outlined,
                Icons.terminal,
                Icons.sync,
              ],
              selected: 1,
              onSelected: (index) => requested = index,
            ),
          ),
        ),
      ),
    );
    final tabs = find.byType(DeckButton);
    expect(tabs, findsNWidgets(4));
    for (var i = 1; i < 4; i++) {
      expect(
        tester.getTopLeft(tabs.at(i)).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(tabs.at(i - 1)).dy),
      );
    }
    expect(find.widgetWithText(FilledButton, 'MCP'), findsOneWidget);
    await tester.tap(find.text('Аккаунт и синхронизация'));
    await tester.pumpAndSettle();
    expect(requested, 3);
  });

  testWidgets('C16 icons retain labels, tooltips and selected action', (
    tester,
  ) async {
    int? requested;
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: DeckTabs(
            labels: const ['Обзор', 'Журнал'],
            icons: const [Icons.apps_outlined, Icons.description_outlined],
            selected: 0,
            onSelected: (value) => requested = value,
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.apps_outlined), findsOneWidget);
    expect(find.byIcon(Icons.description_outlined), findsOneWidget);
    expect(find.text('Обзор'), findsOneWidget);
    expect(find.byTooltip('Журнал'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Обзор'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Журнал'));
    await tester.pumpAndSettle();
    expect(requested, 1);
  });

  testWidgets('C16 disabled icon tabs retain description without dispatch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: const Scaffold(
          body: DeckTabs(
            labels: ['Обзор'],
            icons: [Icons.apps_outlined],
            selected: 0,
            onSelected: null,
          ),
        ),
      ),
    );
    expect(find.byTooltip('Обзор'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
}
