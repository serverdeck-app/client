import 'dart:async';

import 'package:flutter/foundation.dart';

import 'capability.dart';
import 'native_platform.dart';
import 'platform_ports.dart';
import 'update_activity.dart';
import '../updates/update_owner.dart';

enum RuntimeState {
  starting,
  running,
  storageBlocked,
  shuttingDown,
  shutdownBlocked,
  terminated,
}

class RuntimeCoordinator extends ChangeNotifier {
  RuntimeCoordinator({
    required this.platform,
    required this.store,
    required this.epoch,
    this.shutdownTimeout = const Duration(seconds: 10),
    this.capabilities = PlatformCapabilities.windows,
  }) {
    addListener(scheduleAutomaticUpdate);
    updateActivity.addListener(scheduleAutomaticUpdate);
  }
  final RuntimePlatform platform;
  final RuntimeStore store;
  final String epoch;
  final Duration shutdownTimeout;
  final PlatformCapabilities capabilities;
  final List<RuntimeCapability> _capabilities = [];
  final Map<String, Future<void>> _steps = {};
  StreamSubscription<PlatformEvent>? _subscription;
  Future<void> _events = Future.value();
  Future<void>? _shutdown, _startup;
  int _seq = 0;
  RuntimeState state = RuntimeState.starting;
  WindowState window = WindowState.visible;
  bool trayAvailable = false;
  String? error;
  bool openingBusy = false;
  bool get acceptsOperations => state == RuntimeState.running;
  bool get admitsNewWork => acceptsOperations && !_reservingAutomatic;
  final updateActivity = UpdateActivity();
  UpdateOwner? _automaticOwner;
  UpdateBlocker? Function()? _ownerBlocker;
  bool _reservingAutomatic = false;
  bool _automaticCleanup = false;
  bool _cancelBeforeExit = false;
  bool _evaluateScheduled = false, _disposed = false;
  int _nativeRevision = 0, _sessionRevision = 0, _openingSeq = 0;
  (String, String, int, int, int)? _attemptedAutomatic;
  ((String, String, int)?, int, int)? _attemptedCancellation;
  final automaticUpdateWait = ValueNotifier<UpdateBlocker?>(null);

  AutomaticUpdatePlatform? get _automaticPlatform {
    final Object candidate = platform;
    return candidate is AutomaticUpdatePlatform ? candidate : null;
  }

  void bindAutomaticUpdates(
    UpdateOwner owner,
    UpdateBlocker? Function() ownerBlocker,
  ) {
    if (identical(_automaticOwner, owner)) return;
    _automaticOwner?.removeListener(scheduleAutomaticUpdate);
    _automaticOwner = owner;
    _ownerBlocker = ownerBlocker;
    owner.addListener(scheduleAutomaticUpdate);
    scheduleAutomaticUpdate();
  }

  (String, String, int)? get _automaticTarget {
    final owner = _automaticOwner;
    if (owner == null || !owner.canRestart) return null;
    final snapshot = owner.snapshot;
    if (snapshot.preparedAuthority != 'automatic') return null;
    if (capabilities == PlatformCapabilities.unixDesktop &&
        snapshot.state != UpdateState.ready)
      return null;
    return (
      snapshot.preparedVersion!,
      snapshot.preparedId!,
      snapshot.policyGeneration,
    );
  }

  UpdateBlocker? _automaticBlocker() {
    if (!acceptsOperations || _ownerBlocker == null)
      return UpdateBlocker.unknown;
    if (window != WindowState.trayHidden || !trayAvailable) {
      return UpdateBlocker.window;
    }
    final owner = _ownerBlocker!();
    final activity = updateActivity.blocker;
    if (owner == null) return activity;
    if (activity == null) return owner;
    return owner.index < activity.index ? owner : activity;
  }

  void scheduleAutomaticUpdate() {
    if (_evaluateScheduled || _disposed || _automaticOwner == null) return;
    _evaluateScheduled = true;
    scheduleMicrotask(() {
      _evaluateScheduled = false;
      if (!_disposed) unawaited(_evaluateAutomaticUpdate());
    });
  }

