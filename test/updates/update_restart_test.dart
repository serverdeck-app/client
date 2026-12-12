import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/runtime/runtime_coordinator.dart';
import 'package:serverdeck/runtime/runtime_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';
import 'package:serverdeck/updates/update_owner.dart';
import 'package:serverdeck/updates/update_view.dart';

import '../runtime/fakes.dart';

const _prepared = '20000000-0000-4000-8000-000000000001';

class Port implements UpdatePort {
  UpdateSnapshot value = const UpdateSnapshot(
    currentVersion: '0.1.2',
    mode: UpdateMode.manual,
    state: UpdateState.idle,
    preparedVersion: '0.1.1',
    preparedId: _prepared,
    preparedAuthority: 'manual',
  );
  bool readFails = false;
  @override
  Future<UpdateSnapshot> snapshot() async {
    if (readFails) throw StateError('read');
    return value;
  }

  @override
  Future<bool> check(UpdateCheckOrigin origin) async => true;
  @override
  Future<bool> download(String version, String offerId) async => true;
  @override
  Future<void> cancel() async {}
  @override
  Future<UpdateSnapshot> defer() async => value;
  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) async => value.withMode(mode);
  @override
  Future<UpdateSnapshot> retrySchedule() async => value;
}

void main() {
  test('retained prepared survives failed replacement, but not prepared/read errors or stop', () async {
    final port = Port();
    final owner = UpdateOwner(port: port, currentVersion: '0.1.2');
    addTearDown(owner.dispose);
    for (final code in ['NETWORK_UNAVAILABLE', 'CANCELLED']) {
      port.value = UpdateSnapshot(
        currentVersion: '0.1.2',
        mode: UpdateMode.manual,
        state: UpdateState.failed,
        code: code,
        preparedVersion: '0.1.1',
        preparedId: _prepared,
        preparedAuthority: 'manual',
      );
      await owner.start();
      await owner.refresh();
      expect(owner.canRestart, isTrue);
    }
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.2',
      mode: UpdateMode.manual,
      state: UpdateState.failed,
      preparedVersion: '0.1.1',
      preparedId: _prepared,
      preparedAuthority: 'manual',
      preparedCode: 'RELEASE_REVOKED',
    );
    await owner.refresh();
    expect(owner.canRestart, isFalse);
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.2',
      mode: UpdateMode.manual,
      state: UpdateState.checking,
      preparedVersion: '0.1.1',
      preparedId: _prepared,
      preparedAuthority: 'manual',
    );
    await owner.refresh();
    expect(owner.canRestart, isFalse);
    port.readFails = true;
    await owner.refresh();
    expect(owner.canRestart, isFalse);
    port.readFails = false;
    await owner.refresh();
    await owner.stopAdmission();
    expect(owner.canRestart, isFalse);
  });
  test('rejected restart leaves runtime operating; accepted uses complete cleanup and retry', () async {
    final platform = FakePlatform()..acceptRestart = false;
    final store = FakeStore();
    final capability = FakeCapability();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    runtime.register(capability);
    addTearDown(runtime.dispose);
    addTearDown(platform.controller.close);
    await runtime.start();
    expect(await runtime.requestUpdateRestart('0.1.1', _prepared), isFalse);
    expect(runtime.acceptsOperations, isTrue);
    expect(store.closed, isFalse);
    platform.acceptRestart = true;
    store.failWrites = true;
    expect(await runtime.requestUpdateRestart('0.1.1', _prepared), isTrue);
    expect(runtime.state, RuntimeState.shutdownBlocked);
    expect(platform.exits, 0);
    expect(
      capability.calls,
      containsAll(['stop', 'cancel', 'sessions', 'drain']),
    );
    store.failWrites = false;
    await runtime.requestExit();
    expect(store.closed, isTrue);
    expect(platform.activationClosed, isTrue);
    expect(platform.exits, 1);
    expect(platform.restartRequests, 2);
  });
  test(
    'concurrent restart requests share one acceptance and shutdown',
    () async {
      final platform = FakePlatform(), store = FakeStore();
      store.write = Completer<void>();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      addTearDown(runtime.dispose);
      addTearDown(platform.controller.close);
      await runtime.start();
      final a = runtime.requestUpdateRestart('0.1.1', _prepared);
      final b = runtime.requestUpdateRestart('0.1.1', _prepared);
      await Future<void>.delayed(Duration.zero);
      expect(platform.restartRequests, 1);
      expect(platform.exits, 0);
      store.write!.complete();
      expect(await a, isTrue);
      expect(await b, isTrue);
      expect(platform.exits, 1);
    },
  );
  test('lost restart event is reconciled before shutdown retry', () async {
    final platform = FakePlatform(), store = FakeStore();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    addTearDown(runtime.dispose);
    addTearDown(platform.controller.close);
    await runtime.start();
    store.failWrites = true;
    platform.exitLatch = true;
    platform.restartIntent = true;
    platform.emit('activationRequested', sequence: 3);
    await Future<void>.delayed(Duration.zero);
    expect(runtime.state, RuntimeState.shutdownBlocked);
    expect(runtime.updateRestartRequested, isTrue);
    expect(platform.exits, 0);
    platform.restartIntent = false;
    platform.emit('trayExit');
    await Future<void>.delayed(Duration.zero);
    expect(runtime.updateRestartRequested, isFalse);
  });
  testWidgets(
    'ready shortcut confirms directly, preserves version and retires on shutdown',
    (tester) async {
      final platform = FakePlatform()..release.value = '0.1.2';
      final store = FakeStore();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      final owner = UpdateOwner(port: Port(), currentVersion: '0.1.2');
      addTearDown(owner.dispose);
      addTearDown(runtime.dispose);
      addTearDown(platform.controller.close);
      await runtime.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: RuntimeView(runtime: runtime, updates: owner),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Приложение готово'), findsNothing);
      expect(find.text('0.1.2'), findsOneWidget);
      expect(find.text('Обновления'), findsNothing);
      await tester.tap(find.text('Перезапустить'));
      await tester.pumpAndSettle();
      expect(find.byType(UpdateView), findsNothing);
      expect(find.text('Обновить до 0.1.1 и перезапустить?'), findsOneWidget);
      store.failWrites = true;
      final exit = runtime.requestExit();
      await tester.pumpAndSettle();
      await exit;
      await tester.pumpAndSettle();
      expect(find.byType(UpdateView), findsNothing);
      expect(platform.restartRequests, 0);
      expect(find.text('Обновить до 0.1.1 и перезапустить?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'shortcut follows readiness, rejects stale consent and retries the exact package',
    (tester) async {
      final platform = FakePlatform()..acceptRestart = false;
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: FakeStore(),
        epoch: 'owner',
      );
      final port = Port();
      final ready = port.value;
      final owner = UpdateOwner(
        port: port,
        currentVersion: '0.1.2',
        schedule: (_, _) => () {},
      );
      addTearDown(owner.dispose);
      addTearDown(runtime.dispose);
      addTearDown(platform.controller.close);
      await runtime.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: RuntimeView(runtime: runtime, updates: owner),
        ),
      );
      await tester.pumpAndSettle();
      final shortcut = find.text('Перезапустить');
      final confirm = find.text('Обновить и перезапустить');
      await tester.tap(shortcut);
      await tester.pumpAndSettle();
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.2',
        mode: UpdateMode.manual,
        preparedVersion: '0.1.1',
        preparedId: _prepared,
        preparedAuthority: 'manual',
        preparedCode: 'RELEASE_REVOKED',
      );
      await owner.refresh();
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(shortcut, findsNothing);
      expect(platform.restartRequests, 0);
      expect(
        find.textContaining('Готовность выбранного выпуска изменилась'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      port.value = ready;
      await owner.refresh();
      await tester.pumpAndSettle();
      for (final accept in [false, true]) {
        platform.acceptRestart = accept;
        await tester.tap(shortcut);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(platform.restartRequests, accept ? 2 : 1);
        expect(platform.restartPreparedId, _prepared);
        expect(platform.restartVersion, '0.1.1');
        expect(runtime.acceptsOperations, !accept);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'restart confirmation rejects a replacement package of the same version',
    (tester) async {
      final port = Port();
      final owner = UpdateOwner(port: port, currentVersion: '0.1.2');
      addTearDown(owner.dispose);
      await owner.start();
      const replacementId = '20000000-0000-4000-8000-000000000002';
      final calls = <(String, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: Scaffold(
            body: UpdateView(
              owner: owner,
              onRestart: (version, preparedId) async {
                calls.add((version, preparedId));
                return true;
              },
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.ensureVisible(find.text('Обновить и перезапустить').first);
        await tester.tap(find.text('Обновить и перезапустить').first);
        await tester.pumpAndSettle();
      }

      await open();
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await open();
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.2',
        mode: UpdateMode.manual,
        state: UpdateState.idle,
        preparedVersion: '0.1.1',
        preparedId: replacementId,
        preparedAuthority: 'manual',
      );
      await owner.refresh();
      await tester.pump();
      await tester.tap(
        find.widgetWithText(DeckButton, 'Обновить и перезапустить').last,
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await open();
      await tester.tap(
        find.widgetWithText(DeckButton, 'Обновить и перезапустить').last,
      );
      await tester.pumpAndSettle();
      expect(calls, [('0.1.1', replacementId)]);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
