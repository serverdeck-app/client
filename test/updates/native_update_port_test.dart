import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/runtime/native_platform.dart';
import 'package:serverdeck/updates/update_owner.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('updates-port-unit');
  const id = '10000000-0000-4000-8000-000000000001';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test(
    'automatic reservation, shutdown and cancellation use the current epoch',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      final platform = NativePlatform(
        epoch: 'automatic-owner',
        channel: channel,
      );
      expect(
        await platform.reserveAutomaticUpdate('0.2.0', id, 0x100000000),
        isTrue,
      );
      expect(await platform.beginAutomaticShutdown(), isTrue);
      await platform.cancelAutomaticUpdate();
      await platform.cancelAutomaticUpdate(resumeOwner: true);
      expect(await platform.recoverAutomaticShutdown(), isTrue);
      expect(await platform.restore(), isTrue);
      expect(await platform.restore(afterShutdownFailure: true), isTrue);
      expect(calls.map((call) => call.method), [
        'runtime.requestAutomaticUpdateRestart',
        'runtime.beginAutomaticUpdateShutdown',
        'runtime.cancelAutomaticUpdateRestart',
        'runtime.cancelAutomaticUpdateRestart',
        'runtime.recoverAutomaticUpdateShutdown',
        'window.restore',
        'window.restore',
      ]);
      expect(calls.map((call) => call.arguments), [
        {
          'ownerEpoch': 'automatic-owner',
          'version': '0.2.0',
          'preparedId': id,
          'policyGeneration': 0x100000000,
        },
        {'ownerEpoch': 'automatic-owner'},
        {'ownerEpoch': 'automatic-owner'},
        {'ownerEpoch': 'automatic-owner', 'resumeOwner': true},
        {'ownerEpoch': 'automatic-owner'},
        {'ownerEpoch': 'automatic-owner'},
        {'ownerEpoch': 'automatic-owner', 'afterShutdownFailure': true},
      ]);
    },
  );
  test(
    'restart request is restricted to owner epoch and exact version',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return true;
      });
      final platform = NativePlatform(epoch: 'unit-owner', channel: channel);
      expect(await platform.requestUpdateRestart('0.1.1', id), isTrue);
      expect(calls.single.method, 'runtime.requestUpdateRestart');
      expect(calls.single.arguments, {
        'ownerEpoch': 'unit-owner',
        'version': '0.1.1',
        'preparedId': id,
      });
      expect(
        PlatformSnapshot.decode({
          'ownerEpoch': 'unit-owner',
          'seq': 2,
          'windowState': 'visible',
          'trayAvailable': true,
          'osEnding': false,
          'exitRequested': true,
          'updateRestartRequested': true,
        }).updateRestartRequested,
        isTrue,
      );
    },
  );
  testWidgets('native stop and drain use same epoch and wait for termination', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    var polls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'updates.drained') return ++polls >= 2;
      return null;
    });
    final port = NativeUpdatePort(
      NativePlatform(epoch: 'owner', channel: channel),
    );
    await port.stopAdmission();
    var done = false;
    final draining = port.drain().then((_) => done = true);
    await tester.pump();
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 25));
    await draining;
    expect(done, isTrue);
    expect(calls.map((c) => c.method), [
      'updates.stopAdmission',
      'updates.drained',
      'updates.drained',
    ]);
    expect(
      calls.every((c) => (c.arguments as Map)['ownerEpoch'] == 'owner'),
      isTrue,
    );
    messenger.setMockMethodCallHandler(channel, (_) async => 'drained');
    await expectLater(port.drain(), throwsA(isA<FormatException>()));
  });
  test('only typed owner-scoped update arguments cross the channel', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if ([
        'updates.snapshot',
        'updates.setMode',
        'updates.retrySchedule',
        'updates.defer',
      ].contains(call.method)) {
        return {
          'state': 'current',
          'currentVersion': '0.1.0',
          'mode': 'automatic',
          'policyGeneration': 3,
          'bytes': 0,
        };
      }
      if (call.method == 'updates.check' || call.method == 'updates.download')
        return true;
      return null;
    });
    final port = NativeUpdatePort(
      NativePlatform(epoch: 'unit-owner', channel: channel),
    );
    expect((await port.snapshot()).state, UpdateState.current);
    expect(await port.check(UpdateCheckOrigin.scheduled), isTrue);
    expect(await port.check(UpdateCheckOrigin.restart), isTrue);
    expect(await port.download('0.2.0', id), isTrue);
    await port.cancel();
    expect((await port.setMode(UpdateMode.automatic)).policyGeneration, 3);
    await port.retrySchedule();
    await port.defer();
    expect(calls.map((c) => c.method), [
      'updates.snapshot',
      'updates.check',
      'updates.check',
      'updates.download',
      'updates.cancel',
      'updates.setMode',
      'updates.retrySchedule',
      'updates.defer',
    ]);
    expect(calls.map((c) => c.arguments), [
      {'ownerEpoch': 'unit-owner'},
      {'ownerEpoch': 'unit-owner', 'origin': 'scheduled'},
      {'ownerEpoch': 'unit-owner', 'origin': 'restart'},
      {'ownerEpoch': 'unit-owner', 'version': '0.2.0', 'offerId': id},
      {'ownerEpoch': 'unit-owner'},
      {'ownerEpoch': 'unit-owner', 'mode': 'automatic'},
      {'ownerEpoch': 'unit-owner'},
      {'ownerEpoch': 'unit-owner'},
    ]);
  });
  test(
    'rejects malformed admissions and preserves native stale-epoch rejection',
    () async {
      final port = NativeUpdatePort(
        NativePlatform(epoch: 'old', channel: channel),
      );
      messenger.setMockMethodCallHandler(channel, (_) async => 'accepted');
      await expectLater(
        port.check(UpdateCheckOrigin.manual),
        throwsA(isA<FormatException>()),
      );
      await expectLater(port.snapshot(), throwsA(isA<FormatException>()));
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'STALE_EPOCH'),
      );
      await expectLater(
        port.download('0.2.0', id),
        throwsA(
          isA<PlatformException>().having((e) => e.code, 'code', 'STALE_EPOCH'),
        ),
      );
    },
  );
}