  Future<void> _evaluateAutomaticUpdate() async {
    final target = _automaticTarget;
    final native = _automaticPlatform;
    if (_reservingAutomatic || _automaticCleanup) return;
    final inputs = (target, updateActivity.revision, _nativeRevision);
    if (_cancelBeforeExit && native != null && acceptsOperations) {
      automaticUpdateWait.value = UpdateBlocker.unknown;
      if (_attemptedCancellation == inputs) return;
      _reservingAutomatic = true;
      updateActivity.closeAdmission();
      try {
        await _reconcileAutomaticIntent(native, inputs);
      } finally {
        _resumeAutomaticAdmission();
      }
      return;
    }
    if (target == null || native == null) {
      if (capabilities == PlatformCapabilities.unixDesktop)
        _attemptedAutomatic = null;
      automaticUpdateWait.value = null;
      return;
    }
    final reason = _automaticBlocker();
    automaticUpdateWait.value = reason;
    if (reason != null || _restartRequest != null || _cancelBeforeExit) return;

    final (version, preparedId, generation) = target;
    final attempt = (
      version,
      preparedId,
      generation,
      updateActivity.revision,
      _nativeRevision,
    );
    if (_attemptedAutomatic == attempt) {
      automaticUpdateWait.value = UpdateBlocker.unknown;
      return;
    }
    _attemptedAutomatic = attempt;
    // Close admission before crossing the method channel.
    _reservingAutomatic = true;
    updateActivity.closeAdmission();
    try {
      final reserved = await native
          .reserveAutomaticUpdate(version, preparedId, generation)
          .timeout(shutdownTimeout);
      if (!reserved) return;
      if (_disposed ||
          _automaticTarget != target ||
          _automaticBlocker() != null) {
        await _cancelAutomaticIntent(native);
        return;
      }
      final accepted = await native.beginAutomaticShutdown().timeout(
        shutdownTimeout,
      );
      if (_disposed) {
        await _cancelAutomaticIntent(native);
        return;
      }
      if (!acceptsOperations) return;
      if (!accepted) {
        await _snapshot(automaticReconciliation: true);
        return;
      }
      _automaticCleanup = true;
      await requestExit();
    } catch (_) {
      if (!_disposed && acceptsOperations) {
        _cancelBeforeExit = true;
        await _reconcileAutomaticIntent(native, inputs);
      }
    } finally {
      _resumeAutomaticAdmission();
    }
  }

  void _resumeAutomaticAdmission() {
    _reservingAutomatic = false;
    updateActivity.resolveAdmission(acceptsOperations && !_disposed);
    scheduleAutomaticUpdate();
  }

  Future<void> _reconcileAutomaticIntent(
    AutomaticUpdatePlatform native,
    ((String, String, int)?, int, int) inputs,
  ) async {
    _attemptedCancellation = inputs;
    try {
      // These RPCs are dispatched in order on the Windows window thread.
      // An acknowledged cancel also fences a request whose reply timed out.
      await _cancelAutomaticIntent(native, resumeOwner: true);
      if (acceptsOperations && !_disposed) {
        await _snapshot(automaticReconciliation: true);
      }
    } catch (_) {
      // Reconcile on a new input or before completing an explicit exit.
      if (acceptsOperations) _cancelBeforeExit = true;
    }
  }

  Future<void> _cancelAutomaticIntent(
    AutomaticUpdatePlatform native, {
    bool resumeOwner = false,
  }) async {
    await native
        .cancelAutomaticUpdate(resumeOwner: resumeOwner)
        .timeout(shutdownTimeout);
    _cancelBeforeExit = false;
  }

  bool updateRestartRequested = false;
  Future<bool>? _restartRequest;
  (String, String)? _restartTarget;

  Future<bool> requestUpdateRestart(String version, String preparedId) {
    final target = (version, preparedId);
    if (_restartRequest != null)
      return target == _restartTarget ? _restartRequest! : Future.value(false);
    if (!admitsNewWork || _cancelBeforeExit) return Future.value(false);
    _restartTarget = target;
    return _restartRequest = _requestUpdateRestart(version, preparedId)
        .whenComplete(() {
          _restartRequest = null;
          _restartTarget = null;
          scheduleAutomaticUpdate();
        });
  }

  Future<bool> _requestUpdateRestart(String version, String preparedId) async {
    bool accepted;
    try {
      accepted = await platform.requestUpdateRestart(version, preparedId);
    } catch (_) {
      accepted = false;
    }
    if (!accepted) return false;
    updateRestartRequested = true;
    await requestExit();
    return true;
  }

  void register(RuntimeCapability capability) {
    if (state != RuntimeState.starting ||
        _startup != null ||
        _capabilities.any((c) => c.id == capability.id)) {
      throw StateError('Capability registration is closed or id is duplicated');
    }
    _capabilities.add(capability);
  }

  Future<void> start() {
    return _startup ??= _start();
  }

