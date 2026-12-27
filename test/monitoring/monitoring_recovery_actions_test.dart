import 'package:flutter/material.dart' show Dialog;

import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/ui/deck_components.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/monitoring/linux_metrics.dart';
import 'package:serverdeck/monitoring/monitoring_models.dart';

import '../fixtures/monitoring_widgets.dart';
import '../fixtures/monitoring_harness.dart';

void main() {
  testWidgets(
    'open overview chart expires on a paused owner without notifications',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      await w.mount(tester);
      w.h.owner.setActive(false);
      await tester.pumpAndSettle();
      final action = find.byTooltip(
        'Графики · ${w.h.operations.items.first.displayName}',
      );
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      DeckHistory chart() =>
          tester.widget<DeckHistory>(find.byType(DeckHistory));
      expect(chart().points, isNotEmpty);
      const window = Duration(minutes: 5);
      w.h.clock.advance(window);
      await tester.pump(window);
      expect(chart().points, isEmpty);
      await w.finish(tester);
    },
  );
  testWidgets(
    'overview opens monitoring from a fresh value without connecting',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      w.h.port.samples[mid(1)] = Queue.of([
        const LinuxSample(memoryPercent: 95, diskPercent: 20),
      ]);
      await w.mount(tester);
      final trend = tester
          .widgetList<DeckResourceTrend>(find.byType(DeckResourceTrend))
          .singleWhere((v) => v.label.startsWith('RAM'));
      expect(trend.samples.last.value, 95);
      expect(trend.current, 95);
      expect(find.byTooltip('Требуют внимания: 1 из 1'), findsOneWidget);
      expect(find.byTooltip('Онлайн: 1 из 1'), findsOneWidget);
      final memory = find.byTooltip(RegExp('RAM · 95,0 %'));
      await tester.ensureVisible(memory);
      await tester.tap(memory);
      await tester.pumpAndSettle();
      expect(w.controller.selected, mid(1));
      expect(find.text('История ресурсов'), findsOneWidget);
      expect(w.operations.manualConnects, 0);
      await w.finish(tester);
    },
  );
  testWidgets('overview removes stale readings and critical state', (
    tester,
  ) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    w.h.add(1, connected: true);
    w.h.port.samples[mid(1)] = Queue.of([
      const LinuxSample(memoryPercent: 95, diskPercent: 20),
    ]);
    await w.mount(tester);
    expect(find.byTooltip(RegExp('RAM · 95,0 %')), findsOneWidget);
    w.h.port.holdCollections = true;
    await w.tick(tester, 15);
    await tester.pump();
    expect(find.byTooltip(RegExp('RAM · 95,0 %')), findsNothing);
    expect(find.text('Нет свежих данных'), findsOneWidget);
    await w.finish(tester);
  });
  testWidgets(
    'startup automatically admits monitoring without a recovery notice',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1);
      await w.mount(tester);
      expect(w.h.port.admitted, [mid(1)]);
      expect(find.text('Начать мониторинг'), findsNothing);
    },
  );
  testWidgets('stale high values never advertise current critical severity', (
    tester,
  ) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    w.h.add(1, connected: true);
    w.h.port.samples[mid(1)] = Queue.of([
      const LinuxSample(memoryPercent: 95, diskPercent: 20),
    ]);
    await w.mount(tester);
    await w.openDetails(tester);
    expect(find.byTooltip('Порог достигнут'), findsOneWidget);
    w.h.port.holdCollections = true;
    await w.tick(tester, 15);
    await tester.pump();
    expect(find.text('95,0 %'), findsOneWidget);
    expect(find.byTooltip('Порог достигнут'), findsNothing);
    expect(find.byTooltip(RegExp('Устарело')), findsWidgets);
    await w.finish(tester);
  });
  testWidgets(
    'partial invalid data retains old value with safe reason and next action',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      await w.mount(tester);
      w.h.port.samples[mid(1)] = Queue.of([
        LinuxSample(
          cpu: CpuCounters([20, 0, 0, 180, 0, 0, 0, 0]),
          memoryReason: MonitoringReason.invalidResponse,
          diskPercent: 65,
        ),
      ]);
      await w.tick(tester, 5);
      await tester.pump();
      await w.openDetails(tester);
      expect(find.byTooltip('Частичные данные'), findsWidgets);
      expect(find.text('25,0 %'), findsWidgets);
      expect(find.text('65,0 %'), findsWidgets);
      expect(
        find.byTooltip(RegExp('Устарело: данные недоступны')),
        findsWidgets,
      );
      expect(find.text('Сервер вернул непригодные данные.'), findsOneWidget);
    },
  );
  testWidgets('each failed source retains its own reason and next action', (
    tester,
  ) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    w.h.add(1, connected: true);
    await w.mount(tester);
    w.h.port.samples[mid(1)] = Queue.of([
      LinuxSample(
        cpu: CpuCounters([20, 0, 0, 180, 0, 0, 0, 0]),
        memoryReason: MonitoringReason.invalidResponse,
        diskReason: MonitoringReason.sourceUnavailable,
      ),
    ]);
    await w.tick(tester, 5);
    await tester.pump();
    await w.openDetails(tester);
    expect(find.byTooltip('Частичные данные'), findsWidgets);
    expect(find.text('RAM: Данные мониторинга недоступны'), findsOneWidget);
    expect(find.text('Диск /: Данные мониторинга недоступны'), findsOneWidget);
    expect(find.text('Сервер вернул непригодные данные.'), findsOneWidget);
    expect(
      find.text('Не удалось получить один или несколько показателей.'),
      findsOneWidget,
    );
    expect(find.textContaining('Проверьте Linux-счётчики'), findsOneWidget);
    expect(
      find.textContaining('Проверьте права и доступность sh'),
      findsOneWidget,
    );
    expect(find.byTooltip(RegExp(r'Процессор \(CPU\):')), findsOneWidget);
  });
  testWidgets('trust warning survives simultaneous monitoring warning', (
    tester,
  ) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    w.h.add(1);
    w.operations.trusts[mid(1)] = const TrustView(
      trustRevision: 1,
      observationRevision: 2,
      changed: true,
    );
    w.h.port.generations[mid(1)] = 1;
    w.h.port.views[mid(1)] = const ConnectionView(
      state: ConnectionState.needTrust,
    );
    await w.mount(tester);
    expect(find.text('Ключ сервера изменился'), findsNWidgets(2));
    expect(find.byTooltip('Ключ сервера изменился'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    await w.openDetails(tester);
    expect(
      find.textContaining('подтвердите ключ или введите passphrase'),
      findsOneWidget,
    );
  });
  for (final reason in [
    MonitoringReason.timeout,
    MonitoringReason.outputLimit,
    MonitoringReason.cleanupPending,
    MonitoringReason.unsupportedOs,
  ]) {
    testWidgets('safe recovery text for $reason', (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      w.h.port.samples[mid(1)] = Queue.of([LinuxSample.failed(reason)]);
      await w.mount(tester);
      await w.openDetails(tester);
      final text = switch (reason) {
        MonitoringReason.timeout => 'Замер не завершён',
        MonitoringReason.outputLimit => 'Замер отклонён',
        MonitoringReason.cleanupPending => 'Предыдущий сбор ещё закрывается',
        _ => 'Мониторинг недоступен для этой ОС',
      };
      expect(find.text(text), findsOneWidget);
      expect(find.text('—'), findsWidgets);
    });
  }
}
