import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/runtime/application_settings_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/sync/sync_owner.dart';
import 'package:serverdeck/sync/sync_runtime.dart';
import 'package:serverdeck/sync/sync_transport.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/feature_harness.dart';
import '../fixtures/sync_apply.dart' show ApplySecrets;
import '../fixtures/sync_lifecycle.dart' show LifecycleBrowser;
import 'device_actions_test.dart' as ui;
import 'transport_test.dart' as wire;

class _Life implements PlatformLifecyclePort {
  @override
  PlatformLifecyclePhase phase = PlatformLifecyclePhase.resumed;
  final controller = StreamController<PlatformLifecyclePhase>.broadcast(
    sync: true,
  );
  @override
  Stream<PlatformLifecyclePhase> get changes => controller.stream;
  void emit(PlatformLifecyclePhase value) {
    phase = value;
    controller.add(value);
  }
}

class _Harness {
  final feature = FeatureHarness(),
      life = _Life(),
      browser = LifecycleBrowser();
  bool fail = false;
  late final wire.FakeHttp http;
  late final SyncRuntime runtime;
  _Harness() {
    http = wire.FakeHttp(
      (request, _) async => switch (request.uri.path) {
        '/v1/device-authorizations' => wire.jsonResponse(
          wire.authorization(origin: 'https://serverdeck.ru'),
          status: 201,
        ),
        '/v1/device-token' => wire.jsonResponse(wire.session()),
        _ => throw StateError('Unexpected synthetic HTTP'),
      },
    );
    runtime = SyncRuntime(
      domain: feature.repository,
      gate: feature.gate,
      actor: feature.actors.owner,
      connections: feature.connections,
      secrets: ApplySecrets(),
      inspector: feature.parser,
      browser: browser,
      availableStorageBytes: () async => 100 * 1024 * 1024 * 1024,
      newId: feature.newId,
      utcNow: feature.clock.now,
      monotonicMicros: () => feature.clock.elapsed.inMicroseconds,
      schedule: feature.clock.schedule,
      transport: (origin) => SyncTransport(origin: origin, http: http),
      lifecycle: life,
      refreshClock: () async {
        if (fail) throw StateError('synthetic-private');
      },
    );
  }
  Future<void> dispose() async {
    await runtime.dispose();
    await life.controller.close();
    await feature.dispose();
  }
}

Future<void> show(
  WidgetTester t,
  _Harness h, {
  String platform = 'android',
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: BrandTheme.dark,
      home: Scaffold(
        body: ApplicationSettingsView(sync: h.runtime, platform: platform),
      ),
    ),
  );
  await t.runAsync(featureTurns);
  await t.pumpAndSettle();
}

Future<void> finish(WidgetTester t, _Harness h) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.runAsync(h.dispose);
}

