import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'update_owner.dart';
import '../runtime/platform_ports.dart';

final class UnixUpdates implements UpdatePort, UpdateLifecyclePort {
  UnixUpdates(
    this.root,
    this.helpers,
    this.version, {
    this.control,
    bool? resumed,
  }) : resumed =
           resumed ?? Platform.environment['SERVERDECK_SKIP_STARTUP'] == '1';
  final bool resumed;
  final Future<String> Function(List<String>)? control;
  bool _bindFailed = false, _workerFailed = false;
  Map<String, String> get _parent => {
    'SERVERDECK_UPDATE_OWNER': pid.toString(),
  };
  Future<String> _control(List<String> command) async {
    if (control != null) return control!(command);
    final result = await Process.run(
      '/usr/bin/python3',
      _args(command),
      environment: _parent,
    );
    if (result.exitCode != 0) throw StateError('Update service unavailable');
    return result.stdout as String;
  }

  Future<void> _bind() async {
    try {
      await _control(['bind']);
      _bindFailed = false;
    } catch (_) {
      _bindFailed = true;
    }
  }

  final String root, helpers, version;
  Process? _process;
  Future<void>? _pending;
  UpdateState? _active;
  bool _stopped = false, _committed = false, _cancelled = false;
  (String, int)? _reservation;
  int _revision = 0;
  int get reservationRevision => _revision;
  List<String> _args(List<String> command) => [
    '-I',
    '$helpers/update.py',
    ...command,
  ];
  Future<UpdateSnapshot> _read({bool live = false}) async {
    if (_bindFailed && !_stopped) await _bind();
    if (_bindFailed) throw StateError('Cannot bind update installation');
    final result = await _control([live ? 'live' : 'snapshot']);
    final value = UpdateSnapshot.decode(
      jsonDecode(result) as Map,
      expectedPlatform: Platform.isMacOS
          ? 'macos-universal'
          : 'ubuntu-24.04-x64',
    );
    if (value.currentVersion != version) throw const FormatException();
    if (_workerFailed)
      return UpdateSnapshot(
        currentVersion: version,
        mode: value.mode,
        policyGeneration: value.policyGeneration,
        schedulerCode: value.schedulerCode,
        state: UpdateState.failed,
        code: 'STORAGE_IO',
        lastAttempt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        lastSuccess: value.lastSuccess,
        lastOutcome: value.lastOutcome,
      );
    return value;
  }

  @override
  Future<UpdateSnapshot> snapshot() async {
    final phase = _active;
    if (phase == null) return _read();
    final value = await _read(live: true);
    if (_active == null) return _read();
    if (value.active) return value;
    return UpdateSnapshot(
      currentVersion: version,
      state: phase,
      mode: value.mode,
      policyGeneration: value.policyGeneration,
      schedulerCode: value.schedulerCode,
      lastAttempt: value.lastAttempt,
      clockRecoveryUntil: value.clockRecoveryUntil,
      deferredUntil: value.deferredUntil,
      lastObservedUtc: value.lastObservedUtc,
      offer: value.offer,
      lastOutcome: value.lastOutcome,
      lastCheckOutcome: value.lastCheckOutcome,
      lastSuccess: value.lastSuccess,
      preparedId: value.preparedId,
      preparedVersion: value.preparedVersion,
      preparedAuthority: value.preparedAuthority,
      startupAttempted: value.startupAttempted,
      preparedCode: value.preparedCode,
    );
  }

  Future<bool> beforeOpen() async {
    if (resumed) return false;
    final path = File('$root/updates.json');
    if (await FileSystemEntity.type(path.path, followLinks: false) !=
        FileSystemEntityType.file)
      return false;
    try {
      final result = await Process.run(
        '/usr/bin/python3',
        _args(['startup', version]),
      );
      DesktopBusy.check(helperExit: result.exitCode);
      return result.exitCode == 10;
    } on ProcessException {
      // This only covers failure to start the preflight, before any exchange.
      return false;
    }
  }

  /// Called with owner.lock held, including on every retry after contention.
  Future<bool> bindOrRelaunch({required bool exchanged}) async {
    final String installed;
    try {
      installed = (await File('$helpers/version').readAsString()).trim();
    } on FileSystemException {
      throw const BundleMismatch();
    }
    if (needsRelaunch(version, installed, exchanged)) {
      if (resumed) throw const BundleMismatch();
      try {
        await Process.start(
          '/usr/bin/python3',
          _args(['reopen', pid.toString()]),
          mode: ProcessStartMode.detached,
          workingDirectory: root,
        );
      } on ProcessException {
        final marker = File('$root/launch-error.json');
        if (await FileSystemEntity.type(marker.path, followLinks: false) ==
            FileSystemEntityType.notFound) {
          await marker.writeAsString(
            jsonEncode({
              'state': 'failed',
              'code': 'GUI_LAUNCH_FAILED',
              'targetVersion': installed,
              'utc': DateTime.now().millisecondsSinceEpoch ~/ 1000,
            }),
            flush: true,
          );
        }
        rethrow;
      }
      return true;
    }
    // A damaged optional update record cannot block local profiles.
    await _bind();
    return false;
  }

