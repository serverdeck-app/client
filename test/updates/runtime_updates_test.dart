import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/runtime/native_platform.dart';
import 'package:serverdeck/runtime/runtime_coordinator.dart';
import 'package:serverdeck/runtime/runtime_view.dart';
import 'package:serverdeck/runtime/application_settings_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/runtime/update_activity_scope.dart';
import 'package:serverdeck/mcp/settings_controller.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/updates/update_owner.dart';

import 'package:serverdeck/shell/foundation_shell.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_view.dart';

import '../runtime/fakes.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/monitoring_harness.dart' show MonitoringHarness;
import '../journals/journal_owner_test.dart' show JournalHarness;
import '../journals/journal_view_test.dart' as journal_ui;

final class _Port implements UpdatePort {
  int reads = 0, downloads = 0, checks = 0;
  bool failSnapshot = false;
  UpdateSnapshot? projected;
  @override
  Future<UpdateSnapshot> snapshot() async {
    reads++;
    if (failSnapshot) throw StateError('Unreadable update policy');
    if (projected case final snapshot?) return snapshot;
    return const UpdateSnapshot(
      currentVersion: '0.1.0',
      mode: UpdateMode.manual,
      state: UpdateState.available,
      offer: UpdateOffer(
        id: '10000000-0000-4000-8000-000000000001',
        version: '0.2.0',
        notes: 'Synthetic release notes',
        publishedUtc: 1700000000,
        setupSize: 1234,
        platform: 'windows-x64',
        bootstrapAbi: 1,
        storeFormat: 2,
        compatibility: 'compatible',
        compatibilityReason: 'Compatible',
      ),
    );
  }

  @override
  Future<bool> check(UpdateCheckOrigin origin) async {
    checks++;
    return true;
  }

  @override
  Future<bool> download(String version, String offerId) async {
    downloads++;
    return true;
  }

  @override
  Future<void> cancel() async {}
  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) async =>
      (await snapshot()).withMode(mode);
  @override
  Future<UpdateSnapshot> retrySchedule() => snapshot();
  @override
  Future<UpdateSnapshot> defer() => snapshot();
}

final class _AutomaticPlatform extends FakePlatform
    implements AutomaticUpdatePlatform {
  final reservations = <(String, String, int)>[];
  Completer<bool>? reserveResult;
  Completer<bool>? beginResult;
  bool allowed = true, reserveFails = false, cancelFails = false;
  bool recoverFails = false, trayIntent = false, snapshotFails = false;
  bool deferredOpen = false;
  int begins = 0, cancels = 0, recoveries = 0, snapshots = 0;
  int updateSessionRevision = 0;

  @override
  Future<bool> reserveAutomaticUpdate(
    String version,
    String preparedId,
    int policyGeneration,
  ) async {
    reservations.add((version, preparedId, policyGeneration));
    if (reserveFails) throw StateError('Reservation unavailable');
    trayIntent = allowed;
    final pending = reserveResult;
    return pending == null ? allowed : await pending.future;
  }

  @override
  Future<bool> beginAutomaticShutdown() async {
    begins++;
    exitLatch = trayIntent && !visible;
    final pending = beginResult;
    return pending == null ? exitLatch : await pending.future;
  }

  @override
  Future<void> cancelAutomaticUpdate({bool resumeOwner = false}) async {
    cancels++;
    if (cancelFails) throw StateError('Cancellation unavailable');
    final abortedBegin = resumeOwner && trayIntent && exitLatch;
    trayIntent = false;
    if (abortedBegin) {
      exitLatch = false;
      if (deferredOpen || !tray) await restore();
    }
  }

  @override
  Future<bool> recoverAutomaticShutdown() async {
    recoveries++;
    if (recoverFails) throw StateError('Recovery unavailable');
    trayIntent = false;
    return restore(afterShutdownFailure: true);
  }

  @override
  Future<bool> restore({bool afterShutdownFailure = false}) async {
    if (exitLatch && (trayIntent || !afterShutdownFailure)) return false;
    return super.restore();
  }

  @override
  Future<PlatformSnapshot> snapshot({String? runtimeState}) async {
    snapshots++;
    if (snapshotFails) throw StateError('Snapshot unavailable');
    return PlatformSnapshot(
      epoch: 'owner',
      seq: seq,
      window: visible ? WindowState.visible : WindowState.trayHidden,
      trayAvailable: tray,
      osEnding: false,
      exitRequested: exitLatch,
      updateRestartRequested: restartIntent,
      automaticUpdateShutdown: exitLatch && trayIntent,
      updateSessionRevision: updateSessionRevision,
    );
  }
}

