import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/shell/foundation_shell.dart';

import '../support/component_cases.dart';

void main() {
  testWidgets('C17 offers drawer only on a ready single-pane root', (
    tester,
  ) async {
    for (final single in [true, false]) {
      for (final state in ReadinessState.values) {
        await tester.pumpWidget(
          componentHarness(
            SizedBox(
              height: 500,
              child: FoundationShell(
                singlePane: single,
                state: state,
                sidebar: const Text('Nav'),
                child: const Text('Root'),
                navigationDrawer: const Drawer(child: Text('Private menu')),
              ),
            ),
          ),
        );
        final shell = find.descendant(
          of: find.byType(FoundationShell),
          matching: find.byType(Scaffold),
        );
        final scaffold = tester.state<ScaffoldState>(shell);
        expect(scaffold.hasDrawer, single && state == ReadinessState.ready);
        scaffold.openDrawer();
        await tester.pumpAndSettle();
        expect(
          find.text('Private menu'),
          single && state == ReadinessState.ready
              ? findsOneWidget
              : findsNothing,
        );
        scaffold.closeDrawer();
        await tester.pumpAndSettle();
      }
    }
  });
  testWidgets('C17 single pane mounts one page and guards unavailable slots', (
    tester,
  ) async {
    for (final state in ReadinessState.values) {
      await tester.pumpWidget(
        componentHarness(
          SizedBox(
            height: 500,
            child: FoundationShell(
              singlePane: true,
              state: state,
              sidebar: const Text('Inactive'),
              child: const Text('Page'),
              status: const Text('Recovery'),
            ),
          ),
        ),
      );
      expect(find.text('Inactive'), findsNothing);
      expect(
        find.text('Page'),
        state == ReadinessState.ready ? findsOneWidget : findsNothing,
      );
      expect(
        find.text('Recovery'),
        state == ReadinessState.ready ? findsNothing : findsOneWidget,
      );
    }
  });
  testWidgets('C17 unavailable suppresses both private content slots', (
    tester,
  ) async {
    await tester.pumpWidget(
      componentHarness(
        const SizedBox(
          height: 500,
          child: FoundationShell(
            state: ReadinessState.unavailable,
            sidebar: Text('Private navigation'),
            child: Text('Private body'),
            status: Text('Unavailable owner'),
          ),
        ),
      ),
    );
    expect(find.text('Private navigation'), findsNothing);
    expect(find.text('Private body'), findsNothing);
    expect(find.text('Unavailable owner'), findsOneWidget);
  });
  testWidgets('C17 renders synthetic owner status and fallback content', (
    tester,
  ) async {
    await tester.pumpWidget(
      componentHarness(
        const SizedBox(
          height: 500,
          child: FoundationShell(
            state: ReadinessState.ready,
            sidebar: Text('Synthetic servers'),
            status: Text('Owner status'),
            child: Text('Owner fallback'),
          ),
        ),
      ),
    );
    expect(find.text('Owner status'), findsOneWidget);
    expect(find.text('Owner fallback'), findsOneWidget);
    expect(find.text('Пример готов'), findsNothing);
  });
}
