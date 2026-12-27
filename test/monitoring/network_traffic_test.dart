import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/monitoring/linux_metrics.dart';
import 'package:serverdeck/monitoring/monitoring_models.dart';
import 'package:serverdeck/monitoring/network_traffic.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/monitoring_harness.dart';
import '../fixtures/monitoring_widgets.dart';
import 'linux_metrics_test.dart' show frame, parse;

void main() {
  LinuxSample sample(String lines) => parse(
    frame()
        .replaceFirst('SDM1', 'SDM2')
        .replaceFirst('END', 'NET\n$lines\nEND'),
  );
  Duration sec(int n) => Duration(seconds: n);
  test('SDM2 keeps RX and TX separate, rejects partial interface sets, and reads old frames', () {
    expect(parse(frame()).network, isNull);
    final net = sample('lo 1 2\neth0 18446744073709551615 0').network!;
    expect(net.keys, ['eth0']);
    expect(net['eth0']!.rx, BigInt.parse('18446744073709551615'));
    for (final value in [
      '',
      'lo 1 2',
      'eth0 18446744073709551616 0',
      'eth0 -1 3',
      'eth0 1 2\nINVALID',
      'eth0 9 2\neth0 100 101',
      List.generate(257, (i) => 'e$i 1 2').join('\n'),
    ]) {
      final result = sample(value);
      expect(result.network, isNull);
      expect(result.memoryPercent, 75);
      expect(result.failure, isNull);
    }
  });
  test(
    'rates sum both directions over actual elapsed time and exclude loopback',
    () {
      final w = TrafficWindow()
        ..sample(sample('eth0 100 200\neth1 0 0\nlo 1 2').network, sec(0));
      expect(w.rates(sec(0)), isEmpty);
      const at = Duration(milliseconds: 2500);
      w.sample(
        sample('eth1 25 100\neth0 125 300\nlo 100000 123456').network,
        at,
      );
      final rate = w.rates(at).single;
      expect(rate.rx, 20);
      expect(rate.tx, 80);
      expect(w.rates(at + sec(15)), isEmpty);
      expect(formatRate(1250000), '1,3 МБ/с');
      expect(formatRate(0), '0 Б/с');
    },
  );
  test('gaps, counter decrease, replaced interfaces and stale baselines never spike', () {
    final w = TrafficWindow();
    void add(int at, String row) => w.sample(sample(row).network, sec(at));
    add(0, 'e0 100 10');
    add(5, 'e0 100 10');
    expect(w.rates(sec(5)).single.rx, 0);
    add(10, 'e0 1 100');
    expect(w.rates(sec(10)), isEmpty);
    add(15, 'e0 51 150');
    expect(w.rates(sec(15)).last.breakBefore, isTrue);
    add(20, 'e1 500 500');
    expect(w.rates(sec(20)), isEmpty);
    add(25, '');
    add(30, 'e1 700 700');
    expect(w.rates(sec(30)), isEmpty);
    add(46, 'e1 900 900');
    expect(w.rates(sec(46)), isEmpty);
    add(61, 'e1 915 930');
    expect(w.rates(sec(61)).last.tx, 2);
    for (var i = 1; i <= 61; i++) {
      add(61 + i * 5, 'e1 920 940');
    }
    expect(w.rates(sec(366)), hasLength(60));
    expect(w.rates(sec(366)).first.at, sec(71));
  });
  test(
    'two profiles with eth0 keep separate histories when one reconnects',
    () async {
      final h = MonitoringHarness()
        ..add(1, connected: true)
        ..add(2, connected: true);
      addTearDown(h.dispose);
      final first = mid(1), second = mid(2);
      h.port.samples[first] = Queue.of([
        sample('eth0 0 0'),
        sample('eth0 100 200'),
        sample('eth0 5000 2000'),
      ]);
      h.port.samples[second] = Queue.of([
        sample('eth0 500 1000'),
        sample('eth0 1000 3000'),
        sample('eth0 2000 4000'),
      ]);
      h.owner.setActive(true);
      await settle();
      await h.tick(5);
      expect(h.owner.traffic(first, 1).single.rx, 20);
      expect(h.owner.traffic(first, 1).single.tx, 40);
      final prior = h.owner.traffic(second, 1).single;
      expect(prior.rx, 100);
      expect(prior.tx, 400);
      h.port.connected(first);
      await h.tick(1);
      expect(h.owner.traffic(first, 1), isEmpty);
      expect(h.owner.traffic(second, 1), [prior]);
      await h.tick(4);
      final history = h.owner.traffic(second, 1);
      expect(history.first, prior);
      expect(history.last.rx, 200);
      expect(history.last.tx, 200);
      expect(history.last.breakBefore, isFalse);
      expect(h.owner.traffic(first, 1), isEmpty);
    },
  );
  test('owner rejects other revisions, replaced sessions and pause', () async {
    final h = MonitoringHarness()..add(1, connected: true);
    addTearDown(h.dispose);
    final id = mid(1);
    h.port.samples[id] = Queue.of([
      sample('eth0 10 5'),
      sample('eth0 20 30'),
      sample('eth0 900 900'),
      sample('eth0 905 915'),
    ]);
    h.owner.setActive(true);
    await settle();
    await h.tick(5);
    expect(h.owner.traffic(id, 1).single.rx, 2);
    expect(h.owner.traffic(id, 2), isEmpty);
    h.port.connected(id);
    expect(h.owner.traffic(id, 1), isEmpty);
    await h.tick(1);
    expect(h.owner.traffic(id, 1), isEmpty);
    await h.tick(5);
    expect(h.owner.traffic(id, 1).single.tx, 3);
    h.owner.setActive(false);
    expect(h.owner.traffic(id, 1), isEmpty);
  });
  testWidgets(
    'CPU scales to actual utilization and disk retains its absolute scale',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      w.h.port.samples[mid(1)] = Queue.of([
        LinuxSample(
          cpu: CpuCounters([0, 0, 0, 0, 0, 0, 0, 0]),
          diskPercent: 20,
          memoryPercent: 50,
        ),
        LinuxSample(
          cpu: CpuCounters([2, 0, 0, 98, 0, 0, 0, 0]),
          diskPercent: 22,
          memoryPercent: 51,
        ),
      ]);
      await w.mount(tester);
      await w.tick(tester, 5);
      await tester.pumpAndSettle();
      final trends = tester.widgetList<DeckResourceTrend>(
        find.byType(DeckResourceTrend),
      );
      final cpu = trends.singleWhere((t) => t.label.startsWith('CPU'));
      expect(cpu.current, 2);
      expect(cpu.maximum, 5);
      expect(
        trends.singleWhere((t) => t.label.startsWith('Диск')).maximum,
        100,
      );
      expect(find.text('SSH: подключён'), findsNothing);
      expect(find.text('Состояние'), findsNothing);
      await w.finish(tester);
    },
  );
  testWidgets(
    'overview shows two real transfer rates with a common scale and no routine SSH text',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      w.h.add(1, connected: true);
      w.h.port.samples[mid(1)] = Queue.of([
        sample('eth0 0 0'),
        sample('eth0 5000000 2500'),
      ]);
      await w.mount(tester);
      await w.tick(tester, 5);
      await tester.pumpAndSettle();
      expect(find.text('↓ 1 МБ/с'), findsOneWidget);
      expect(find.text('↑ 500 Б/с'), findsOneWidget);
      expect(find.text('SSH: подключён'), findsNothing);
      final trends = tester.widgetList<DeckResourceTrend>(
        find.byType(DeckResourceTrend),
      );
      expect(
        trends
            .where(
              (t) => t.label.startsWith('Вход') || t.label.startsWith('Выход'),
            )
            .map((t) => t.maximum),
        [1000000, 1000000],
      );
      expect(w.h.port.collected, hasLength(2));
      await w.finish(tester);
    },
  );
}
