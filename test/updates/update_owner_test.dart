import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:serverdeck/updates/unix_updates.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/updates/update_owner.dart';

final class _Deadline {
  _Deadline(this.at, this.callback);
  final Duration at;
  final void Function() callback;
  bool cancelled = false;
}

final class _Clock {
  int utc = 100000;
  Duration now = Duration.zero;
  final deadlines = <_Deadline>[];
  void Function() schedule(Duration delay, void Function() callback) {
    final deadline = _Deadline(now + delay, callback);
    deadlines.add(deadline);
    return () => deadline.cancelled = true;
  }

  Future<void> advance(Duration duration, {bool moveUtc = true}) async {
    now += duration;
    if (moveUtc) utc += duration.inSeconds;
    for (var step = 0; step < 30; step++) {
      final due = deadlines.where((d) => !d.cancelled && d.at <= now).toList();
      if (due.isEmpty) break;
      for (final deadline in due) {
        deadline.cancelled = true;
        deadline.callback();
      }
      for (var tick = 0; tick < 10; tick++) {
        await Future<void>.value();
      }
    }
  }

  List<_Deadline> get active => deadlines.where((d) => !d.cancelled).toList();
}

class _Port implements UpdatePort {
  _Port(this.clock, {this.enabled = true, this.attempt});
  final _Clock clock;
  bool enabled;
  int? attempt, deferred, observed, recovery;
  UpdateState state = UpdateState.current;
  int checks = 0, scheduledCalls = 0, downloads = 0, cancels = 0, reads = 0;
  bool failNextScheduled = false;
  bool failNextSnapshotAfterCheck = false;
  bool failModeAcknowledgement = false;
  bool _failNextSnapshot = false;
  Completer<UpdateSnapshot>? reply;
  Completer<void>? enabling;
  void Function()? beforeScheduledCheck;
  bool accepted = true, failSnapshots = false;
  bool noOpCancel = false;
  UpdateOffer? offer;
  @override
  Future<UpdateSnapshot> snapshot() async {
    reads++;
    if (reply != null) return reply!.future;
    if (_failNextSnapshot) {
      _failNextSnapshot = false;
      throw PlatformException(code: 'STORAGE_IO');
    }
    if (failSnapshots)
      throw const FormatException('synthetic snapshot failure');
    return _value();
  }

  UpdateSnapshot _value() => UpdateSnapshot(
    currentVersion: '0.1.0',
    state: state,
    mode: enabled ? UpdateMode.notify : UpdateMode.manual,
    lastAttempt: attempt,
    deferredUntil: deferred,
    lastObservedUtc: observed,
    clockRecoveryUntil: recovery,
    offer: offer,
  );

  @override
  Future<bool> check(UpdateCheckOrigin origin) async {
    if (origin != UpdateCheckOrigin.manual) {
      scheduledCalls++;
      beforeScheduledCheck?.call();
      if (failNextScheduled) {
        failNextScheduled = false;
        throw PlatformException(code: 'STORAGE_IO');
      }
      if (failNextSnapshotAfterCheck) {
        failNextSnapshotAfterCheck = false;
        _failNextSnapshot = true;
      }
      if (origin == UpdateCheckOrigin.clockRollback ||
          (observed ?? 0) > clock.utc ||
          (recovery == null && (attempt ?? 0) > clock.utc)) {
        observed = clock.utc;
        final deadline = clock.utc + 3600;
        recovery = deadline;
        return false;
      }
      final due = recovery ?? (attempt == null ? 0 : attempt! + 60);
      if (clock.utc < due || clock.utc < (deferred ?? 0)) return false;
    }
    checks++;
    attempt = clock.utc;
    observed = clock.utc;
    recovery = null;
    deferred = null;
    state = accepted ? UpdateState.checking : UpdateState.failed;
    return accepted;
  }

  @override
  Future<bool> download(String version, String offerId) async {
    downloads++;
    state = UpdateState.downloading;
    return true;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    if (!noOpCancel) state = UpdateState.failed;
  }

  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) async {
    if (enabling != null) await enabling!.future;
    enabled = mode != UpdateMode.manual;
    if (failModeAcknowledgement) throw PlatformException(code: 'STORAGE_IO');
    return _value();
  }

  @override
  Future<UpdateSnapshot> retrySchedule() async => _value();

  @override
  Future<UpdateSnapshot> defer() async {
    deferred = clock.utc + 3600;
    state = UpdateState.idle;
    return _value();
  }
}

const _offer = UpdateOffer(
  id: '10000000-0000-4000-8000-000000000001',
  version: '0.2.0',
  notes: 'Исправления',
  publishedUtc: 90000,
  setupSize: 123456,
  platform: 'windows-x64',
  bootstrapAbi: 1,
  storeFormat: 2,
  compatibility: 'compatible',
  compatibilityReason: 'Совместимо',
);

