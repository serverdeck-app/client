import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../runtime/capability.dart';

enum UpdateState {
  idle,
  checking,
  current,
  available,
  downloading,
  verifying,
  ready,
  failed,
}

enum UpdateMode { manual, notify, automatic }

enum UpdateCheckOrigin { manual, scheduled, clockRollback, restart }

final class UpdateOffer {
  const UpdateOffer({
    required this.id,
    required this.version,
    required this.notes,
    required this.publishedUtc,
    required this.setupSize,
    required this.platform,
    required this.bootstrapAbi,
    required this.storeFormat,
    required this.compatibility,
    required this.compatibilityReason,
  });
  final String id;
  final String version, notes, platform, compatibility, compatibilityReason;
  final int publishedUtc, setupSize, bootstrapAbi, storeFormat;
}

final class UpdateOutcome {
  const UpdateOutcome(
    this.state,
    this.targetVersion,
    this.code,
    this.utc, {
    this.stage,
  });
  final String state;
  final String? targetVersion, code, stage;
  final int utc;
}

final class UpdateSnapshot {
  const UpdateSnapshot({
    required this.currentVersion,
    this.state = UpdateState.idle,
    this.mode = UpdateMode.notify,
    this.policyGeneration = 0,
    this.schedulerCode,
    this.offer,
    this.bytes = 0,
    this.total,
    this.code,
    this.lastAttempt,
    this.lastSuccess,
    this.deferredUntil,
    this.clockRecoveryUntil,
    this.lastObservedUtc,
    this.preparedVersion,
    this.preparedId,
    this.preparedAuthority,
    this.startupAttempted = false,
    this.preparedCode,
    this.lastCheckOutcome,
    this.lastOutcome,
  });
  final String currentVersion;
  final UpdateState state;
  final UpdateMode mode;
  final int policyGeneration;
  final String? schedulerCode;
  final UpdateOffer? offer;
  final int bytes;
  final int? total, lastAttempt, lastSuccess, deferredUntil, clockRecoveryUntil;
  final int? lastObservedUtc;
  final String? code;
  final bool startupAttempted;
  final String? preparedVersion, preparedCode, preparedId, preparedAuthority;
  final UpdateOutcome? lastCheckOutcome, lastOutcome;
  UpdateSnapshot withMode(UpdateMode value) => UpdateSnapshot(
    currentVersion: currentVersion,
    state: state,
    mode: value,
    policyGeneration: policyGeneration,
    schedulerCode: schedulerCode,
    offer: offer,
    bytes: bytes,
    total: total,
    code: code,
    lastAttempt: lastAttempt,
    lastSuccess: lastSuccess,
    deferredUntil: deferredUntil,
    clockRecoveryUntil: clockRecoveryUntil,
    lastObservedUtc: lastObservedUtc,
    preparedVersion: preparedVersion,
    preparedCode: preparedCode,
    preparedId: preparedId,
    preparedAuthority: preparedAuthority,
    startupAttempted: startupAttempted,
    lastCheckOutcome: lastCheckOutcome,
    lastOutcome: lastOutcome,
  );
  UpdateSnapshot _hideAutomaticPreparation() {
    if (preparedAuthority != 'automatic') return this;
    final hideReady = state == UpdateState.ready;
    return UpdateSnapshot(
      currentVersion: currentVersion,
      state: hideReady ? UpdateState.idle : state,
      mode: mode,
      policyGeneration: policyGeneration,
      schedulerCode: schedulerCode,
      offer: hideReady ? null : offer,
      bytes: hideReady ? 0 : bytes,
      total: hideReady ? null : total,
      code: code,
      lastAttempt: lastAttempt,
      lastSuccess: lastSuccess,
      deferredUntil: deferredUntil,
      clockRecoveryUntil: clockRecoveryUntil,
      lastObservedUtc: lastObservedUtc,
      lastCheckOutcome: lastCheckOutcome,
      lastOutcome: lastOutcome,
    );
  }

  bool get active => const {
    UpdateState.checking,
    UpdateState.downloading,
    UpdateState.verifying,
  }.contains(state);
  bool get hasError =>
      state == UpdateState.failed ||
      (code != null &&
          code != 'MANUAL_PENDING' &&
          code != 'AUTO_HELPER_UNSUPPORTED');