  Future<void> _start() async {
    _subscription = platform.events.listen((event) {
      _events = _events.then((_) => _event(event)).catchError((Object _) {
        error = 'Ошибка связи с платформой';
        notifyListeners();
      });
    });
    try {
      await _snapshot();
      if (state != RuntimeState.starting) return;
      await retryOpen();
    } catch (_) {
      if (state == RuntimeState.starting) {
        state = RuntimeState.storageBlocked;
        error = 'Не удалось инициализировать приложение';
        notifyListeners();
      }
    }
  }

  Future<void>? _opening;
  Future<void> retryOpen() {
    if (state != RuntimeState.starting &&
        state != RuntimeState.storageBlocked) {
      return Future.value();
    }
    if (_opening != null) return _opening!;
    _opening = _open().whenComplete(() => _opening = null);
    return _opening!.then((_) => _snapshot());
  }

  Future<void> _open() async {
    try {
      await store.open();
      if (state == RuntimeState.starting ||
          state == RuntimeState.storageBlocked) {
        state = RuntimeState.running;
        openingBusy = false;
        error = null;
      } else {
        // Shutdown may have closed admission while native/Isar open awaited.
        store.stopAdmission();
      }
    } catch (failure) {
      if (state == RuntimeState.starting ||
          state == RuntimeState.storageBlocked) {
        state = RuntimeState.storageBlocked;
        openingBusy = failure is DesktopBusy;
        error = openingBusy
            ? 'Дождитесь завершения обновления или закройте другой экземпляр ServerDeck и повторите открытие.'
            : failure is BundleMismatch
            ? 'Версии файлов приложения не совпадают. Восстановите комплект из одного архива и повторите открытие. Данные сохранены.'
            : 'Не удалось открыть данные. Существующие данные сохранены.';
      }
    }
    notifyListeners();
  }

  Future<void> _snapshot({bool automaticReconciliation = false}) async {
    final read = platform.snapshot(runtimeState: state.name);
    final value = await (automaticReconciliation
        ? read.timeout(shutdownTimeout)
        : read);
    if (_disposed || value.epoch != epoch || value.seq < _seq) return;
    _seq = value.seq;
    _setWindow(value.window, value.trayAvailable);
    _setSessionRevision(value.updateSessionRevision);
    if ((value.osEnding ||
            (value.exitRequested && !value.automaticUpdateShutdown)) &&
        (!automaticReconciliation || acceptsOperations)) {
      updateRestartRequested = !value.osEnding && value.updateRestartRequested;
      await requestExit();
    }
    notifyListeners();
  }

  void _setSessionRevision(int revision) {
    if (revision <= _sessionRevision) return;
    _sessionRevision = revision;
    _nativeRevision++;
  }

  void _setWindow(WindowState next, bool available) {
    if (window == next && trayAvailable == available) return;
    window = next;
    trayAvailable = available;
    _nativeRevision++;
  }

  Future<void> _event(PlatformEvent event) async {
    if (event.epoch != epoch || state == RuntimeState.terminated) return;
    if ((event.type == 'trayOpen' || event.type == 'activationRequested') &&
        event.seq > _openingSeq) {
      _openingSeq = event.seq;
      if (_reservingAutomatic || _cancelBeforeExit) {
        _nativeRevision++;
        scheduleAutomaticUpdate();
      }
    }
    if (event.seq <= _seq) return;
    if (event.seq != _seq + 1) {
      await _snapshot();
      if (event.seq <= _seq) return;
    }
    // Snapshot reconciles facts; irreversible exit events remain latched natively.
    if (event.seq > _seq) _seq = event.seq;
    switch (event.type) {
      case 'trayExit':
      case 'osSessionEnding':
        updateRestartRequested = false;
        await requestExit();
      case 'updateRestart':
        updateRestartRequested = true;
        await requestExit();
      case 'trayOpen':
      case 'activationRequested':
        if (await platform.restore()) {
          _setWindow(WindowState.visible, trayAvailable);
        }
      case 'closeRequested':
        final hidden = await platform.hideToTray();
        if (hidden) {
          _setWindow(WindowState.trayHidden, true);
        } else {
          final visible =
              window == WindowState.visible || await platform.restore();
          _setWindow(visible ? WindowState.visible : window, false);
        }
      case 'trayLost':
        final restored = await platform.restore();
        _setWindow(restored ? WindowState.visible : window, false);
      case 'trayReady':
        _setWindow(window, true);
      case 'updateSessionChanged':
        _setSessionRevision(event.seq);
    }
    notifyListeners();
  }

  Future<bool> revealForConsent() async {
    if (!admitsNewWork || !await platform.restore() || !admitsNewWork)
      return false;
    _setWindow(WindowState.visible, trayAvailable);
    notifyListeners();
    return true;
  }