UpdateOwner _owner(_Port port, _Clock clock) => UpdateOwner(
  port: port,
  currentVersion: '0.1.0',
  utcNow: () => clock.utc,
  monotonicNow: () => clock.now,
  schedule: clock.schedule,
);
const _changedOffer = UpdateOffer(
  id: '10000000-0000-4000-8000-000000000002',
  version: '0.2.0',
  notes: 'Изменённое предложение',
  publishedUtc: 90001,
  setupSize: 654321,
  platform: 'windows-x64',
  bootstrapAbi: 1,
  storeFormat: 2,
  compatibility: 'compatible',
  compatibilityReason: 'Совместимо',
);

final class _LifecyclePort extends _Port implements UpdateLifecyclePort {
  _LifecyclePort(_Clock clock) : super(clock, enabled: false);
  bool failStop = true;
  int stops = 0, drains = 0;
  final released = Completer<void>();
  @override
  Future<void> stopAdmission() async {
    stops++;
    if (failStop) throw StateError('synthetic native stop failure');
  }

  @override
  Future<void> drain() async {
    drains++;
    await released.future;
  }
}

void main() {
  test(
    'Unix worker first discovers rollback and owner waits a monotonic hour',
    () async {
      final clock = _Clock();
      int checks = 0;
      int? recovery;
      final port = UnixUpdates(
        'synthetic',
        'synthetic',
        '1.0.0',
        control: (args) async {
          if (args.first == 'check') {
            checks++;
            if (checks == 1) {
              clock.utc -= 120;
              recovery = clock.utc + 3600;
            }
          }
          return jsonEncode({
            'currentVersion': '1.0.0',
            'state': 'current',
            'policyGeneration': 1,
            'mode': 'notify',
            'bytes': 0,
            'lastAttempt': checks > 1 ? clock.utc : 99940,
            'clockRecoveryUntil': checks > 1 ? null : recovery,
            'lastObservedUtc': clock.utc,
          });
        },
      );
      final owner = UpdateOwner(
        port: port,
        currentVersion: '1.0.0',
        utcNow: () => clock.utc,
        monotonicNow: () => clock.now,
        schedule: clock.schedule,
      );
      await owner.start();
      await clock.advance(Duration.zero);
      await port.drain();
      await owner.refresh();
      expect(checks, 1);
      clock.utc += 7200;
      await clock.advance(const Duration(minutes: 59), moveUtc: false);
      expect(checks, 1);
      await clock.advance(const Duration(minutes: 1), moveUtc: false);
      expect(checks, 2);
      await owner.dispose();
    },
  );
  test(
    'Unix failed mode readback recovers from manual without another write',
    () async {
      final clock = _Clock();
      var fail = false;
      int writes = 0;
      final port = UnixUpdates(
        'synthetic',
        'synthetic',
        '1.0.0',
        control: (args) async {
          if (args.first == 'mode') {
            writes++;
            fail = true;
            return '';
          }
          if (fail) throw const FormatException();
          return jsonEncode({
            'currentVersion': '1.0.0',
            'state': 'current',
            'policyGeneration': 1,
            'mode': writes == 0 ? 'manual' : 'automatic',
            'bytes': 0,
            'lastAttempt': clock.utc,
          });
        },
      );
      final owner = UpdateOwner(
        port: port,
        currentVersion: '1.0.0',
        utcNow: () => clock.utc,
        monotonicNow: () => clock.now,
        schedule: clock.schedule,
      );
      await owner.start();
      await owner.setMode(UpdateMode.automatic);
      expect(owner.error, 'STORAGE_IO');
      fail = false;
      await clock.advance(const Duration(minutes: 1));
      expect(owner.snapshot.mode, UpdateMode.automatic);
      expect(writes, 1);
      await owner.dispose();
    },
  );

  test(
    'Unix cancelled reservation cannot return after late snapshot',
    () async {
      const id = '00000000-0000-4000-8000-000000000001';
      final gate = Completer<void>();
      var manual = false;
      final port = UnixUpdates(
        'synthetic',
        'synthetic',
        '1.0.0',
        control: (args) async {
          if (args.first == 'mode') manual = true;
          if (manual)
            return jsonEncode({
              'currentVersion': '1.0.0',
              'state': 'idle',
              'policyGeneration': 2,
              'mode': 'manual',
              'bytes': 0,
            });
          await gate.future;
          return jsonEncode({
            'currentVersion': '1.0.0',
            'state': 'ready',
            'policyGeneration': 1,
            'mode': 'automatic',
            'bytes': 0,
            'preparedId': id,
            'preparedVersion': '2.0.0',
            'preparedAuthority': 'automatic',
            'offerId': id,
            'targetVersion': '2.0.0',
            'platform': Platform.isMacOS
                ? 'macos-universal'
                : 'ubuntu-24.04-x64',
            'compatibility': 'compatible',
            'compatibilityReason': '',
            'bootstrapAbi': 1,
            'storeFormat': 2,
            'notes': 'test',
            'publishedUTC': 1,
            'setupSize': 3,
          });
        },
      );
      final waiting = port.reserve('2.0.0', id, 1);
      final revision = port.reservationRevision;
      port.clearReservation();
      gate.complete();
      expect(await waiting, isFalse);
      expect(port.commitAutomatic(revision), isFalse);
      expect((await port.setMode(UpdateMode.manual)).mode, UpdateMode.manual);
    },
  );
  test(
    'Unix policy change waits for a manual download before writing mode',
    () async {
      final gate = Completer<void>();
      final calls = <String>[];
      final port = UnixUpdates(
        'synthetic',
        'synthetic',
        '1.0.0',
        control: (args) async {
          calls.add(args.first);
          if (args.first == 'download') await gate.future;
          return jsonEncode({
            'currentVersion': '1.0.0',
            'state': 'idle',
            'policyGeneration': 2,
            'mode': 'manual',
            'bytes': 0,
          });
        },
      );
      expect(await port.download('2.0.0', 'offer'), isTrue);
      final change = port.setMode(UpdateMode.manual);
      await Future<void>.delayed(Duration.zero);
      expect(calls, ['download']);
      gate.complete();
      expect((await change).mode, UpdateMode.manual);
      expect(calls, ['download', 'mode', 'snapshot']);
    },
  );
  test(
    'Unix worker admission failure cannot reuse a previous ready snapshot',
    () async {
      const id = '00000000-0000-4000-8000-000000000001';
      final port = UnixUpdates(
        'synthetic',
        'synthetic',
        '1.0.0',
        control: (args) async {
          if (args.first == 'check') throw StateError('worker busy');
          return jsonEncode({
            'currentVersion': '1.0.0',
            'state': 'ready',
            'policyGeneration': 1,
            'mode': 'manual',
            'bytes': 0,
            'preparedId': id,
            'preparedVersion': '2.0.0',
            'preparedAuthority': 'manual',
            'offerId': id,
            'targetVersion': '2.0.0',
            'platform': Platform.isMacOS
                ? 'macos-universal'
                : 'ubuntu-24.04-x64',
            'compatibility': 'compatible',
            'compatibilityReason': '',
            'bootstrapAbi': 1,
            'storeFormat': 2,
            'notes': 'test',
            'publishedUTC': 1,
            'setupSize': 3,
          });
        },
      );
      final owner = UpdateOwner(port: port, currentVersion: '1.0.0');
      await owner.start();
      expect(owner.canRestart, isTrue);
      await owner.checkForRestart();
      await port.drain();
      await owner.refresh();
      expect(owner.canRestart, isFalse);
      expect(owner.snapshot.state, UpdateState.failed);
      expect(await port.reserve('2.0.0', id, null), isFalse);
      await owner.dispose();
    },
  );
  test('Unix clock rollback persists an anchor and keeps the monotonic hour across forward jumps', () async {
    final clock = _Clock();
    int? recovery;
    final calls = <String>[];
    final port = UnixUpdates(
      'synthetic',
      'synthetic',
      '1.0.0',
      control: (args) async {
        calls.add(args.join(' '));
        if (args.first == 'check') {
          recovery = clock.utc + 3600;
          return '';
        }
        return jsonEncode({
          'currentVersion': '1.0.0',
          'state': 'current',
          'policyGeneration': 1,
          'mode': 'notify',
          'bytes': 0,
          'lastAttempt': 101800,
          'clockRecoveryUntil': recovery,
        });
      },
    );
    final owner = UpdateOwner(
      port: port,
      currentVersion: '1.0.0',
      utcNow: () => clock.utc,
      monotonicNow: () => clock.now,
      schedule: clock.schedule,
    );
    await owner.start();
    await clock.advance(Duration.zero);
    expect(calls, contains('check clockRollback'));
    expect(owner.snapshot.clockRecoveryUntil, 103600);
    clock.utc += 7200;
    await clock.advance(const Duration(minutes: 59), moveUtc: false);
    expect(owner.snapshot.state, UpdateState.current);
    expect(calls.where((k) => k.startsWith('check')).length, 1);
    await owner.dispose();
  });
  test('Unix version guard remains mandatory but failed binding only blocks updates', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/version').writeAsString('1.0.0');
    var damaged = true;
    final port = UnixUpdates(
      dir.path,
      dir.path,
      '1.0.0',
      control: (command) async {
        if (damaged) throw const FormatException();
        return command.first == 'bind'
            ? ''
            : jsonEncode({
                'currentVersion': '1.0.0',
                'state': 'idle',
                'policyGeneration': 1,
                'mode': 'manual',
                'bytes': 0,
              });
      },
    );
    expect(await port.bindOrRelaunch(exchanged: false), isFalse);
    await expectLater(port.snapshot(), throwsStateError);
    damaged = false;
    expect((await port.snapshot()).mode, UpdateMode.manual);
  });
  test(
    'local retirement survives native stop failure and drains both owners',
    () async {
      final clock = _Clock(), port = _LifecyclePort(_Clock());
      final owner = UpdateOwner(
        port: port,
        currentVersion: '0.1.0',
        schedule: clock.schedule,
      );
      port.reply = Completer<UpdateSnapshot>();
      final starting = owner.start();
      await expectLater(owner.stopAdmission(), throwsStateError);
      await owner.check();
      expect(port.checks, 0);
      port.failStop = false;
      await owner.stopAdmission();
      expect(port.stops, 2);
      var done = false;
      final draining = owner.drain().then((_) => done = true);
      await Future<void>.value();
      expect(port.drains, 0);
      port.reply!.complete(
        const UpdateSnapshot(currentVersion: '0.1.0', mode: UpdateMode.manual),
      );
      await starting;
      for (var i = 0; i < 5; i++) {
        await Future<void>.value();
      }
      expect(port.drains, 1);
      expect(done, isFalse);
      port.released.complete();
      await draining;
      expect(done, isTrue);
      expect(clock.active, isEmpty);
      await owner.dispose();
      expect(port.cancels, 1);
    },
  );
  test(
    'late cancel cannot claim cancellation of committed native readiness',
    () async {
      for (final fail in [false, true]) {
        final clock = _Clock();
        final port = _Port(clock, enabled: false)
          ..state = UpdateState.verifying;
        port.offer = _offer;
        final owner = _owner(port, clock);
        await owner.start();
        port.state = UpdateState.ready;
        port.noOpCancel = true;
        final reply = Completer<UpdateSnapshot>();
        port.reply = reply;
        final cancelling = owner.cancel();
        for (var step = 0; step < 10; step++) {
          await Future<void>.value();
        }
        expect(owner.snapshot.code, isNot('CANCELLED'));
        expect(owner.snapshot.offer, same(_offer));
        if (fail) {
          reply.completeError(const FormatException('synthetic read failure'));
        } else {
          reply.complete(
            const UpdateSnapshot(
              currentVersion: '0.1.0',
              state: UpdateState.ready,
              mode: UpdateMode.manual,
              offer: _offer,
            ),
          );
        }
        await cancelling;
        expect(owner.snapshot.code, isNot('CANCELLED'));
        port.reply = null;
        await owner.refresh();
        expect(owner.snapshot.state, UpdateState.ready);
        await owner.dispose();
      }
    },
  );
  test(
    'cancel before attempt snapshot cannot schedule an immediate new check',
    () async {
      for (final previous in [null, 100000 - 90000]) {
        final clock = _Clock();
        final port = _Port(clock, attempt: previous);
        final owner = _owner(port, clock);
        await owner.start();
        final delayed = Completer<UpdateSnapshot>();
        port.reply = delayed;
        final checking = owner.check();
        for (var step = 0; step < 10; step++) {
          await Future<void>.value();
        }
        final cancelling = owner.cancel();
        for (var step = 0; step < 10; step++) {
          await Future<void>.value();
        }
        await clock.advance(Duration.zero);
        expect(port.checks, 1);
        expect(owner.snapshot.lastAttempt, clock.utc);
        delayed.complete(
          UpdateSnapshot(
            currentVersion: '0.1.0',
            mode: UpdateMode.notify,
            state: UpdateState.failed,
            lastAttempt: port.attempt,
          ),
        );
        await checking;
        await cancelling;
        await owner.dispose();
      }
    },
  );
  test('false check admission never projects an active operation', () async {
    final clock = _Clock();
    final port = _Port(clock, enabled: false)..accepted = false;
    final owner = _owner(port, clock);
    await owner.start();
    final delayed = Completer<UpdateSnapshot>();
    port.reply = delayed;
    final checking = owner.check();
    for (var step = 0; step < 10; step++) {
      await Future<void>.value();
    }
    expect(owner.snapshot.active, isFalse);
    delayed.complete(
      const UpdateSnapshot(
        currentVersion: '0.1.0',
        state: UpdateState.failed,
        mode: UpdateMode.manual,
        code: 'UPDATE_NOT_CONFIGURED',
      ),
    );
    await checking;
    expect(owner.snapshot.code, 'UPDATE_NOT_CONFIGURED');
    port.reply = null;
    port.failSnapshots = true;
    await owner.check();
    expect(owner.snapshot.active, isFalse);
    expect(owner.snapshot.code, 'UPDATE_NOT_CONFIGURED');
    expect(owner.error, 'STORAGE_IO');
    await owner.dispose();
  });
  test('queued consent cannot follow a same-version refreshed offer', () async {
    final clock = _Clock();
    final port = _Port(clock, enabled: false)..state = UpdateState.available;
    port.offer = _offer;
    final owner = _owner(port, clock);
    await owner.start();
    port.enabling = Completer<void>();
    final setting = owner.setMode(UpdateMode.manual);
    for (var step = 0; step < 5; step++) {
      await Future<void>.value();
    }
    final downloading = owner.download(_offer);
    port.offer = _changedOffer;
    await owner.refresh();
    port.enabling!.complete();
    await setting;
    await downloading;
    expect(port.downloads, 0);
    await owner.dispose();
  });
  test(
    'accepted check invalidates old offer before its delayed refresh',
    () async {
      final clock = _Clock();
      final port = _Port(clock, enabled: false)..state = UpdateState.available;
      port.offer = _offer;
      final owner = _owner(port, clock);
      await owner.start();
      final delayed = Completer<UpdateSnapshot>();
      port.reply = delayed;
      final check = owner.check();
      for (var step = 0; step < 10; step++) {
        await Future<void>.value();
      }
      expect(owner.snapshot.state, UpdateState.checking);
      expect(owner.snapshot.offer, isNull);
      final attemptedDownload = owner.download(_offer);
      for (var step = 0; step < 10; step++) {
        await Future<void>.value();
      }
      expect(port.downloads, 0);
      delayed.complete(
        const UpdateSnapshot(
          currentVersion: '0.1.0',
          state: UpdateState.checking,
          mode: UpdateMode.manual,
        ),
      );
      await check;
      await attemptedDownload;
      await owner.dispose();
    },
  );
  test('retirement fences a late preference acknowledgement', () async {
    final clock = _Clock();
    final port = _Port(clock, attempt: clock.utc);
    final owner = _owner(port, clock);
    await owner.start();
    port.enabling = Completer<void>();
    final setting = owner.setMode(UpdateMode.manual);
    for (var step = 0; step < 5; step++) {
      await Future<void>.value();
    }
    await owner.stopAdmission();
    port.enabling!.complete();
    await setting;
    expect(owner.snapshot.mode, UpdateMode.notify);
    expect(port.enabled, isFalse);
    expect(clock.active, isEmpty);
    await owner.dispose();
  });
  test(
    'acknowledged disable or deferral gates a stale scheduled timer',
    () async {
      for (final defer in [false, true]) {
        final clock = _Clock();
        final port = _Port(clock, attempt: clock.utc - (defer ? 61 : 59));
        if (defer) {
          port.state = UpdateState.available;
          port.offer = _offer;
        }
        final owner = _owner(port, clock);
        await owner.start();
        final delayed = Completer<UpdateSnapshot>();
        port.reply = delayed;
        final command = defer
            ? owner.defer()
            : owner.setMode(UpdateMode.manual);
        for (var step = 0; step < 10; step++) {
          await Future<void>.value();
        }
        await clock.advance(const Duration(seconds: 1));
        expect(port.checks, 0);
        if (defer) {
          expect(owner.snapshot.state, UpdateState.idle);
        } else {
          expect(owner.snapshot.mode, UpdateMode.manual);
          expect(clock.active, isEmpty);
        }
        delayed.complete(
          UpdateSnapshot(
            currentVersion: '0.1.0',
            mode: defer ? UpdateMode.notify : UpdateMode.manual,
            lastAttempt: port.attempt,
            deferredUntil: port.deferred,
          ),
        );
        await command;
        port.reply = null;
        await owner.check(); // Explicit manual action remains available.
        expect(port.checks, 1);
        await owner.dispose();
      }
    },
  );
  test('disable and cancel survive a delayed command snapshot', () async {
    for (final disable in [false, true]) {
      final clock = _Clock();
      final port = _Port(clock, enabled: disable);
      final owner = _owner(port, clock);
      await owner.start();
      final delayed = Completer<UpdateSnapshot>();
      port.reply = delayed;
      Future<void>? checking;
      if (disable) {
        await clock.advance(Duration.zero);
      } else {
        checking = owner.check();
        for (var step = 0; step < 10; step++) {
          await Future<void>.value();
        }
      }
      expect(port.checks, 1);
      port.reply = null;
      if (disable) {
        await owner.setMode(UpdateMode.manual);
        expect(port.enabled, isFalse);
      } else {
        await owner.cancel();
      }
      expect(port.cancels, 1);
      delayed.complete(
        const UpdateSnapshot(
          currentVersion: '0.1.0',
          state: UpdateState.checking,
        ),
      );
      await checking;
      await owner.drain();
      expect(owner.snapshot.state, UpdateState.failed);
      expect(owner.snapshot.mode, UpdateMode.manual);
      await owner.dispose();
    }
  });
  test(
    'disabled manual check bypasses schedule without enabling or downloading',
    () async {
      final clock = _Clock();
      final manualPort = _Port(clock, enabled: false, attempt: clock.utc);
      final owner = _owner(manualPort, clock);
      await owner.start();
      expect(clock.active, isEmpty);
      await owner.check();
      expect(manualPort.checks, 1);
      expect(manualPort.enabled, isFalse);
      expect(manualPort.downloads, 0);
      manualPort.state = UpdateState.available;
      manualPort.offer = _offer;
      await clock.advance(const Duration(milliseconds: 500));
      expect(owner.snapshot.offer?.setupSize, 123456);
      expect(clock.active, isEmpty);
      expect(manualPort.downloads, 0);
      await owner.dispose();
    },
  );

  test('native observes rollback before waiting one hour', () async {
    final clock = _Clock();
    final port = _Port(clock, attempt: clock.utc + 1800);
    final owner = _owner(port, clock);
    await owner.start();
    await clock.advance(Duration.zero);
    expect(port.scheduledCalls, 1);
    expect(owner.snapshot.lastAttempt, 101800);
    expect(owner.snapshot.clockRecoveryUntil, 103600);
    await clock.advance(const Duration(seconds: 3599));
    await owner.refresh();
    expect(port.checks, 0);
    await clock.advance(const Duration(seconds: 1));
    expect(port.checks, 1);
    await owner.dispose();
  });

  test('a new check can reuse the old future UTC second', () async {
    final clock = _Clock();
    final port = _Port(clock, attempt: clock.utc + 3600);
    final owner = _owner(port, clock);
    await owner.start();
    await clock.advance(Duration.zero);
    await clock.advance(const Duration(hours: 1));
    expect(port.checks, 1);
    port.state = UpdateState.current;
    await owner.refresh();
    await clock.advance(const Duration(seconds: 59));
    expect(port.checks, 1);
    await clock.advance(const Duration(seconds: 1));
    expect(port.checks, 2);
    await owner.dispose();
  });

  test('rollback preserves an older durable deferral', () async {
    final clock = _Clock();
    final attempt = clock.utc + 7200;
    final deferred = attempt + 86400;
    final port = _Port(clock, attempt: attempt)..deferred = deferred;
    final owner = _owner(port, clock);
    await owner.start();
    await clock.advance(Duration.zero);
    expect(owner.snapshot.deferredUntil, deferred);
    await clock.advance(const Duration(hours: 1));
    expect(port.checks, 0);
    await clock.advance(Duration(seconds: deferred - clock.utc - 1));
    expect(port.checks, 0);
    await clock.advance(const Duration(seconds: 1));
    expect(port.checks, 1);
    await owner.dispose();
  });

  test(
    'a forward UTC jump after rollback still waits a monotonic hour',
    () async {
      final clock = _Clock();
      final port = _Port(clock, attempt: clock.utc + 1800);
      final owner = _owner(port, clock);
      await owner.start();
      await clock.advance(Duration.zero);
      expect(owner.snapshot.clockRecoveryUntil, 103600);
      clock.utc += 7200;
      await clock.advance(const Duration(seconds: 3599), moveUtc: false);
      expect(port.checks, 0);
      await clock.advance(const Duration(seconds: 1), moveUtc: false);
      expect(port.checks, 1);
      await owner.dispose();
    },
  );

  test(
    'a rollback report stays offline if UTC jumps before native reads it',
    () async {
      final clock = _Clock();
      final port = _Port(clock, attempt: clock.utc + 1800)
        ..beforeScheduledCheck = () => clock.utc += 7200;
      final owner = _owner(port, clock);
      await owner.start();
      await clock.advance(Duration.zero);
      expect(port.checks, 0);
      expect(owner.snapshot.clockRecoveryUntil, 110800);
      port.beforeScheduledCheck = null;
      await clock.advance(const Duration(seconds: 3599));
      expect(port.checks, 0);
      await clock.advance(const Duration(seconds: 1));
      expect(port.checks, 1);
      await owner.dispose();
    },
  );

  test(
    'a rollback noticed before the timer callback remains latched',
    () async {
      final clock = _Clock();
      final port = _Port(clock, attempt: clock.utc + 1800);
      final owner = _owner(port, clock);
      await owner.start();
      expect(clock.active.single.at, Duration.zero);
      expect(port.scheduledCalls, 0);
      clock.utc += 7200;
      await clock.advance(Duration.zero, moveUtc: false);
      expect(port.scheduledCalls, 1);
      expect(port.checks, 0);
      expect(owner.snapshot.clockRecoveryUntil, 110800);
      await clock.advance(const Duration(hours: 1));
      expect(port.checks, 1);
      await owner.dispose();
    },
  );

  test(
    'failed rollback storage is retried offline after a forward UTC jump',
    () async {
      final clock = _Clock();
      final port = _Port(clock, attempt: clock.utc + 1800)
        ..failNextScheduled = true;
      final owner = _owner(port, clock);
      await owner.start();
      await clock.advance(Duration.zero);
      expect(owner.error, 'STORAGE_IO');
      expect(port.scheduledCalls, 1);
      clock.utc += 7200;
      await clock.advance(const Duration(minutes: 1), moveUtc: false);
      expect(port.scheduledCalls, 2);
      expect(port.checks, 0);
      expect(owner.snapshot.clockRecoveryUntil, 110800);
      await clock.advance(const Duration(seconds: 3599));
      expect(port.checks, 0);
      await clock.advance(const Duration(seconds: 1));
      expect(port.checks, 1);
      await owner.dispose();
    },
  );

  test('a second rollback during recovery sets a new durable hour', () async {
    final clock = _Clock();
    final port = _Port(clock, attempt: clock.utc + 1800);
    final owner = _owner(port, clock);
    await owner.start();
    await clock.advance(Duration.zero);
    expect(port.scheduledCalls, 1);
    expect(owner.snapshot.clockRecoveryUntil, 103600);
    clock.utc -= 600;
    await clock.advance(const Duration(minutes: 1), moveUtc: false);
    expect(port.scheduledCalls, 2);
    expect(owner.snapshot.clockRecoveryUntil, 103000);
    await clock.advance(const Duration(seconds: 3599));
    expect(port.checks, 0);
    await clock.advance(const Duration(seconds: 1));
    expect(port.checks, 1);
    expect(port.downloads, 0);
    await owner.dispose();
  });

  test('temporary scheduled failure retries only while enabled', () async {
    for (final switchToManual in [false, true]) {
      final clock = _Clock();
      final port = _Port(clock)..failNextScheduled = true;
      final owner = _owner(port, clock);
      await owner.start();
      await clock.advance(Duration.zero);
      expect(owner.error, 'STORAGE_IO');
      expect(port.scheduledCalls, 1);
      if (switchToManual) await owner.setMode(UpdateMode.manual);
      await clock.advance(const Duration(seconds: 59));
      expect(port.scheduledCalls, 1);
      await clock.advance(const Duration(seconds: 1));
      expect(port.scheduledCalls, switchToManual ? 1 : 2);
      expect(owner.error, isNull);
      await owner.dispose();
    }
  });

  test('an unresolved switch from manual recovers by reading only', () async {
    final clock = _Clock();
    final port = _Port(clock, enabled: false, attempt: clock.utc);
    final owner = _owner(port, clock);
    await owner.start();
    port
      ..failModeAcknowledgement = true
      ..failSnapshots = true;
    await owner.setMode(UpdateMode.notify);
    expect(owner.error, 'STORAGE_IO');
    expect(owner.snapshot.mode, UpdateMode.manual);
    port.failSnapshots = false;
    await clock.advance(const Duration(minutes: 1), moveUtc: false);
    expect(owner.error, isNull);
    expect(owner.snapshot.mode, UpdateMode.notify);
    expect(port.scheduledCalls, 0);
    await owner.dispose();
  });

  test(
    'a failed post-check snapshot retries reading before scheduling',
    () async {
      for (final rollback in [false, true]) {
        final clock = _Clock();
        final port = _Port(clock, attempt: rollback ? clock.utc + 1800 : null)
          ..failNextSnapshotAfterCheck = true;
        final owner = _owner(port, clock);
        await owner.start();
        await clock.advance(Duration.zero);
        expect(port.scheduledCalls, 1);
        expect(owner.error, 'STORAGE_IO');
        expect(owner.snapshot.clockRecoveryUntil, isNull);
        port.state = UpdateState.current;
        await clock.advance(const Duration(seconds: 59));
        expect(owner.error, 'STORAGE_IO');
        await clock.advance(const Duration(seconds: 1));
        expect(owner.error, isNull);
        expect(
          owner.snapshot.state,
          rollback ? UpdateState.current : UpdateState.checking,
        );
        expect(owner.snapshot.clockRecoveryUntil, rollback ? 103600 : isNull);
        if (rollback) {
          expect(port.scheduledCalls, 1);
          await clock.advance(const Duration(minutes: 59));
        }
        expect(port.scheduledCalls, 2);
        await owner.dispose();
      }
    },
  );

  test(
    'disable cancels automatic check but retains user-confirmed download',
    () async {
      final clock = _Clock();
      final automaticPort = _Port(clock);
      final owner = _owner(automaticPort, clock);
      await owner.start();
      await clock.advance(Duration.zero);
      expect(automaticPort.checks, 1);
      await owner.setMode(UpdateMode.manual);
      expect(automaticPort.cancels, 1);
      automaticPort.state = UpdateState.available;
      automaticPort.offer = _offer;
      await owner.refresh();
      await owner.download(_changedOffer);
      expect(automaticPort.downloads, 0);
      await owner.download(_offer);
      expect(automaticPort.downloads, 1);
      await owner.setMode(UpdateMode.manual);
      expect(automaticPort.cancels, 1);
      expect(automaticPort.checks, 1);
      await owner.dispose();
    },
  );

  test('older snapshot cannot overwrite command refresh', () async {
    final clock = _Clock();
    final port = _Port(clock, enabled: false);
    final owner = _owner(port, clock);
    await owner.start();
    final oldReply = Completer<UpdateSnapshot>();
    port.reply = oldReply;
    final oldRead = owner.refresh();
    port.reply = null;
    port.state = UpdateState.available;
    port.offer = _offer;
    await owner.refresh();
    oldReply.complete(const UpdateSnapshot(currentVersion: 'late'));
    await oldRead;
    expect(owner.snapshot.offer?.version, _offer.version);
    await owner.dispose();
  });

  test(
    'retirement rejects late snapshot and drains outstanding work',
    () async {
      final clock = _Clock(), port = _Port(_Clock(), enabled: false);
      final owner = _owner(port, clock);
      await owner.start();
      port.reply = Completer<UpdateSnapshot>();
      final request = owner.refresh();
      await owner.stopAdmission();
      var drained = false;
      final draining = owner.drain().then((_) => drained = true);
      await Future<void>.value();
      expect(drained, isFalse);
      port.reply!.complete(
        const UpdateSnapshot(currentVersion: 'foreign-late'),
      );
      await request;
      await draining;
      expect(owner.snapshot.currentVersion, '0.1.0');
      expect(clock.active, isEmpty);
      await owner.check();
      expect(port.checks, 0);
      await owner.dispose();
    },
  );

  test(
    'snapshot requires signed offer fields separate from observed length',
    () {
      final map = <Object?, Object?>{
        'state': 'available',
        'currentVersion': '0.1.0',
        'mode': 'notify',
        'policyGeneration': 0,
        'offerId': _offer.id,
        'targetVersion': '0.2.0',
        'notes': 'Исправления',
        'bytes': 0,
        'publishedUTC': 90000,
        'setupSize': 123456,
        'platform': 'windows-x64',
        'bootstrapAbi': 1,
        'storeFormat': 2,
        'compatibility': 'compatible',
        'compatibilityReason': 'Совместимо',
        'preparedVersion': '0.1.1',
        'preparedId': '20000000-0000-4000-8000-000000000001',
        'preparedAuthority': 'manual',
        'preparedCode': 'RELEASE_REVOKED',
      };
      final decoded = UpdateSnapshot.decode(map);
      expect(decoded.offer?.publishedUtc, 90000);
      expect(decoded.offer?.setupSize, 123456);
      expect(decoded.total, isNull);
      expect(decoded.preparedVersion, '0.1.1');
      expect(
        decoded.withMode(UpdateMode.manual).preparedCode,
        'RELEASE_REVOKED',
      );
      final orphan = {...map}..remove('preparedVersion');
      expect(
        () => UpdateSnapshot.decode(orphan),
        throwsA(isA<FormatException>()),
      );
      for (final key in [
        'publishedUTC',
        'setupSize',
        'platform',
        'bootstrapAbi',
        'storeFormat',
        'compatibility',
      ]) {
        final malformed = {...map}..remove(key);
        expect(
          () => UpdateSnapshot.decode(malformed),
          throwsA(isA<FormatException>()),
        );
      }
    },
  );
}