  factory UpdateSnapshot.decode(
    Map<Object?, Object?> value, {
    String expectedPlatform = 'windows-x64',
  }) {
    int number(
      String key, {
      int minimum = 0,
      int maximum = 0x7fffffffffffffff,
    }) {
      final item = value[key];
      if (item is! int || item < minimum || item > maximum) {
        throw const FormatException('Invalid update number');
      }
      return item;
    }

    int? optional(String key) => value[key] == null ? null : number(key);
    String boundedText(Object? item, int maximum) {
      if (item is! String || item.length > maximum || item.contains('\u0000')) {
        throw const FormatException('Invalid update text');
      }
      return item;
    }

    String text(String key, int maximum) => boundedText(value[key], maximum);
    String id(String key) {
      final result = text(key, 36);
      if (!_uuid.hasMatch(result))
        throw const FormatException('Invalid update ID');
      return result;
    }

    UpdateOutcome? outcome(String key, Set<String> states) {
      final row = value[key];
      if (row == null) return null;
      if (row is! Map<Object?, Object?>)
        throw const FormatException('Invalid update outcome');
      final state = boundedText(row['state'], 16);
      final utc = row['utc'];
      final stage = row['stage'] == null ? null : boundedText(row['stage'], 16);
      if (!states.contains(state) || utc is! int || utc < 0) {
        throw const FormatException('Invalid update outcome');
      }
      return UpdateOutcome(
        state,
        row['targetVersion'] == null
            ? null
            : boundedText(row['targetVersion'], 32),
        row['code'] == null ? null : boundedText(row['code'], 64),
        utc,
        stage: stage,
      );
    }

    final state = UpdateState.values.byName(text('state', 16));
    final mode = UpdateMode.values.byName(text('mode', 16));
    UpdateOffer? offer;
    if (const {
      UpdateState.available,
      UpdateState.downloading,
      UpdateState.verifying,
      UpdateState.ready,
    }.contains(state)) {
      final compatibility = text('compatibility', 16);
      final platform = text('platform', 32);
      if (compatibility != 'compatible' || platform != expectedPlatform) {
        throw const FormatException('Invalid offered compatibility');
      }
      offer = UpdateOffer(
        id: id('offerId'),
        version: text('targetVersion', 32),
        notes: text('notes', 16384),
        publishedUtc: number('publishedUTC'),
        setupSize: number('setupSize', minimum: 1, maximum: 1024 * 1024 * 1024),
        platform: platform,
        bootstrapAbi: number('bootstrapAbi', minimum: 1),
        storeFormat: number('storeFormat', minimum: 1),
        compatibility: compatibility,
        compatibilityReason: text('compatibilityReason', 256),
      );
    }
    final preparedVersion = value['preparedVersion'] == null
        ? null
        : text('preparedVersion', 32);
    final preparedCode = value['preparedCode'] == null
        ? null
        : text('preparedCode', 64);
    final preparedId = value['preparedId'] == null ? null : id('preparedId');
    final preparedAuthority = value['preparedAuthority'] == null
        ? null
        : text('preparedAuthority', 16);
    if (preparedVersion?.isEmpty == true ||
        (preparedVersion == null) != (preparedId == null) ||
        (preparedVersion == null) != (preparedAuthority == null) ||
        (preparedAuthority != null &&
            preparedAuthority != 'manual' &&
            preparedAuthority != 'automatic') ||
        (preparedCode != null && preparedVersion == null)) {
      throw const FormatException('Invalid prepared update');
    }
    return UpdateSnapshot(
      currentVersion: text('currentVersion', 32),
      state: state,
      mode: mode,
      policyGeneration: number('policyGeneration'),
      schedulerCode: value['schedulerCode'] == null
          ? null
          : text('schedulerCode', 64),
      offer: offer,
      bytes: number('bytes', maximum: 1024 * 1024 * 1024),
      total: optional('total'),
      code: value['code'] == null ? null : text('code', 64),
      lastAttempt: optional('lastAttempt'),
      lastSuccess: optional('lastSuccess'),
      deferredUntil: optional('deferredUntil'),
      clockRecoveryUntil: optional('clockRecoveryUntil'),
      lastObservedUtc: optional('lastObservedUtc'),
      preparedVersion: preparedVersion,
      preparedCode: preparedCode,
      preparedId: preparedId,
      preparedAuthority: preparedAuthority,
      startupAttempted:
          preparedId != null && value['startupAttempt'] == preparedId,
      lastCheckOutcome: outcome('lastCheckOutcome', const {
        'ok',
        'waiting',
        'failed',
      }),
      lastOutcome: outcome('lastOutcome', const {
        'waiting',
        'applying',
        'installed',
        'failed',
      }),
    );
  }
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );
}

