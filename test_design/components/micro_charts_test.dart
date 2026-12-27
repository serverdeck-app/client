import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../support/component_cases.dart';

void main() {
  test('C22 custom upper bound preserves byte rates above 100 and zero', () {
    final samples = <DeckTrendSample>[
      (at: 1, value: 0, breakBefore: true),
      (at: 5001, value: 300000, breakBefore: false),
    ];
    expect(deckTrendSegments(samples, 5001, maximum: 300000).single, samples);
    expect(deckTrendSegments(samples, 5001).single, [samples.first]);
    expect(deckTrendSegments(samples, 5001, maximum: 0), isEmpty);
  });
  test('C22 segments keep isolated dots and honor time and source breaks', () {
    DeckTrendSample point(int at, {double? value = 50, bool split = false}) =>
        (at: at, value: value, breakBefore: split);
    final runs = deckTrendSegments([
      point(100000),
      point(100001),
      point(115001),
      point(130002),
      point(130003, split: true),
      point(130004, value: null),
      point(130005),
      point(130005),
      point(130004),
      point(130010, value: double.nan),
      point(130011),
      point(400000),
      point(400001),
    ], 400000);
    expect(runs.map((r) => r.map((v) => v.at)), [
      [100001, 115001],
      [130002],
      [130003],
      [130005],
      [130005],
      [130004],
      [130011],
      [400000],
    ]);
  });
  testWidgets('C21 share ring exposes distribution even with empty input', (
    tester,
  ) async {
    for (final n in [0, 1, 1000]) {
      await tester.pumpWidget(
        componentHarness(
          DeckShareRing(
            parts: [
              (count: n, color: Colors.green),
              (count: 0, color: Colors.grey),
            ],
            icon: Icons.power,
            label: 'Connected $n',
          ),
        ),
      );
      expect(find.bySemanticsLabel('Connected $n'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets(
    'C22 histogram represents zero and nonzero counts on the same scale',
    (tester) async {
      await tester.pumpWidget(
        componentHarness(
          const DeckCountBars(
            counts: [0, 1, 2],
            label: 'Errors 0, 1, 2',
            color: Colors.red,
          ),
        ),
      );
      final bars = tester.widgetList<FractionallySizedBox>(
        find.descendant(
          of: find.byType(DeckCountBars),
          matching: find.byType(FractionallySizedBox),
        ),
      );
      expect(bars.map((b) => b.heightFactor), [0.0, 0.5, 1.0]);
      expect(find.bySemanticsLabel('Errors 0, 1, 2'), findsOneWidget);
    },
  );
  testWidgets(
    'C22 trend keeps a live label for sparse and interrupted history',
    (tester) async {
      for (final samples in <List<DeckTrendSample>>[
        [],
        [(at: 400000, value: 0, breakBefore: true)],
        [
          (at: 100000, value: 50, breakBefore: true),
          (at: 355000, value: 25, breakBefore: false),
          (at: 370000, value: 0, breakBefore: false),
          (at: 385001, value: 100, breakBefore: false),
          (at: 390000, value: null, breakBefore: false),
          (at: 395000, value: double.nan, breakBefore: false),
          (at: 400000, value: 75, breakBefore: true),
        ],
      ]) {
        await tester.pumpWidget(
          componentHarness(
            DeckResourceTrend(
              samples: samples,
              endMs: 400000,
              observedMs: 400000,
              current: 75,
              label: 'CPU 75%',
              color: Colors.blue,
            ),
          ),
        );
        expect(find.byTooltip('CPU 75%'), findsOneWidget);
        expect(find.bySemanticsLabel('CPU 75%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
}