const _preparedId = '10000000-0000-4000-8000-000000000001';

UpdateOwner _readyOwner() => UpdateOwner(
  currentVersion: '0.1.0',
  schedule: (_, _) => () {},
  port: _Port()
    ..projected = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.ready,
      mode: UpdateMode.automatic,
      policyGeneration: 7,
      preparedVersion: '0.2.0',
      preparedId: _preparedId,
      preparedAuthority: 'automatic',
    ),
);

void main() {
  test('Unix resumes automatic installation of the same ID after failed check recovers', () async {
    final platform = _AutomaticPlatform()..visible = false;
    final owner = _readyOwner();
    final port = owner.port as _Port;
    final ready = port.projected;
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: FakeStore(),
      epoch: 'owner',
      capabilities: PlatformCapabilities.unixDesktop,
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    for (final phase in [UpdateState.failed, UpdateState.checking]) {
      port.projected = UpdateSnapshot(
        currentVersion: '0.1.0',
        state: phase,
        mode: UpdateMode.automatic,
        policyGeneration: 7,
        preparedVersion: '0.2.0',
        preparedId: _preparedId,
        preparedAuthority: 'automatic',
      );
      await owner.refresh();
      await settleEvents();
      expect(platform.reservations, isEmpty);
    }
    port.projected = ready;
    await owner.refresh();
    await settleEvents();
    expect(platform.reservations, [('0.2.0', _preparedId, 7)]);
    expect(platform.begins, 1);
  });
  for (final reply in [true, false, StateError('Begin failed')]) {
    test(
      'late automatic begin response ($reply) cannot retry a user exit that already failed',
      () async {
        final beginning = Completer<bool>();
        final platform = _AutomaticPlatform()..beginResult = beginning;
        final writes = Completer<void>();
        final store = FakeStore()..write = writes;
        final owner = _readyOwner();
        final runtime = RuntimeCoordinator(
          platform: platform,
          store: store,
          epoch: 'owner',
        );
        final capability = FakeCapability();
        runtime.register(capability);
        addTearDown(platform.controller.close);
        addTearDown(owner.dispose);
        addTearDown(runtime.dispose);
        await runtime.start();
        runtime.bindAutomaticUpdates(owner, () => null);
        await owner.start();
        platform.emit('closeRequested');
        await settleEvents();
        expect(platform.begins, 1);
        platform.trayIntent = false;
        platform.emit('trayExit');
        await settleEvents();
        expect(runtime.state, RuntimeState.shuttingDown);
        platform.tray = false;
        platform.emit('trayLost');
        expect(await platform.restore(), isFalse);
        expect(platform.visible, isFalse);
        expect(runtime.window, WindowState.trayHidden);
        writes.completeError(StateError('Write drain failed'));
        await settleEvents();
        expect(runtime.state, RuntimeState.shutdownBlocked);
        expect(platform.visible, isTrue);
        expect(runtime.window, WindowState.visible);
        expect(runtime.trayAvailable, isFalse);
        expect(platform.recoveries, 0);
        final callsBeforeReply = (platform.snapshots, platform.cancels);
        store.write = null;
        if (reply is bool) {
          beginning.complete(reply);
        } else {
          beginning.completeError(reply);
        }
        await settleEvents();
        expect(runtime.state, RuntimeState.shutdownBlocked);
        expect((platform.snapshots, platform.cancels), callsBeforeReply);
        expect(platform.exits, 0);
        expect(capability.calls.where((name) => name == 'dispose'), isEmpty);
        await runtime.requestExit();
        expect(runtime.state, RuntimeState.terminated);
        expect(platform.trayIntent, isFalse);
      },
    );
  }
  test('hidden update waits for all admitted work and retries on a new native fact', () async {
    final platform = _AutomaticPlatform()..allowed = false;
    final store = FakeStore();
    final owner = _readyOwner();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    final closeSsh = runtime.updateActivity.begin(UpdateBlocker.connection);
    final closeDialog = runtime.updateActivity.begin(UpdateBlocker.dialog);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    await owner.start();
    platform.emit('closeRequested');
    await settleEvents();
    expect(platform.reservations, isEmpty);
    expect(runtime.automaticUpdateWait.value, UpdateBlocker.connection);
    closeSsh();
    await settleEvents();
    expect(platform.reservations, isEmpty);
    expect(runtime.automaticUpdateWait.value, UpdateBlocker.dialog);
    closeDialog();
    await settleEvents();
    expect(platform.reservations, [('0.2.0', _preparedId, 7)]);
    expect(platform.begins, 0);
    expect(runtime.admitsNewWork, isTrue);
    expect(store.admitted, isTrue);
    platform.emit('trayReady');
    await settleEvents();
    expect(platform.reservations, hasLength(1));
    platform.allowed = true;
    platform.emit('updateSessionChanged');
    await settleEvents();
    expect(platform.reservations, hasLength(2));
    expect(platform.begins, 1);
    expect(platform.activationClosed, isTrue);
    expect(store.closed, isTrue);
    expect(platform.exited, isTrue);
  });

  test('snapshot retains a WTS transition before its event arrives', () async {
    final pending = Completer<bool>();
    final platform = _AutomaticPlatform()..beginResult = pending;
    final owner = _readyOwner();
    final store = FakeStore();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    await owner.start();
    platform.emit('closeRequested');
    await settleEvents();
    expect(platform.begins, 1);
    platform
      ..exitLatch = false
      ..trayIntent = false
      ..beginResult = null
      ..seq = platform.seq + 1
      ..updateSessionRevision = platform.seq;
    pending.complete(false);
    await settleEvents();
    expect(platform.begins, 2);
    expect(platform.exits, 1);
    platform.emit(
      'updateSessionChanged',
      sequence: platform.updateSessionRevision,
    );
    await settleEvents();
    expect(platform.begins, 2);
  });

  test('a change of admission inputs retries cancellation before it reserves again', () async {
    final platform = _AutomaticPlatform()
      ..reserveFails = true
      ..cancelFails = true;
    final owner = _readyOwner();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: FakeStore(),
      epoch: 'owner',
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    await owner.start();
    platform.emit('closeRequested');
    await settleEvents();
    expect(platform.cancels, 1);
    expect(platform.reservations, hasLength(1));
    expect(runtime.automaticUpdateWait.value, UpdateBlocker.unknown);
    expect(runtime.admitsNewWork, isTrue);
    platform
      ..cancelFails = false
      ..reserveFails = false;
    platform.emit('updateSessionChanged');
    await settleEvents();
    expect(platform.cancels, 2);
    expect(platform.reservations, hasLength(2));
    expect(platform.begins, 1);
    expect(platform.exits, 1);
  });

  for (final beginning in [false, true]) {
    test(
      'timeout cancels a lost ${beginning ? 'begin' : 'reserve'} response',
      () async {
        final pending = Completer<bool>();
        final platform = _AutomaticPlatform();
        if (beginning) {
          platform.beginResult = pending;
        } else {
          platform.reserveResult = pending;
        }
        final owner = _readyOwner();
        final runtime = RuntimeCoordinator(
          platform: platform,
          store: FakeStore(),
          epoch: 'owner',
          shutdownTimeout: const Duration(milliseconds: 40),
        );
        addTearDown(platform.controller.close);
        addTearDown(owner.dispose);
        addTearDown(runtime.dispose);
        await runtime.start();
        runtime.bindAutomaticUpdates(owner, () => null);
        await owner.start();
        platform.emit('closeRequested');
        await settleEvents();
        final admission = runtime.updateActivity.pendingAdmission!;
        if (!beginning) {
          platform.emit('trayOpen');
          await settleEvents();
          expect(platform.visible, isTrue);
        }
        expect(await admission, isTrue);
        pending.complete(true);
        await settleEvents();
        expect(platform.trayIntent, isFalse);
        expect(platform.begins, beginning ? 1 : 0);
        expect(platform.exits, 0);
        expect(runtime.admitsNewWork, isTrue);
      },
    );
  }

  for (final readSnapshot in [false, true]) {
    test(
      'WTS ${readSnapshot ? 'snapshot' : 'event'} clears a lost begin after the first cancel fails',
      () async {
        final pending = Completer<bool>();
        final platform = _AutomaticPlatform()
          ..beginResult = pending
          ..cancelFails = true;
        final store = FakeStore();
        final owner = _readyOwner();
        final runtime = RuntimeCoordinator(
          platform: platform,
          store: store,
          epoch: 'owner',
          shutdownTimeout: const Duration(milliseconds: 40),
        );
        addTearDown(platform.controller.close);
        addTearDown(owner.dispose);
        addTearDown(runtime.dispose);
        await runtime.start();
        runtime.bindAutomaticUpdates(owner, () => null);
        await owner.start();
        platform.emit('closeRequested');
        await settleEvents();
        expect(await runtime.updateActivity.pendingAdmission!, isTrue);
        expect(platform.exitLatch, isTrue);
        expect(platform.cancels, 1);
        platform
          ..cancelFails = false
          ..allowed = false;
        if (readSnapshot) {
          platform.updateSessionRevision = platform.seq + 1;
          platform.emit('trayReady', sequence: platform.seq + 2);
        } else {
          platform.emit('updateSessionChanged');
        }
        await settleEvents();
        pending.complete(true);
        await settleEvents();
        expect(platform.cancels, 2);
        expect(platform.exitLatch, isFalse);
        expect(platform.begins, 1);
        expect(platform.reservations, hasLength(2));
        expect(platform.exits, 0);
        expect(runtime.state, RuntimeState.running);
        expect(runtime.admitsNewWork, isTrue);
        expect(store.admitted, isTrue);
      },
    );
  }

  for (final cancelFails in [false, true]) {
    test(
      'lost begin with ${cancelFails ? 'cancel' : 'snapshot'} failure preserves newly admitted work',
      () async {
        final pending = Completer<bool>();
        final platform = _AutomaticPlatform()..beginResult = pending;
        final store = FakeStore();
        final owner = _readyOwner();
        final runtime = RuntimeCoordinator(
          platform: platform,
          store: store,
          epoch: 'owner',
          shutdownTimeout: const Duration(milliseconds: 40),
        );
        addTearDown(platform.controller.close);
        addTearDown(owner.dispose);
        addTearDown(runtime.dispose);
        await runtime.start();
        runtime.bindAutomaticUpdates(owner, () => null);
        await owner.start();
        platform.emit('closeRequested');
        await settleEvents();
        final admission = runtime.updateActivity.pendingAdmission!;
        platform
          ..cancelFails = cancelFails
          ..snapshotFails = !cancelFails;
        expect(await admission, isTrue);
        expect(platform.exitLatch, cancelFails);
        expect(platform.cancels, 1);
        final release = runtime.updateActivity.begin(UpdateBlocker.connection);
        platform
          ..cancelFails = false
          ..snapshotFails = false;
        await settleEvents();
        pending.complete(true);
        await settleEvents();
        expect(platform.cancels, 2);
        expect(platform.exitLatch, isFalse);
        expect(platform.exits, 0);
        expect(runtime.state, RuntimeState.running);
        expect(runtime.automaticUpdateWait.value, UpdateBlocker.connection);
        expect(store.admitted, isTrue);
        platform.allowed = false;
        release();
      },
    );
  }

  test('user opening retries a failed preliminary cancellation and keeps the owner', () async {
    final pending = Completer<bool>();
    final platform = _AutomaticPlatform()..beginResult = pending;
    final owner = _readyOwner();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: FakeStore(),
      epoch: 'owner',
      shutdownTimeout: const Duration(milliseconds: 40),
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    await owner.start();
    platform.emit('closeRequested');
    await settleEvents();
    final admission = runtime.updateActivity.pendingAdmission!;
    platform.cancelFails = true;
    expect(await admission, isTrue);
    expect(platform.exitLatch, isTrue);
    expect(platform.cancels, 1);
    platform
      ..cancelFails = false
      ..deferredOpen = true;
    platform.emit('activationRequested', sequence: platform.seq + 2);
    await settleEvents();
    expect(platform.cancels, 2);
    expect(runtime.window, WindowState.visible);
    pending.complete(true);
    await settleEvents();
    expect(platform.exits, 0);
    expect(platform.reservations, hasLength(1));
  });

  testWidgets(
    'cleanup recovery cancels and shows the window even when the tray is lost',
    (tester) async {
      final platform = _AutomaticPlatform()..cancelFails = true;
      final writes = Completer<void>();
      final store = FakeStore()..write = writes;
      final owner = _readyOwner();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      addTearDown(platform.controller.close);
      addTearDown(owner.dispose);
      addTearDown(runtime.dispose);
      await runtime.start();
      runtime.bindAutomaticUpdates(owner, () => null);
      await owner.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: RuntimeView(runtime: runtime),
        ),
      );
      platform.emit('closeRequested');
      await tester.pump();
      expect(runtime.state, RuntimeState.shuttingDown);
      platform.tray = false;
      platform.emit('trayLost');
      await tester.pump();
      expect(runtime.window, WindowState.trayHidden);
      writes.completeError(StateError('Write drain failed'));
      await tester.pump();
      expect(runtime.state, RuntimeState.shutdownBlocked);
      expect(platform.recoveries, 1);
      expect(platform.trayIntent, isFalse);
      expect(platform.visible, isTrue);
      expect(runtime.window, WindowState.visible);
      store.write = null;
      await tester.tap(find.text('Повторить завершение'));
      await tester.pump();
      expect(platform.exits, 1);
      expect(platform.cancels, 0);
    },
  );

  test(
    'opening while reservation awaits native keeps the current owner alive',
    () async {
      final response = Completer<bool>();
      final platform = _AutomaticPlatform()..reserveResult = response;
      final store = FakeStore();
      final owner = _readyOwner();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      addTearDown(platform.controller.close);
      addTearDown(owner.dispose);
      addTearDown(runtime.dispose);
      await runtime.start();
      runtime.bindAutomaticUpdates(owner, () => null);
      await owner.start();
      platform.emit('closeRequested');
      await settleEvents();
      expect(runtime.admitsNewWork, isFalse);
      expect(runtime.acceptsOperations, isTrue);
      final admission = runtime.updateActivity.pendingAdmission!;
      platform.emit('activationRequested');
      await settleEvents();
      response.complete(true);
      expect(await admission, isTrue);
      await settleEvents();
      expect(platform.cancels, 1);
      expect(platform.begins, 0);
      expect(platform.visible, isTrue);
      expect(runtime.admitsNewWork, isTrue);
      expect(store.closed, isFalse);
    },
  );

  test('cleanup retry clears uncertain automatic intent before exit', () async {
    final platform = _AutomaticPlatform()..recoverFails = true;
    final store = FakeStore()..failWrites = true;
    final owner = _readyOwner();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    addTearDown(platform.controller.close);
    addTearDown(owner.dispose);
    addTearDown(runtime.dispose);
    await runtime.start();
    runtime.bindAutomaticUpdates(owner, () => null);
    await owner.start();
    platform.emit('closeRequested');
    await settleEvents();
    expect(runtime.state, RuntimeState.shutdownBlocked);
    expect(platform.visible, isFalse);
    expect(runtime.window, WindowState.trayHidden);
    expect(platform.recoveries, 1);
    expect(platform.cancels, 0);
    expect(platform.exits, 0);
    store.failWrites = false;
    await runtime.requestExit();
    expect(runtime.state, RuntimeState.terminated);
    expect(platform.cancels, 1);
    expect(platform.trayIntent, isFalse);
    expect(platform.exits, 1);
    expect(platform.begins, 1);
  });

  testWidgets(
    'navigator counts direct dialog routes through replacement and removal',
    (tester) async {
      final activity = UpdateActivity();
      final observer = UpdateDialogObserver(activity);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [observer],
          home: const SizedBox(),
        ),
      );
      final state = navigator.currentState!;
      DialogRoute<void> route() => DialogRoute<void>(
        context: state.context,
        builder: (_) => const Text('Файловый источник журнала'),
      );
      final source = route();
      unawaited(state.push(source));
      await tester.pumpAndSettle();
      expect(activity.blocker, UpdateBlocker.dialog);
      final inner = route();
      unawaited(state.push(inner));
      await tester.pumpAndSettle();
      state.removeRoute(inner);
      final replacement = route();
      state.replace(oldRoute: source, newRoute: replacement);
      await tester.pumpAndSettle();
      expect(activity.blocker, UpdateBlocker.dialog);
      state.pop();
      await tester.pumpAndSettle();
      expect(activity.blocker, isNull);
      await tester.pumpWidget(const SizedBox());
      observer.dispose();
      activity.dispose();
    },
  );
  testWidgets(
    'hidden journal file editor postpones restart until cancellation',
    (tester) async {
      final journal = JournalHarness();
      final platform = _AutomaticPlatform()..allowed = false;
      final store = FakeStore();
      final owner = _readyOwner();
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      final observer = UpdateDialogObserver(runtime.updateActivity);
      addTearDown(journal.dispose);
      addTearDown(platform.controller.close);
      addTearDown(owner.dispose);
      addTearDown(runtime.dispose);
      addTearDown(observer.dispose);
      await runtime.start();
      runtime.bindAutomaticUpdates(owner, () => null);
      await owner.start();
      await journal.owner.start();
      await tester.pumpWidget(journal_ui.screen(journal, observer: observer));
      await tester.tap(find.text('Добавить файл'));
      await tester.pumpAndSettle();
      await tester.enterText(
        journal_ui.field('Абсолютный путь на сервере'),
        '/var/log/service.log',
      );
      platform.emit('closeRequested');
      await tester.pumpAndSettle();
      expect(platform.visible, isFalse);
      expect(platform.reservations, isEmpty);
      expect(runtime.automaticUpdateWait.value, UpdateBlocker.dialog);
      expect(find.text('/var/log/service.log'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(platform.visible, isFalse);
      expect(platform.reservations, [('0.2.0', _preparedId, 7)]);
      expect(platform.begins, 0);
      expect(store.closed, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('current version status is retained by the server workspace', (
    tester,
  ) async {
    final platform = FakePlatform()..release.value = '7.6.4325';
    final store = FakeStore();
    final runtime = RuntimeCoordinator(
      platform: platform,
      store: store,
      epoch: 'owner',
    );
    addTearDown(runtime.dispose);
    addTearDown(platform.controller.close);
    await runtime.start();
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.light,
        home: RuntimeView(runtime: runtime),
      ),
    );
    final status = tester
        .widget<FoundationShell>(find.byType(FoundationShell))
        .status!;
    final h = FeatureHarness();
    final id = await h.create();
    h.repository.state.profiles[id]!.displayName = 'Synthetic server';
    final controller = ProfileController(
      operations: h.operations,
      actor: h.actors.ui,
      newId: h.newId,
      changes: h.connections.changes,
    );
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: ProfileViewPanel(
            controller: controller,
            pickKey: () async => null,
            applicationStatus: status,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Версия ServerDeck'), findsOneWidget);
      expect(find.text('7.6.4325'), findsOneWidget);
      await tester.tap(find.text('Synthetic server'));
      await tester.pumpAndSettle();
      expect(find.text('7.6.4325'), findsOneWidget);
      expect(store.opens, 1);
      expect(h.sessions, isEmpty);
    } finally {
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      final closing = h.dispose();
      await tester.pump();
      await closing;
    }
  });
  testWidgets(
    'updates and MCP remain reachable in the same global settings owner',
    (tester) async {
      final h = FeatureHarness();
      final settings = McpSettingsController(
        owner: h.grants,
        actor: h.actors.ui,
        retryTransport: () async {},
        transportError: () => null,
        poll: false,
      );
      final port = _Port();
      final updates = UpdateOwner(port: port, currentVersion: '0.1.0');
      addTearDown(settings.dispose);
      addTearDown(updates.dispose);
      try {
        await updates.start();
        await tester.pumpWidget(
          MaterialApp(
            theme: BrandTheme.light,
            home: Scaffold(
              body: ApplicationSettingsView(updates: updates, mcp: settings),
            ),
          ),
        );
        expect(find.text('Synthetic release notes'), findsOneWidget);
        await tester.tap(find.text('MCP'));
        await tester.pumpAndSettle();
        expect(find.text('Доступ MCP'), findsOneWidget);
        expect(find.text('Разрешить MCP'), findsOneWidget);
        await tester.tap(find.text('Обновления'));
        await tester.pumpAndSettle();
        expect(find.text('Synthetic release notes'), findsOneWidget);
        expect(port.downloads, 0);
        expect(h.repository.state.grants, isEmpty);
      } finally {
        await tester.pumpWidget(const SizedBox());
        final cleanup = h.dispose();
        await tester.pump();
        await cleanup;
      }
    },
  );
  testWidgets(
    'automatic readiness allows explicit restart with the confirmed package',
    (tester) async {
      final platform = FakePlatform(), store = FakeStore();
      const prepared = '20000000-0000-4000-8000-000000000001';
      UpdateSnapshot automaticReady({
        String? code,
        String preparedId = prepared,
        UpdateOutcome? handoff,
      }) => UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.automatic,
        state: UpdateState.ready,
        policyGeneration: 1,
        preparedVersion: '0.2.0',
        preparedId: preparedId,
        preparedAuthority: 'automatic',
        code: code,
        lastCheckOutcome: handoff,
      );
      final port = _Port()..projected = automaticReady(code: 'STORAGE_IO');
      final updates = UpdateOwner(
        port: port,
        currentVersion: '0.1.0',
        schedule: (_, _) => () {},
      );
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      );
      addTearDown(runtime.dispose);
      addTearDown(platform.controller.close);
      addTearDown(updates.dispose);
      await runtime.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: RuntimeView(runtime: runtime, updates: updates),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ошибка обновления'), findsNothing);
      expect(find.text('Перезапустить'), findsOneWidget);
      port.projected = automaticReady(
        handoff: const UpdateOutcome(
          'failed',
          '0.2.0',
          'CANCELLED',
          100000,
          stage: 'handoff',
        ),
      );
      await updates.refresh();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Перезапустить'));
      await tester.pumpAndSettle();
      expect(find.byType(ApplicationSettingsView), findsNothing);
      expect(find.text('Обновить до 0.2.0 и перезапустить?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(platform.restartRequests, 0);
      await tester.tap(find.text('Настройки приложения'));
      await tester.pumpAndSettle();
      expect(find.byType(ApplicationSettingsView), findsOneWidget);
      expect(find.text('Установка обновления не началась'), findsOneWidget);
      expect(
        find.text('Разрешение на автоматическое обновление изменилось.'),
        findsOneWidget,
      );
      expect(
        find.text('Выпуск готов к автоматическому применению.'),
        findsOneWidget,
      );
      final restart = find.text('Обновить и перезапустить');
      expect(restart, findsOneWidget);
      await tester.ensureVisible(restart);
      await tester.tap(restart);
      await tester.pumpAndSettle();
      expect(find.text('Обновить до 0.2.0 и перезапустить?'), findsOneWidget);
      expect(platform.restartRequests, 0);
      port.projected = automaticReady(
        preparedId: '20000000-0000-4000-8000-000000000002',
      );
      await updates.refresh();
      await tester.pumpAndSettle();
      await tester.tap(restart.last);
      await tester.pumpAndSettle();
      expect(platform.restartRequests, 0);
      expect(
        find.textContaining('Готовность выбранного выпуска изменилась'),
        findsOneWidget,
      );
      for (final revoked in [false, true]) {
        port.failSnapshot = true;
        await updates.refresh();
        await tester.pumpAndSettle();
        expect(updates.snapshot.mode, UpdateMode.automatic);
        expect(updates.snapshot.preparedId, isNull);
        expect(restart, findsNothing);
        expect(
          find.text('Выпуск готов к автоматическому применению.'),
          findsNothing,
        );
        expect(find.text('Повторить чтение состояния'), findsOneWidget);
        port
          ..failSnapshot = false
          ..projected = revoked
              ? const UpdateSnapshot(
                  currentVersion: '0.1.0',
                  mode: UpdateMode.manual,
                )
              : automaticReady();
        await updates.refresh();
        await tester.pumpAndSettle();
        expect(
          find.text('Выпуск готов к автоматическому применению.'),
          revoked ? findsNothing : findsOneWidget,
        );
      }
      Future<void> confirmRestart() async {
        await tester.ensureVisible(restart);
        await tester.tap(restart);
        await tester.pumpAndSettle();
      }

      platform.acceptRestart = false;
      port.projected = automaticReady();
      await updates.refresh();
      await tester.pumpAndSettle();
      await confirmRestart();
      final beforeRefusalRead = port.reads;
      await tester.tap(restart.last);
      await tester.pumpAndSettle();
      expect(port.reads, greaterThan(beforeRefusalRead));
      expect(restart, findsOneWidget);
      expect(store.closed, isFalse);

      await confirmRestart();
      port.projected = automaticReady(
        preparedId: '20000000-0000-4000-8000-000000000002',
      );
      await tester.tap(restart.last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Готовность выбранного выпуска изменилась'),
        findsOneWidget,
      );
      expect(store.closed, isFalse);

      for (final unreadable in [true, false]) {
        port.projected = automaticReady();
        await updates.refresh();
        await tester.pumpAndSettle();
        await confirmRestart();
        port
          ..failSnapshot = unreadable
          ..projected = const UpdateSnapshot(
            currentVersion: '0.1.0',
            mode: UpdateMode.notify,
          );
        await tester.tap(restart.last);
        await tester.pumpAndSettle();
        expect(restart, findsNothing);
        expect(find.text('Установщик проверен'), findsNothing);
        expect(
          find.textContaining(
            unreadable
                ? 'Не удалось прочитать состояние пакета'
                : 'Готовность выбранного выпуска изменилась',
          ),
          findsOneWidget,
        );
        expect(store.closed, isFalse);
        port.failSnapshot = false;
      }

      platform.acceptRestart = true;
      port.projected = automaticReady();
      await updates.refresh();
      await tester.pumpAndSettle();
      await confirmRestart();
      await tester.tap(restart.last);
      await tester.pumpAndSettle();
      expect(platform.restartRequests, 5);
      expect(platform.restartVersion, '0.2.0');
      expect(platform.restartPreparedId, prepared);
      expect(store.closed, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'only application settings open updates and the route retires on runtime exit',
    (tester) async {
      final h = MonitoringHarness();
      addTearDown(h.dispose);
      h.add(1, connected: true);
      h.port.holdCollections = true;
      final platform = FakePlatform()..release.value = '7.6.4325';
      final store = FakeStore()..failOpen = true;
      final port = _Port();
      final updates = UpdateOwner(port: port, currentVersion: '0.1.0');
      final runtime = RuntimeCoordinator(
        platform: platform,
        store: store,
        epoch: 'owner',
      )..register(updates);
      addTearDown(runtime.dispose);
      addTearDown(platform.controller.close);
      await runtime.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: RuntimeView(
            runtime: runtime,
            updates: updates,
            monitoring: h.owner,
          ),
        ),
      );
      expect(port.reads, 0);
      expect(find.text('7.6.4325'), findsOneWidget);
      expect(find.text('Настройки приложения'), findsNothing);
      store.failOpen = false;
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(port.reads, 1);
      expect(find.text('7.6.4325'), findsOneWidget);
      expect(find.text('0.2.0'), findsNothing);
      expect(h.port.collected, hasLength(1));
      expect(find.text('Доступно обновление'), findsNothing);
      expect(find.text('Перезапустить'), findsNothing);
      expect(find.text('Обновления'), findsNothing);
      await tester.tap(find.text('Настройки приложения'));
      await tester.pumpAndSettle();
      expect(find.byType(ApplicationSettingsView), findsOneWidget);
      expect(h.owner.active, isTrue);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ApplicationSettingsView), findsNothing);
      expect(h.port.cancelled, 0);
      expect(h.port.collected, hasLength(1));
      expect(find.text('Доступно обновление'), findsNothing);
      expect(find.text('Перезапустить'), findsNothing);
      expect(find.text('Обновления'), findsNothing);
      await tester.tap(find.text('Настройки приложения'));
      await tester.pumpAndSettle();
      expect(find.textContaining('0.1.0'), findsWidgets);
      expect(find.text('Synthetic release notes'), findsOneWidget);
      expect(port.downloads, 0);
      await runtime.requestExit();
      await tester.pumpAndSettle();
      expect(runtime.state, RuntimeState.terminated);
      expect(h.owner.active, isFalse);
      expect(find.text('Synthetic release notes'), findsNothing);
      expect(port.downloads, 0);
      expect(port.checks, 0);
    },
  );
}