abstract interface class UpdatePort {
  Future<UpdateSnapshot> snapshot();
  Future<bool> check(UpdateCheckOrigin origin);
  Future<bool> download(String version, String offerId);
  Future<void> cancel();
  Future<UpdateSnapshot> setMode(UpdateMode mode);
  Future<UpdateSnapshot> retrySchedule();
  Future<UpdateSnapshot> defer();
}

typedef ScheduleUpdate = void Function() Function(Duration, void Function());

/// Native lifecycle is optional for pure in-memory ports. Production must stop
/// native admission and await worker termination before releasing owner leases.
abstract interface class UpdateLifecyclePort {
  Future<void> stopAdmission();
  Future<void> drain();
}

final class _Changes extends ChangeNotifier {
  void changed() => notifyListeners();
}

/// Scheduling and presentation authority only. Native code verifies releases,
/// persists consent, and owns downloads; this owner has no quit/launch API.
final class UpdateOwner implements Listenable, RuntimeCapability {
  UpdateOwner({
    required this.port,
    required String currentVersion,
    int Function()? utcNow,
    Duration Function()? monotonicNow,
    ScheduleUpdate? schedule,
  }) : _snapshot = UpdateSnapshot(currentVersion: currentVersion),
       _utc = utcNow ?? _systemUtc,
       _monotonic = monotonicNow,
       _schedule = schedule ?? _timer {
    _clock.start();
  }
  final UpdatePort port;
  final int Function() _utc;
  final Duration Function()? _monotonic;
  final ScheduleUpdate _schedule;
  final _clock = Stopwatch(), _changes = _Changes();
  final _pending = <Future<void>>{};
  UpdateSnapshot _snapshot;
  UpdateSnapshot get snapshot => _snapshot;
  String? error;
  bool get hasPreparedPackage =>
      _snapshot.preparedVersion != null &&
      _snapshot.preparedVersion!.isNotEmpty &&
      _snapshot.preparedId != null &&
      _snapshot.preparedCode == null;
  bool get canRestart =>
      !_stopped &&
      !_disposed &&
      error == null &&
      !_snapshot.active &&
      hasPreparedPackage &&
      (_snapshot.preparedAuthority == 'manual' ||
          (_snapshot.preparedAuthority == 'automatic' &&
              _snapshot.mode == UpdateMode.automatic &&
              _snapshot.policyGeneration > 0));
  bool _started = false, _stopped = false, _disposed = false;
  bool _scheduledObservation = false;
  bool _snapshotUnreadable = false;
  bool _awaitingModeSnapshot = false;
  bool _backgroundCheck = false;
  Future<void> _commands = Future<void>.value();
  int _generation = 0;
  int _readSequence = 0;
  static const _checkInterval = Duration(minutes: 1);
  static const _rollbackDelay = Duration(hours: 1);
  Duration? _scheduledRetry;
  Duration? _monotonicRecoveryUntil;
  bool _rollbackReportPending = false;
  void Function()? _cancelTimer;
  Duration get _now => _monotonic?.call() ?? _clock.elapsed;
  static int _systemUtc() =>
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
  static void Function() _timer(Duration delay, void Function() callback) {
    final timer = Timer(delay, callback);
    return timer.cancel;
  }

