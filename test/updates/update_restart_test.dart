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
    state: UpdateState.ready,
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

class RestartPort extends Port {
  RestartPort(this.automatic) {
    value = ready('0.3.39', _prepared);
  }
  final bool automatic;
  static const nextId = '20000000-0000-4000-8000-000000000002';
  final origins = <UpdateCheckOrigin>[];
  int downloads = 0;
  static const latest = UpdateOffer(
    id: '10000000-0000-4000-8000-000000000003',
    version: '0.3.40',
    notes: 'Latest release',
    publishedUtc: 1,
    setupSize: 1024,
    platform: 'windows-x64',
    bootstrapAbi: 1,
    storeFormat: 2,
    compatibility: 'compatible',
    compatibilityReason: 'ok',
  );
  UpdateSnapshot ready(String v, String id) => UpdateSnapshot(
    currentVersion: '0.3.38',
    state: UpdateState.ready,
    mode: automatic ? UpdateMode.automatic : UpdateMode.notify,
    policyGeneration: 1,
    preparedAuthority: automatic ? 'automatic' : 'manual',
    preparedVersion: v,
    preparedId: id,
  );
  @override
  Future<bool> check(UpdateCheckOrigin origin) async {
    origins.add(origin);
    value = automatic
        ? const UpdateSnapshot(
            currentVersion: '0.3.38',
            state: UpdateState.checking,
            mode: UpdateMode.automatic,
          )
        : const UpdateSnapshot(
            currentVersion: '0.3.38',
            mode: UpdateMode.notify,
            state: UpdateState.available,
            offer: latest,
            preparedVersion: '0.3.39',
            preparedId: _prepared,
            preparedAuthority: 'manual',
          );
    return true;
  }

  @override
  Future<bool> download(String version, String offerId) async {
    expect((version, offerId), (latest.version, latest.id));
    downloads++;
    value = ready(version, nextId);
    return true;
  }
}

void main() {
  for (final mode in ['automatic', 'manual', 'failure', 'cancel']) {
    testWidgets(
      'restart checks latest before accepting a single target $mode',
      (tester) async {
        final port = RestartPort(mode != 'manual');
        final owner = UpdateOwner(
          port: port,
          currentVersion: '0.3.38',
          schedule: (_, _) => () {},
        );
        addTearDown(owner.dispose);
        await owner.start();
        final calls = <(String, String)>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: BrandTheme.light,
            home: Scaffold(
              body: UpdateView(
                owner: owner,
                onRestart: (version, id) async {
                  calls.add((version, id));
                  return true;
                },
              ),
            ),
          ),
        );
        final restart = find.text('Обновить и перезапустить');
        await tester.ensureVisible(restart);
        await tester.tap(restart);
        await tester.pumpAndSettle();
        expect(port.origins, [UpdateCheckOrigin.restart]);
        expect(find.text('Обновить до 0.3.39 и перезапустить?'), findsNothing);
        expect(port.downloads, 0);
        Finder inDialog(Finder child) =>
            find.descendant(of: find.byType(DeckDialogLayout), matching: child);
        if (mode == 'manual') {
          expect(inDialog(find.text('windows-x64')), findsOneWidget);
          expect(inDialog(find.text('Latest release')), findsOneWidget);
          expect(inDialog(find.textContaining('ABI 1')), findsOneWidget);
          expect(inDialog(find.byType(DeckTimestamp)), findsOneWidget);
          await tester.ensureVisible(find.text('Скачать 0.3.40'));
          await tester.tap(find.text('Скачать 0.3.40'));
        } else {
          if (mode == 'automatic') {
            for (final stage in [
              UpdateState.downloading,
              UpdateState.verifying,
            ]) {
              port.value = UpdateSnapshot(
                currentVersion: '0.3.38',
                state: stage,
                mode: UpdateMode.automatic,
                offer: RestartPort.latest,
                bytes: 128,
                total: 1024,
              );
              await owner.refresh();
              await tester.pump();
              expect(
                inDialog(
                  find.text(
                    stage == UpdateState.downloading
                        ? 'Скачиваем установщик'
                        : 'Проверяем установщик',
                  ),
                ),
                findsOneWidget,
              );
              if (stage == UpdateState.downloading)
                expect(inDialog(find.text('128 из 1024 байт')), findsOneWidget);
              expect(calls, isEmpty);
            }
          }
          if (mode == 'cancel') {
            await tester.tap(find.text('Отменить перезапуск'));
            await tester.pumpAndSettle();
          }
          port.value = mode == 'failure'
              ? const UpdateSnapshot(
                  currentVersion: '0.3.38',
                  state: UpdateState.failed,
                  code: 'TIMEOUT',
                  preparedAuthority: 'manual',
                  preparedVersion: '0.3.39',
                  preparedId: _prepared,
                )
              : port.ready('0.3.40', RestartPort.nextId);
          await owner.refresh();
        }
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
        if (mode == 'failure' || mode == 'cancel') {
          expect(
            find.text('Обновить до 0.3.40 и перезапустить?'),
            findsNothing,
          );
          if (mode == 'failure')
            expect(find.text('Обновление не подготовлено'), findsOneWidget);
          return;
        }
        expect(port.downloads, mode == 'manual' ? 1 : 0);
        expect(
          find.text('Обновить до 0.3.40 и перезапустить?'),
          findsOneWidget,
        );
        await tester.tap(restart.last);
        await tester.pumpAndSettle();
        expect(calls, [('0.3.40', RestartPort.nextId)]);
      },
    );
  }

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
        state: UpdateState.ready,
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
