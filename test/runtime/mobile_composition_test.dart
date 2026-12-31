import 'dart:typed_data';
import 'dart:collection';

import 'package:serverdeck/monitoring/linux_metrics.dart';
import 'package:serverdeck/monitoring/monitoring_models.dart';

import '../fixtures/monitoring_widgets.dart';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/app.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/domain/mutation_receipts.dart';
import 'package:serverdeck/runtime/feature_runtime.dart';
import 'package:serverdeck/runtime/runtime_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/runtime_coordinator.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/domain_repository.dart';
import 'fakes.dart';
import '../fixtures/monitoring_harness.dart' show MonitoringHarness, mid;
import '../profiles/profile_list_actions_test.dart' as profiles;
import '../profiles/catalog_view_test.dart' show CatalogUi;
import '../fixtures/sync_lifecycle.dart' show LifecycleBrowser;
import '../sync/transport_test.dart' as wire;

const _epoch = '00000000-0000-4000-8000-000000000001';

class _MobilePlatform extends FakePlatform {
  int restores = 0;
  @override
  Future<bool> restore({bool afterShutdownFailure = false}) async {
    restores++;
    throw UnsupportedError('No desktop window');
  }
}

class _Secrets implements PlatformSecretPort, PlatformKeyPickerPort {
  int calls = 0;
  @override
  Future<Uint8List> protect(Uint8List bytes, String purpose) async {
    calls++;
    return Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List> unprotect(Uint8List bytes, String purpose) async {
    calls++;
    return Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> pickPrivateKey() async {
    calls++;
    return null;
  }
}

FeatureRuntime _features(
  MemoryDomainRepository repository,
  _Secrets secrets, {
  bool Function()? isRunning,
}) => FeatureRuntime.android(
  secrets: secrets,
  keyPicker: secrets,
  ownerEpoch: _epoch,
  dataRoot: 'synthetic-private-root',
  repository: repository,
  signer: ReceiptSigner(Uint8List.fromList(List.filled(32, 7))),
  isRunning: isRunning ?? () => true,
);

void main() {
  testWidgets('Android catalog filters apply only in the servers drawer', (
    tester,
  ) async {
    final ui = CatalogUi();
    addTearDown(ui.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: ProfileViewPanel(
            controller: ui.controller,
            pickKey: () async => null,
            onImport: () async => fail('desktop only'),
            capabilities: PlatformCapabilities.android,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DeckSearch), findsNothing);
    expect(find.text('Всего серверов: 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Открыть меню серверов'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Импорт серверов'), findsNothing);
    expect(find.byTooltip('Группы и теги'), findsOneWidget);
    await tester.tap(find.byTooltip('Фильтры каталога'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('web'));
    await tester.tap(find.text('web'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Применить'));
    await tester.tap(find.text('Применить'));
    await tester.pumpAndSettle();
    expect(ui.controller.visibleProfiles.single.displayName, 'Server 1');
    await tester.tap(find.byTooltip('Закрыть меню'));
    await tester.pumpAndSettle();
    expect(find.byType(DeckSearch), findsNothing);
    expect(find.text('Всего серверов: 2'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets(
    'Android explains missing network counters while keeping all percentage trends',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      final h = w.h;
      h.add(1, connected: true);
      h.port.samples[mid(1)] = Queue.of([
        for (final i in [0, 1])
          LinuxSample(
            cpu: CpuCounters([10 * i, 0, 0, 90 * i, 0, 0, 0, 0]),
            memoryPercent: 40,
            diskPercent: 50,
          ),
      ]);
      h.owner.setActive(true);
      await h.owner.reconcile();
      await w.controller.refresh();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: ProfileViewPanel(
              controller: w.controller,
              monitoring: h.owner,
              pickKey: () async => null,
              capabilities: PlatformCapabilities.android,
            ),
          ),
        ),
      );
      await w.tick(tester, 5);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Нет свежих сетевых счётчиков'),
        findsOneWidget,
      );
      expect(find.textContaining('два свежих замера'), findsNothing);
      expect(
        tester
            .widgetList<DeckResourceTrend>(find.byType(DeckResourceTrend))
            .map((t) => t.current),
        [10, 40, 50],
      );
      await w.finish(tester);
    },
  );
  testWidgets('Android explains a pending first collection', (tester) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    final h = w.h;
    h.add(1, connected: true);
    h.port.holdCollections = true;
    h.owner.setActive(true);
    await h.owner.reconcile();
    await w.controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: ProfileViewPanel(
            controller: w.controller,
            monitoring: h.owner,
            pickKey: () async => null,
            capabilities: PlatformCapabilities.android,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(h.port.collected, hasLength(1));
    expect(find.text('Ожидаем замеры'), findsOneWidget);
    await w.finish(tester);
  });
  testWidgets(
    'Android unsupported OS reports the terminal reason without promising network rates',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      final h = w.h;
      h.add(1, connected: true);
      h.port.samples[mid(1)] = Queue.of([
        const LinuxSample.failed(MonitoringReason.unsupportedOs),
      ]);
      h.owner.setActive(true);
      await h.owner.reconcile();
      await w.controller.refresh();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: ProfileViewPanel(
              controller: w.controller,
              monitoring: h.owner,
              pickKey: () async => null,
              capabilities: PlatformCapabilities.android,
            ),
          ),
        ),
      );
      await w.tick(tester, 5);
      await tester.pumpAndSettle();
      expect(find.text('Мониторинг недоступен для этой ОС'), findsOneWidget);
      expect(find.textContaining('два свежих замера'), findsNothing);
      expect(h.port.collected, hasLength(1));
      await w.finish(tester);
    },
  );
  testWidgets('network-only readings and offline warnings coexist', (
    tester,
  ) async {
    final w = MonitoringWidgetHarness();
    addTearDown(w.dispose);
    final h = w.h;
    h.add(1);
    h.port.views[mid(1)] = const ConnectionView(
      state: ConnectionState.failed,
      failureCode: FailureCode.networkError,
    );
    h.add(2, connected: true);
    h.port.samples[mid(2)] = Queue.of([
      for (final i in [0, 1])
        LinuxSample(
          network: {
            'eth0': (rx: BigInt.from(5000 * i), tx: BigInt.from(2500 * i)),
          },
        ),
    ]);
    h.owner.setActive(true);
    await h.owner.reconcile();
    await w.controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: ProfileViewPanel(
            controller: w.controller,
            monitoring: h.owner,
            pickKey: () async => null,
            capabilities: PlatformCapabilities.android,
          ),
        ),
      ),
    );
    await w.tick(tester, 5);
    await tester.pumpAndSettle();
    expect(find.text('Host2'), findsOneWidget);
    expect(find.text('Частичные данные'), findsOneWidget);
    expect(find.text('Нет свежих данных'), findsNothing);
    expect(
      tester
          .widgetList<DeckResourceTrend>(find.byType(DeckResourceTrend))
          .map((t) => t.current),
      [1000, 500],
    );
    await w.finish(tester);
  });
  testWidgets(
    'Android overview shows all hosts, opens matching network and hourly history',
    (tester) async {
      final w = MonitoringWidgetHarness();
      addTearDown(w.dispose);
      final h = w.h;
      for (final n in [1, 2]) {
        h.add(n, connected: true);
        h.port.samples[mid(n)] = Queue.of([
          for (final interval in [0, 1])
            LinuxSample(
              cpu: CpuCounters([
                20 * interval,
                0,
                0,
                80 * interval,
                0,
                0,
                0,
                0,
              ]),
              memoryPercent: n == 2 ? 90 : 41,
              diskPercent: 55,
              network: {
                'eth0': (
                  rx: BigInt.from(5000000 * interval * n),
                  tx: BigInt.from(2500 * interval * n),
                ),
              },
            ),
        ]);
      }
      h.owner.setActive(true);
      await h.owner.reconcile();
      await w.controller.refresh();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: ProfileViewPanel(
              controller: w.controller,
              monitoring: h.owner,
              pickKey: () async => null,
              capabilities: PlatformCapabilities.android,
            ),
          ),
        ),
      );
      await w.tick(tester, 5);
      await tester.pumpAndSettle();
      expect(find.text('Host2'), findsOneWidget);
      expect(find.text('Host1'), findsOneWidget);
      expect(find.text('Быстрый доступ'), findsNothing);
      expect(find.text('Требуют внимания: 1'), findsOneWidget);
      final trends = tester.widgetList<DeckResourceTrend>(
        find.byType(DeckResourceTrend),
      );
      expect(trends.map((t) => t.current), [
        20,
        41,
        55,
        1000000,
        500,
        20,
        90,
        55,
        2000000,
        1000,
      ]);
      expect(find.text('↓ 1 МБ/с'), findsOneWidget);
      expect(find.text('↓ 2 МБ/с'), findsOneWidget);
      expect(find.text('↑ 500 Б/с'), findsOneWidget);
      expect(find.text('Добавить сервер'), findsOneWidget);
      await tester.tap(find.text('Host1'));
      await tester.pumpAndSettle();
      expect(w.controller.selected, mid(1));
      expect(find.byType(DeckHistory), findsOneWidget);
      final history = tester.widget<DeckHistory>(find.byType(DeckHistory));
      expect(history.periodLabel, 'Последний час');
      final last = history.points.last as Map;
      expect(last['rxBytesPerSecond'], 1000000);
      expect(last['txBytesPerSecond'], 500);
      expect(find.byKey(const ValueKey('resource-value-rx')), findsOneWidget);
      expect(find.byKey(const ValueKey('resource-value-tx')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Host1'), findsOneWidget);
      await tester.tap(find.byTooltip('Открыть меню серверов'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(Drawer), matching: find.text('Host2')),
      );
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Host2'), findsOneWidget);
      h.owner.setActive(false);
      await tester.pumpAndSettle();
      expect(find.byType(DeckResourceTrend), findsNothing);
      expect(find.text('Мониторинг на паузе'), findsNWidgets(2));
      expect(w.operations.manualConnects, 0);
      await w.finish(tester);
    },
  );
  test(
    'sync registration closes before the first initialize continuation',
    () async {
      final f = _features(MemoryDomainRepository(), _Secrets());
      addTearDown(f.dispose);
      final initializing = f.initialize();
      expect(
        () => f.configureSync(
          browser: LifecycleBrowser(),
          availableStorageBytes: () async => 100 * 1024 * 1024 * 1024,
          monotonicMicros: () => 0,
        ),
        throwsStateError,
      );
      expect(f.sync, isNull);
      await initializing;
    },
  );
  test('root installs one sync pipeline on actual mobile feature graph before initialization', () async {
    final repository = MemoryDomainRepository(), secrets = _Secrets();
    final f = _features(repository, secrets);
    addTearDown(f.dispose);
    final browser = LifecycleBrowser();
    final http = wire.FakeHttp(
      (_, _) async => throw StateError('no startup HTTP'),
    );
    void configure() => f.configureSync(
      browser: browser,
      availableStorageBytes: () async => 100 * 1024 * 1024 * 1024,
      monotonicMicros: () => 0,
      http: http,
    );
    configure();
    expect(identical(f.sync!.repository.domain, repository), isTrue);
    expect(identical(f.sync!.apply.connections, f.connections), isTrue);
    expect(identical(f.sync!.apply.gate, f.gate), isTrue);
    expect(configure, throwsStateError);
    await f.initialize();
    expect(http.requests, isEmpty);
    expect(configure, throwsStateError);
  });
  testWidgets(
    'mobile cleanup failure has usable retry without desktop activation',
    (tester) async {
      final platform = _MobilePlatform()..tray = false;
      final store = FakeStore()..failClose = true;
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
        capabilities: PlatformCapabilities.android,
      );
      addTearDown(runtime.dispose);
      await runtime.start();
      await tester.pumpWidget(
        ServerDeckApp(
          runtime: runtime,
          store: store,
          capabilities: PlatformCapabilities.android,
        ),
      );
      await runtime.requestExit();
      await tester.pump();
      expect(runtime.state, RuntimeState.shutdownBlocked);
      expect(platform.restores, 0);
      expect(find.textContaining('трее'), findsNothing);
      expect(find.text('Повторить завершение'), findsOneWidget);
      store.failClose = false;
      await tester.tap(find.text('Повторить завершение'));
      await tester.pumpAndSettle();
      expect(runtime.state, RuntimeState.terminated);
      expect(store.closes, 2);
      expect(platform.restores, 0);
    },
  );
  testWidgets(
    'Android keeps collecting in background and stops at runtime shutdown',
    (tester) async {
      final runtime = RuntimeCoordinator(
        platform: _MobilePlatform()..tray = false,
        store: FakeStore(),
        epoch: 'owner',
        capabilities: PlatformCapabilities.android,
      );
      final f = MonitoringHarness()..add(1, connected: true);
      f.port.samples[mid(1)] = Queue.of([
        for (final i in [0, 1, 2])
          LinuxSample(
            cpu: CpuCounters([20 * i, 0, 0, 80 * i, 0, 0, 0, 0]),
            memoryPercent: 40 + i.toDouble(),
            diskPercent: 50,
            network: {
              'eth0': (rx: BigInt.from(5000 * i), tx: BigInt.from(2500 * i)),
            },
          ),
      ]);
      addTearDown(runtime.dispose);
      await runtime.start();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: RuntimeView(
            runtime: runtime,
            monitoring: f.owner,
            capabilities: PlatformCapabilities.android,
          ),
        ),
      );
      await tester.pump();
      expect(f.port.collected, [mid(1)]);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        expect(f.owner.active, isTrue);
      }
      f.clock.advance(const Duration(seconds: 5));
      await tester.idle();
      expect(f.port.collected, [mid(1), mid(1)]);
      expect(f.owner.snapshot(mid(1)).readings[MetricKind.cpu]!.percent, 20);
      expect(f.owner.traffic(mid(1), 1).single.rx, 1000);
      expect(f.owner.history(mid(1), 1).last.memory, 41);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(f.owner.active, isTrue);
      f.clock.advance(const Duration(seconds: 5));
      await tester.pump();
      expect(f.port.collected, hasLength(3));
      expect(f.port.cancelled, 0);
      expect(f.port.attempts, isEmpty);
      expect(f.owner.traffic(mid(1), 1), hasLength(2));
      await runtime.requestExit();
      expect(f.owner.active, isFalse);
      f.clock.advance(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(f.port.collected, hasLength(3));
      await tester.runAsync(f.dispose);
    },
  );
  testWidgets(
    'mobile profile sections expose monitoring, software and settings',
    (tester) async {
      final operations = profiles.ListOperations();
      final controller = ProfileController(
        operations: operations,
        actor: ActorAuthority(profiles.epoch).ui,
        newId: () => profiles.profileId,
        poll: false,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: ProfileViewPanel(
              controller: controller,
              pickKey: () async => null,
              capabilities: PlatformCapabilities.android,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Выберите сервер'), findsNothing);
      expect(find.text('Обзор'), findsOneWidget);
      expect(find.text('Всего серверов: 1'), findsOneWidget);
      expect(find.text('Требуют внимания: 1'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.byTooltip('Открыть меню серверов'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'absent');
      await tester.pumpAndSettle();
      expect(find.text('Серверы не найдены'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Fixture');
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Fixture server'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<DeckTabs>(find.byType(DeckTabs)).labels, [
        'ПО',
        'Мониторинг',
        'Настройки',
      ]);
      expect(find.text('Настройки'), findsOneWidget);
      for (final label in ['Журналы', 'Задания', 'Консоль']) {
        expect(find.text(label), findsNothing);
      }
      expect(find.text('Добавить сервер'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(controller.selected, isNull);
      expect(find.text('Добавить сервер'), findsOneWidget);
      expect(find.text('Обзор'), findsOneWidget);
      expect(find.byType(Drawer), findsNothing);
      await tester.tap(find.text('Все серверы'));
      await tester.pumpAndSettle();
      expect(find.text('Fixture'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(controller.selected, isNull);
      expect(operations.connects, 0);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  test(
    'mobile shared owners use one canonical repository with no desktop owners',
    () async {
      final repository = MemoryDomainRepository(), secrets = _Secrets();
      final f = _features(repository, secrets);
      addTearDown(f.dispose);
      await f.initialize();
      expect(identical(f.connections.repository, repository), isTrue);
      expect(identical(f.profiles.repository, repository), isTrue);
      expect(identical(f.software.repository, repository), isTrue);
      expect(identical(f.trust.repository, repository), isTrue);
      expect(f.capabilities, PlatformCapabilities.android);
      expect(f.monitoringOwner!.historyStore, same(repository));
      expect([
        f.grantOwner,
        f.journalsOwner,
        f.consoleOwner,
        f.terminalSettings,
        f.updateOwner,
      ], everyElement(isNull));
      expect(secrets.calls, 0);
      await f.state.authorize(f.actors.ui, AuthorizationPoint.admission);
      expect(f.state.isAuthorizedNow(f.actors.ui), isTrue);
    },
  );
  test('mobile canonical policy denies own and foreign MCP contexts', () async {
    final f = _features(MemoryDomainRepository(), _Secrets());
    addTearDown(f.dispose);
    for (final authority in [
      f.actors,
      ActorAuthority('00000000-0000-4000-8000-000000000002'),
    ]) {
      final actor = authority.mcp(
        clientId: '00000000-0000-4000-8000-000000000003',
        grantVersion: 1,
      );
      await expectLater(
        f.state.authorize(actor, AuthorizationPoint.admission),
        throwsA(isA<OperationFailure>()),
      );
    }
    expect(
      f.state.isAuthorizedNow(
        f.actors.mcp(
          clientId: '00000000-0000-4000-8000-000000000003',
          grantVersion: 1,
        ),
      ),
      isFalse,
    );
  });
  test('mobile stop closes canonical command admission', () async {
    final f = _features(MemoryDomainRepository(), _Secrets());
    addTearDown(f.dispose);
    await f.stopAdmission();
    await expectLater(
      f.state.authorize(f.actors.ui, AuthorizationPoint.admission),
      throwsA(
        isA<OperationFailure>().having(
          (e) => e.code,
          'code',
          FailureCode.shuttingDown,
        ),
      ),
    );
  });
  testWidgets(
    'mobile startup never exposes tray recovery or desktop settings',
    (tester) async {
      final platform = FakePlatform()..tray = false;
      final store = FakeStore();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      addTearDown(runtime.dispose);
      await tester.pumpWidget(
        ServerDeckApp(
          runtime: runtime,
          store: store,
          capabilities: PlatformCapabilities.android,
        ),
      );
      expect(find.text('Открываем данные'), findsOneWidget);
      expect(find.textContaining('трея'), findsNothing);
      expect(find.textContaining('создание значка'), findsNothing);
      expect(find.text('Обновления'), findsNothing);
      await runtime.start();
      await tester.pump();
      expect(find.textContaining('трея'), findsNothing);
    },
  );
}