void main() {
  testWidgets('desktop sections keep one pending login and isolate actions', (
    t,
  ) async {
    final h = (await t.runAsync(() async {
      final value = _Harness();
      await value.runtime.initialize();
      return value;
    }))!;
    await show(t, h, platform: 'windows');
    expect(find.text('Доступ устройств'), findsNothing);
    expect(find.text('Состояние синхронизации'), findsNothing);
    await ui.tap(t, 'sync-login');
    expect(h.runtime.owner.hasPendingLogin, isTrue);
    for (final section in ['Синхронизация', 'Устройства', 'Аккаунт']) {
      final tab = find.widgetWithText(DeckButton, section);
      await t.ensureVisible(tab);
      await t.tap(tab);
      await t.pumpAndSettle();
      expect(h.runtime.owner.hasPendingLogin, isTrue);
      if (section == 'Синхронизация') {
        expect(find.text('Синхронизация недоступна'), findsOneWidget);
        expect(find.text('Ключ хранилища'), findsNothing);
      }
      if (section == 'Устройства') {
        expect(find.text('Доступ устройств'), findsOneWidget);
        expect(find.text('Локальные данные'), findsOneWidget);
      }
    }
    await ui.tap(t, 'sync-cancel-login');
    expect(h.runtime.owner.hasPendingLogin, isFalse);
    expect(
      h.http.requests.where((r) => r.uri.path == '/v1/device-authorizations'),
      hasLength(1),
    );
    await finish(t, h);
  });

  testWidgets('Android subpages return to account without requesting login', (
    t,
  ) async {
    final h = (await t.runAsync(() async {
      final value = _Harness();
      await value.runtime.initialize();
      return value;
    }))!;
    await show(t, h);
    for (final entry in {
      'Синхронизация': 'Синхронизация недоступна',
      'Устройства': 'Доступ устройств',
      'Безопасность': 'Для доступа к хранилищу войдите в аккаунт',
      'Конфиденциальность': 'Перейти к удалению аккаунта',
    }.entries) {
      final target = find.text(entry.key);
      await t.ensureVisible(target);
      await t.tap(target);
      await t.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sync-login')), findsOneWidget);
    }
    expect(h.http.requests, isEmpty);
    await finish(t, h);
  });

  testWidgets(
    'mobile account settings survive browser pause and clock failure without cancelling own flow',
    (t) async {
      final h = (await t.runAsync(() async {
        final value = _Harness();
        await value.runtime.initialize();
        return value;
      }))!;
      await show(t, h);
      expect(find.text('Обновления'), findsNothing);
      expect(find.text('MCP'), findsNothing);
      expect(find.text('https://serverdeck.ru'), findsOneWidget);
      h.browser.onOpen = () => h.life.emit(PlatformLifecyclePhase.paused);
      await ui.tap(t, 'sync-login');
      expect(h.runtime.owner.hasPendingLogin, isTrue);
      h.fail = true;
      await t.runAsync(() async {
        h.life.emit(PlatformLifecyclePhase.resumed);
        await featureTurns();
      });
      await t.pumpAndSettle();
      expect(find.text('Повторить синхронизацию'), findsOneWidget);
      expect(h.runtime.owner.hasPendingLogin, isTrue);
      expect(find.byKey(const ValueKey('sync-cancel-login')), findsOneWidget);
      h.fail = false;
      final button = t.widget<DeckButton>(
        find.widgetWithText(DeckButton, 'Повторить синхронизацию'),
      );
      await t.runAsync(() async {
        unawaited(Future<void>.sync(button.onPressed!));
        await featureTurns();
        h.feature.clock.advance(const Duration(seconds: 5));
        await featureTurns();
      });
      await t.pumpAndSettle();
      expect(h.runtime.owner.view.phase, SyncAuthPhase.signedIn);
      expect(find.text('Ключ хранилища'), findsOneWidget);
      expect(find.text('Доступ устройств'), findsNothing);
      expect(find.text('Устройства'), findsOneWidget);
      final ids = find.text('Идентификаторы');
      final account = find.text(h.runtime.owner.view.accountId!);
      final device = find.text(h.runtime.owner.view.deviceId!);
      expect(account, findsNothing);
      expect(device, findsNothing);
      await t.ensureVisible(ids);
      await t.tap(ids);
      await t.pumpAndSettle();
      expect(account, findsOneWidget);
      expect(device, findsOneWidget);
      await t.ensureVisible(ids);
      await t.tap(ids);
      await t.pumpAndSettle();
      expect(account, findsNothing);
      expect(device, findsNothing);
      expect(
        h.http.requests.where((r) => r.uri.path == '/v1/device-token').length,
        1,
      );
      expect(find.text('Состояние синхронизации'), findsNothing);
      final sync = find.text('Синхронизация');
      await t.ensureVisible(sync);
      await t.tap(sync);
      await t.pumpAndSettle();
      expect(find.text('Состояние синхронизации'), findsOneWidget);
      expect(find.text('Ключ хранилища'), findsOneWidget);
      h.runtime.owner.pause();
      await t.pumpAndSettle();
      expect(find.text('Состояние синхронизации'), findsNothing);
      expect(find.text('Ключ хранилища'), findsNothing);
      expect(find.text('Синхронизация недоступна'), findsOneWidget);
      await finish(t, h);
      expect(h.feature.repository.state.syncState.enabled, isTrue);
    },
  );
  testWidgets(
    'initial sync clock failure exposes retry and mounts account only after recovery',
    (t) async {
      final h = (await t.runAsync(() async {
        final value = _Harness()..fail = true;
        await value.runtime.initialize();
        return value;
      }))!;
      await show(t, h);
      expect(find.byKey(const ValueKey('sync-login')), findsNothing);
      expect(find.text('Повторить синхронизацию'), findsOneWidget);
      expect(find.textContaining('synthetic-private'), findsNothing);
      h.fail = false;
      final button = t.widget<DeckButton>(
        find.widgetWithText(DeckButton, 'Повторить синхронизацию'),
      );
      await t.runAsync(() async {
        unawaited(Future<void>.sync(button.onPressed!));
        await featureTurns();
      });
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('sync-login')), findsOneWidget);
      expect(h.http.requests, isEmpty);
      await finish(t, h);
    },
  );
}