  Future<void> retryTray() async {
    if (state == RuntimeState.terminated) return;
    final available = await platform.retryTray();
    final restored = !available && await platform.restore();
    _setWindow(restored ? WindowState.visible : window, available);
    _nativeRevision++;
    notifyListeners();
  }

  Future<void> _step(String id, Future<void> Function() action) {
    return _steps.putIfAbsent(id, () {
      return Future.sync(action).catchError((Object error, StackTrace stack) {
        _steps.remove(id);
        Error.throwWithStackTrace(error, stack);
      });
    });
  }

  Future<void> requestExit() {
    if (state == RuntimeState.terminated) return Future.value();
    if (_shutdown != null) return _shutdown!;
    state = RuntimeState.shuttingDown;
    updateActivity.resolveAdmission(false);
    store.stopAdmission();
    error = null;
    notifyListeners();
    return _shutdown = _exit().whenComplete(() => _shutdown = null);
  }

  Future<void> _cleanup() async {
    final elapsed = Stopwatch()..start();
    Future<void> stage(String id, Future<void> Function() action) {
      final remaining = shutdownTimeout - elapsed.elapsed;
      if (remaining <= Duration.zero)
        throw TimeoutException('Shutdown deadline');
      return _step(id, action).timeout(remaining);
    }

    Future<bool> allCapabilities(
      String name,
      Future<void> Function(RuntimeCapability) action,
    ) async {
      // Start all independent owners even when another one fails or stalls.
      // Retain each underlying future: timeout does not cause duplicate cleanup.
      final attempts = [
        for (final c in _capabilities) _step('${c.id}/$name', () => action(c)),
      ];
      final remaining = shutdownTimeout - elapsed.elapsed;
      final wait = remaining > Duration.zero ? remaining : Duration.zero;
      final results = await Future.wait(
        attempts.map((attempt) async {
          try {
            await attempt.timeout(wait);
            return true;
          } catch (_) {
            return false;
          }
        }),
      );
      return results.every((success) => success);
    }

    final stopped = await allCapabilities('stop', (c) => c.stopAdmission());
    final cancelled = await allCapabilities('cancel', (c) => c.cancelPending());
    final sessions = await allCapabilities(
      'sessions',
      (c) => c.closeSessions(),
    );
    final drained = await allCapabilities('drain', (c) => c.drain());
    if (!stopped || !cancelled || !sessions || !drained) {
      throw StateError('Capability cleanup incomplete');
    }
    await stage('opening', () async {
      await _opening;
      store.stopAdmission();
    });
    await stage('writes', store.finishWrites);
    if (!await allCapabilities('dispose', (c) => c.dispose())) {
      throw StateError('Capability disposal incomplete');
    }
    await stage('store', store.close);
    final native = _automaticPlatform;
    if (_cancelBeforeExit && native != null) {
      await stage('cancel-automatic', () => _cancelAutomaticIntent(native));
    }
    await stage('activation', platform.closeActivation);
    await stage('exit', platform.finishExit);
  }

  Future<void> _exit() async {
    try {
      await _cleanup();
      state = RuntimeState.terminated;
    } catch (_) {
      var restored = false;
      if (_automaticCleanup) {
        _automaticCleanup = false;
        _cancelBeforeExit = true;
        final native = _automaticPlatform;
        if (native != null) {
          try {
            restored = await native.recoverAutomaticShutdown().timeout(
              shutdownTimeout,
            );
            if (restored) _cancelBeforeExit = false;
          } catch (_) {
            // Retry must acknowledge cancellation before finishing the exit.
          }
        }
      }
      state = RuntimeState.shutdownBlocked;
      if (!capabilities.supportsTray) {
        error = 'Не удалось безопасно завершить работу. Повторите завершение.';
        notifyListeners();
        return;
      }
      error = updateRestartRequested
          ? 'Не удалось безопасно завершить работу. Повторите завершение обновления.'
          : 'Не удалось безопасно завершить работу. Повторите завершение.';
      try {
        if (!restored) {
          restored = await platform
              .restore(afterShutdownFailure: true)
              .timeout(shutdownTimeout);
        }
      } catch (_) {
        restored = false;
      }
      if (restored) {
        _setWindow(WindowState.visible, trayAvailable);
      } else {
        error = 'Не удалось безопасно завершить работу или восстановить окно. Повторите завершение.';
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _automaticOwner?.removeListener(scheduleAutomaticUpdate);
    automaticUpdateWait.dispose();
    updateActivity.dispose();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