  @override
  String get id => 'updates';
  @override
  void addListener(VoidCallback listener) => _changes.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);
  void _notify() {
    if (!_disposed) _changes.changed();
  }

  Future<void> start() async {
    if (_started || _stopped) return;
    _started = true;
    await refresh();
  }

  Future<void> refresh() => _keep(_refresh());
  Future<void> _refresh() async {
    if (_stopped) return;
    final generation = _generation;
    final sequence = ++_readSequence;
    try {
      final value = await port.snapshot();
      if (_stopped || generation != _generation || sequence != _readSequence)
        return;
      if (_scheduledObservation &&
          value.clockRecoveryUntil != null &&
          value.clockRecoveryUntil != _snapshot.clockRecoveryUntil) {
        _monotonicRecoveryUntil = _now + _rollbackDelay;
        _scheduledObservation = false;
      }
      if (!value.active) _scheduledObservation = false;
      if (value.clockRecoveryUntil == null &&
          _snapshot.clockRecoveryUntil != null) {
        _monotonicRecoveryUntil = null;
      }
      _snapshot = value;
      _snapshotUnreadable = false;
      _awaitingModeSnapshot = false;
      error = null;
      if (value.state != UpdateState.checking) _backgroundCheck = false;
      _notify();
      _arm();
    } catch (_) {
      if (_stopped || generation != _generation || sequence != _readSequence)
        return;
      _snapshotUnreadable = true;
      _snapshot = _snapshot._hideAutomaticPreparation();
      error = 'STORAGE_IO';
      _notify();
      _arm();
    }
  }

  bool _clockMovedBack(int utc) =>
      (_snapshot.lastObservedUtc ?? 0) > utc ||
      (_snapshot.clockRecoveryUntil == null &&
          (_snapshot.lastAttempt ?? 0) > utc);

  Duration _automaticDelay() {
    final utc = _utc(), attempt = _snapshot.lastAttempt;
    if (!_rollbackReportPending && _clockMovedBack(utc)) {
      _rollbackReportPending = true;
      _monotonicRecoveryUntil = _now + _rollbackDelay;
    }
    final recovery = _snapshot.clockRecoveryUntil;
    final retry = _scheduledRetry;
    if (retry != null && retry > _now) return retry - _now;
    if (_rollbackReportPending) {
      return Duration.zero;
    }
    var due =
        recovery ??
        (attempt == null ? utc : attempt + _checkInterval.inSeconds);
    final deferred = _snapshot.deferredUntil;
    if (deferred != null && deferred > due) due = deferred;
    final remaining = due > utc ? due - utc : 0;
    final wallDelay = Duration(
      seconds: remaining > _checkInterval.inSeconds
          ? _checkInterval.inSeconds
          : remaining,
    );
    final monotonicDelay = (_monotonicRecoveryUntil ?? _now) - _now;
    return monotonicDelay > wallDelay ? monotonicDelay : wallDelay;
  }

  void _arm() {
    _cancelTimer?.call();
    _cancelTimer = null;
    if (_stopped || !_started) return;
    if (_snapshotUnreadable) {
      if (_awaitingModeSnapshot ||
          _snapshot.active ||
          _snapshot.mode != UpdateMode.manual) {
        _cancelTimer = _schedule(const Duration(minutes: 1), () {
          unawaited(refresh());
        });
      }
      return;
    }
    if (_snapshot.active) {
      _cancelTimer = _schedule(const Duration(milliseconds: 500), () {
        unawaited(refresh());
      });
    } else if (_snapshot.mode != UpdateMode.manual) {
      final due = _automaticDelay();
      const observationInterval = Duration(minutes: 1);
      _cancelTimer = _schedule(
        due > observationInterval ? observationInterval : due,
        () {
          unawaited(_check(automatic: true));
        },
      );
    }
  }

  Future<void> _keep(Future<void> future) {
    late final Future<void> tracked;
    tracked = future.whenComplete(() => _pending.remove(tracked));
    _pending.add(tracked);
    return tracked;
  }

  Future<void> _command(Future<void> Function() action) {
    // Serialize admissions, but let cancellation/preferences proceed as soon as
    // the prior action is acknowledged, independently of a delayed snapshot.
    final admitted = _commands.then((_) => _runCommand(action));
    _commands = admitted.then((_) {});
    return _keep(
      admitted.then((success) async {
        if (success) await refresh();
      }),
    );
  }

  Future<bool> _runCommand(Future<void> Function() action) async {
    if (_stopped) return false;
    final generation = _generation;
    try {
      await action();
      return !_stopped && generation == _generation;
    } catch (failure) {
      if (!_stopped && generation == _generation) {
        error = failure is PlatformException ? failure.code : 'STORAGE_IO';
        _notify();
      }
      return false;
    }
  }

  Future<void> _check({required bool automatic}) => _command(() async {
    if (_snapshot.active || (automatic && _snapshotUnreadable)) return;
    if (automatic &&
        (_snapshot.mode == UpdateMode.manual ||
            _automaticDelay() > Duration.zero)) {
      _arm();
      return;
    }
    final origin = !automatic
        ? UpdateCheckOrigin.manual
        : _rollbackReportPending
        ? UpdateCheckOrigin.clockRollback
        : UpdateCheckOrigin.scheduled;
    _backgroundCheck = automatic;
    final bool accepted;
    try {
      accepted = await port.check(origin);
    } catch (_) {
      _backgroundCheck = false;
      if (automatic && !_stopped) {
        _scheduledRetry = _now + const Duration(minutes: 1);
        _arm();
      }
      rethrow;
    }
    _scheduledRetry = automatic && !accepted
        ? _now + const Duration(minutes: 1)
        : null;
    if (origin == UpdateCheckOrigin.clockRollback || accepted) {
      _rollbackReportPending = false;
    }
    if (automatic && !accepted) {
      _backgroundCheck = false;
      return;
    }
    if (accepted) {
      _monotonicRecoveryUntil = null;
      _scheduledObservation = origin == UpdateCheckOrigin.scheduled;
    }
    _acknowledge(
      _operation(
        accepted ? UpdateState.checking : UpdateState.failed,
        code: !accepted && _snapshot.code == 'UPDATE_NOT_CONFIGURED'
            ? _snapshot.code
            : null,
        lastAttempt: _utc(),
      ),
    );
  });
  Future<void> check() => _check(automatic: false);

  /// Manual admission bypasses only the schedule. The native worker owns
  /// catalog selection, policy fencing and automatic replacement.
  Future<bool> checkForRestart() async {
    var accepted = false;
    await _command(() async {
      if (!canRestart) return;
      accepted = await port.check(UpdateCheckOrigin.restart);
      if (!accepted || _stopped) return;
      _backgroundCheck = false;
      _monotonicRecoveryUntil = null;
      _rollbackReportPending = false;
      _acknowledge(_operation(UpdateState.checking, lastAttempt: _utc()));
    });
    return accepted && !_stopped && error == null;
  }

  /// Carry the displayed ID through queued admission and native revalidation.
  Future<void> download(UpdateOffer confirmedOffer) => _command(() async {
    if (_snapshot.state != UpdateState.available ||
        _snapshot.offer?.id != confirmedOffer.id) {
      return;
    }
    final offer = _snapshot.offer;
    if (await port.download(confirmedOffer.version, confirmedOffer.id)) {
      _backgroundCheck = false;
      _acknowledge(_operation(UpdateState.downloading, offer: offer));
    }
  });
  Future<void> cancel() => _command(() async {
    await port.cancel();
    if (!_stopped) {
      // Receipt is not a cancellation outcome: publication may already have
      // won. Keep the last phase until an authoritative snapshot confirms it.
      ++_readSequence;
      _arm();
    }
  });
  UpdateSnapshot _operation(
    UpdateState state, {
    UpdateOffer? offer,
    String? code,
    int? lastAttempt,
  }) => UpdateSnapshot(
    currentVersion: _snapshot.currentVersion,
    state: state,
    mode: _snapshot.mode,
    policyGeneration: _snapshot.policyGeneration,
    schedulerCode: _snapshot.schedulerCode,
    offer: offer,
    code: code,
    lastAttempt: lastAttempt ?? _snapshot.lastAttempt,
    lastSuccess: _snapshot.lastSuccess,
    deferredUntil: _snapshot.deferredUntil,
    clockRecoveryUntil: _snapshot.clockRecoveryUntil,
    lastObservedUtc: _snapshot.lastObservedUtc,
    preparedVersion: _snapshot.preparedVersion,
    preparedCode: _snapshot.preparedCode,
    preparedId: _snapshot.preparedId,
    preparedAuthority: _snapshot.preparedAuthority,
    startupAttempted: _snapshot.startupAttempted,
    lastCheckOutcome: _snapshot.lastCheckOutcome,
    lastOutcome: _snapshot.lastOutcome,
  );
  void _acknowledge(UpdateSnapshot value) {
    if (_stopped) return;
    ++_readSequence; // A pre-ack read cannot restore scheduling authority.
    _snapshot = value;
    _notify();
    _arm();
  }

  Future<void> defer() => _command(() async {
    if (_snapshot.state != UpdateState.available) return;
    _acknowledge(await port.defer());
  });
  Future<void> setMode(UpdateMode mode) => _command(() async {
    try {
      _acknowledge(await port.setMode(mode));
    } catch (_) {
      _awaitingModeSnapshot = true;
      await refresh();
      rethrow;
    }
    if (mode == UpdateMode.manual && _backgroundCheck) {
      _backgroundCheck = false;
      await port.cancel();
    }
  });
  Future<void> retrySchedule() => _command(() async {
    _acknowledge(await port.retrySchedule());
  });
  @override
  Future<void> stopAdmission() async {
    _stopped = true;
    ++_generation;
    _cancelTimer?.call();
    _cancelTimer = null;
    final Object lifecycle = port;
    if (lifecycle is UpdateLifecyclePort) await lifecycle.stopAdmission();
  }

  @override
  Future<void> cancelPending() async => port.cancel();
  @override
  Future<void> closeSessions() async {}
  @override
  Future<void> drain() async {
    while (_pending.isNotEmpty) {
      await Future.wait(_pending.toList());
    }
    final Object lifecycle = port;
    if (lifecycle is UpdateLifecyclePort) await lifecycle.drain();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stopAdmission();
    await cancelPending();
    await drain();
    _disposed = true;
    _clock.stop();
    _changes.dispose();
  }
}