  static bool needsRelaunch(String running, String installed, bool exchanged) =>
      exchanged || running != installed;

  Future<void> _execute(List<String> command) async {
    if (control != null) {
      await _control(command);
      return;
    }
    final process = await Process.start(
      '/usr/bin/python3',
      _args(command),
      environment: _parent,
    );
    _process = process;
    if (_stopped || _cancelled) process.kill();
    await Future.wait([
      process.stdout.drain<void>(),
      process.stderr.drain<void>(),
    ]);
    if (await process.exitCode != 0 && !_stopped)
      throw StateError('Update helper failed');
  }

  bool _start(List<String> command, UpdateState phase) {
    if (_bindFailed || _pending != null || _stopped || _reservation != null)
      return false;
    _revision++;
    _cancelled = false;
    _active = phase;
    _workerFailed = false;
    _pending = _execute(command)
        .catchError((Object error) {
          _workerFailed = true;
        })
        .whenComplete(() {
          _active = null;
          _process = null;
          _pending = null;
        });
    return true;
  }

  @override
  Future<bool> check(UpdateCheckOrigin origin) async {
    if (origin == UpdateCheckOrigin.clockRollback) {
      if (_bindFailed || _pending != null || _stopped || _reservation != null)
        return false;
      await _control(['check', origin.name]);
      // Persisting the UTC anchor is not admission of a network check.
      return false;
    }
    return _start(['check', origin.name], UpdateState.checking);
  }

  @override
  Future<bool> download(String version, String offerId) async =>
      _start(['download', version, offerId], UpdateState.downloading);
  @override
  Future<void> cancel() async {
    _cancelled = true;
    _process?.kill();
    await drain();
  }

  Future<UpdateSnapshot> _change(List<String> args) async {
    if (_stopped || _reservation != null)
      throw StateError('Update admission closed');
    _revision++;
    if (_active == UpdateState.downloading) {
      // A user-confirmed transfer owns update.lock until verified publication.
      // Mode changes queue behind it. Scheduled transfers enter as checking.
      await drain();
    } else {
      await cancel();
    }
    if (_stopped) throw StateError('Update admission closed');
    if (_bindFailed) throw StateError('Cannot bind update installation');
    await _control(args);
    return _read();
  }

  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) =>
      _change(['mode', mode.name]);
  @override
  Future<UpdateSnapshot> retrySchedule() async => setMode((await _read()).mode);
  @override
  Future<UpdateSnapshot> defer() => _change(['defer']);
  @override
  Future<void> stopAdmission() async {
    _stopped = true;
  }

  @override
  Future<void> drain() async {
    try {
      await _pending;
    } catch (_) {
      /* Worker no longer owns files. */
    }
  }

  Future<bool> reserve(String target, String id, int? generation) async {
    if (_workerFailed || _active != null || _stopped || _reservation != null)
      return false;
    final revision = ++_revision;
    final state = await _read();
    if (revision != _revision ||
        _stopped ||
        _workerFailed ||
        state.preparedCode != null ||
        _active != null ||
        state.state != UpdateState.ready ||
        state.preparedVersion != target ||
        state.preparedId != id)
      return false;
    if (generation != null &&
        (state.preparedAuthority != 'automatic' ||
            state.mode != UpdateMode.automatic ||
            state.policyGeneration != generation))
      return false;
    _reservation = (id, state.policyGeneration);
    _committed = generation == null;
    return true;
  }

  bool commitAutomatic(int revision) {
    if (revision != _revision || _reservation == null || _stopped) return false;
    return _committed = true;
  }

  void clearReservation() {
    _revision++;
    _reservation = null;
    _committed = false;
  }

  Future<void> handoff(String intent) async {
    final target = _reservation;
    if (!_committed || target == null) return;
    await Process.start(
      '/usr/bin/python3',
      _args([
        'restart',
        target.$1,
        target.$2.toString(),
        pid.toString(),
        intent,
      ]),
      mode: ProcessStartMode.detached,
      workingDirectory: root,
    );
    clearReservation();
  }
}
