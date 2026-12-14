import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'monitoring_channel_test.dart' show ChannelHarness, turns;

void main() {
  late ChannelHarness h;
  late List<(bool, int)> data;
  setUp(() async {
    data = [];
    h = ChannelHarness();
    await h.client.authenticated;
  });
  tearDown(() => h.dispose());
  SSHOwnedExec run({
    String command = 'printf "one"\n',
    bool failBefore = false,
    bool failAfter = false,
    Duration Function()? monotonicNow,
    Completer<void>? drain,
  }) => h.client.startOwnedExec(
    command,
    monotonicNow: monotonicNow,
    onData: (bytes, stderr) => data.add((stderr, bytes.length)),
    send: (payload, guard, committed, wait) async {
      guard();
      if (payload.first == 98 && failBefore) throw StateError('guard');
      if (!h.client.trySendOwnedPacket(payload)) throw StateError('rekey');
      committed();
      if (payload.first == 98 && failAfter) throw StateError('drain');
      if (drain != null && payload.first == 98) await drain.future;
    },
  );
  void accept() {
    h.onOpen = (_) => h.accept();
    h.onRequest = (request) {
      if (request.requestType == 'exec')
        h.send(
          SSH_Message_Channel_Success(
            recipientChannel: h.opens.last.senderChannel,
          ),
        );
    };
  }

  for (final entry in {
    'no more sessions': 'SSH_CHANNEL_LIMIT',
    'resource shortage': 'SSH_CHANNEL_OPEN_FAILED',
  }.entries) {
    test('open refusal: ${entry.key}', () async {
      h.onOpen = (o) => h.send(
        SSH_Message_Channel_Open_Failure(
          recipientChannel: o.senderChannel,
          reasonCode: 4,
          description: entry.key,
          languageTag: '',
        ),
      );
      final op = run();
      expect((await op.result).failure, entry.value);
      expect(op.sent, isFalse);
      await op.retired;
      expect(h.client.sessionChannelsUsed, 0);
    });
  }

  test(
    'status and EOF complete independently of the physical CLOSE receipt',
    () async {
      accept();
      h.replyClose = false;
      final op = run();
      await turns();
      final id = h.opens.single.senderChannel;
      h.send(SSH_Message_Channel_EOF(recipientChannel: id));
      h.send(
        SSH_Message_Channel_Request.exitStatus(
          recipientChannel: id,
          exitStatus: 0,
        ),
      );
      await turns();
      expect((await op.result).exitCode, 0);
      expect(op.isRetired, isFalse);
      expect(h.client.sessionChannelsClosing, 1);
      expect(h.closes, 1);
      h.send(SSH_Message_Channel_Close(recipientChannel: id));
      await op.retired;
      expect(h.client.sessionChannelsUsed, 0);
    },
  );

  test(
    'two simultaneous commands have independent channel and reply state',
    () async {
      h.replyClose = false;
      final one = run(command: 'one'), two = run(command: 'two');
      await turns();
      for (final o in h.opens.reversed) {
        h.send(
          SSH_Message_Channel_Confirmation(
            recipientChannel: o.senderChannel,
            senderChannel: 71 + o.senderChannel,
            initialWindowSize: 65536,
            maximumPacketSize: 32768,
            data: Uint8List(0),
          ),
        );
      }
      await turns();
      expect(h.requests.map((v) => v.command), ['two', 'one']);
      for (final o in h.opens.reversed) {
        final id = o.senderChannel;
        h.send(SSH_Message_Channel_Success(recipientChannel: id));
        h.send(
          SSH_Message_Channel_Request.exitStatus(
            recipientChannel: id,
            exitStatus: o == h.opens.first ? 0 : 3,
          ),
        );
        h.send(SSH_Message_Channel_Close(recipientChannel: id));
      }
      expect((await two.result).exitCode, 3);
      expect((await one.result).exitCode, 0);
      expect(h.client.sessionChannelsUsed, 0);
    },
  );

  test('local capacity is reserved before writer admission and freed on pre-send cancellation', () async {
    final hold = Completer<void>();
    final commands = List.generate(
      10,
      (_) => h.client.startOwnedExec(
        'held',
        onData: (_, _) {},
        send: (payload, guard, committed, wait) async {
          await hold.future;
          guard();
        },
      ),
    );
    expect(h.client.sessionChannelsUsed, 10);
    expect(() => run(), throwsA(isA<SSHChannelCapacityError>()));
    for (final cmd in commands) {
      cmd.cancel();
      await cmd.retired;
    }
    hold.complete();
    await turns();
    expect(h.client.sessionChannelsUsed, 0);
    expect(h.opens, isEmpty);
  });
  test(
    'exec denial proves rejection without manufacturing exit status',
    () async {
      h.onOpen = (_) => h.accept();
      h.onRequest = (_) => h.send(
        SSH_Message_Channel_Failure(
          recipientChannel: h.opens.single.senderChannel,
        ),
      );
      final op = run();
      final result = await op.result;
      expect(result.failure, 'SSH_EXEC_REJECTED');
      expect(result.exitCode, isNull);
      await op.retired;
    },
  );
  for (final timely in [false, true]) {
    test(
      'cancel only accepts status before the monotonic grace deadline, timely=$timely',
      () async {
        var elapsed = Duration.zero;
        accept();
        h.replyClose = false;
        final op = run(monotonicNow: () => elapsed);
        await turns();
        op.cancel();
        await turns();
        elapsed = Duration(milliseconds: timely ? 4999 : 5000);
        final id = h.opens.single.senderChannel;
        h.send(
          SSH_Message_Channel_Request.exitStatus(
            recipientChannel: id,
            exitStatus: 0,
          ),
        );
        await turns();
        elapsed = const Duration(seconds: 5);
        h.data(10);
        h.finish(status: null);
        final result = await op.result;
        expect(result.exitCode, timely ? 0 : null);
        expect(result.failure, timely ? null : 'COMMAND_RESULT_UNKNOWN');
        expect(data, isEmpty);
        expect(result.truncated, isTrue);
        await op.retired;
      },
    );
  }
  test('local CLOSE allows final inbound data without window credit or replies on a retired channel', () async {
    h.replyClose = false;
    accept();
    final first = run();
    await turns();
    first.cancel();
    await turns();
    expect(h.packets.last, 97);
    final afterClose = h.packets.length;
    final id = h.opens.single.senderChannel;
    h.data(32768);
    h.send(
      SSH_Message_Channel_Request.exec(
        recipientChannel: id,
        wantReply: true,
        command: 'unused',
      ),
    );
    await turns();
    expect(h.packets, hasLength(afterClose));
    expect(data, [(false, 32768)]);
    final next = run(command: 'next');
    await turns();
    h.data(32768);
    await turns();
    expect(h.packets.where((v) => v == 93), hasLength(1));
    h.finish(status: 0);
    expect((await next.result).exitCode, 0);
    h.send(
      SSH_Message_Channel_Request.exitStatus(
        recipientChannel: id,
        exitStatus: 3,
      ),
    );
    h.send(SSH_Message_Channel_Close(recipientChannel: id));
    expect((await first.result).exitCode, 3);
    await first.retired;
    expect(h.client.sessionChannelsUsed, 0);
  });

  test('contradictory status values cannot become success', () async {
    accept();
    final op = run();
    await turns();
    h.send(
      SSH_Message_Channel_Request.exitStatus(
        recipientChannel: h.opens.single.senderChannel,
        exitStatus: 5,
      ),
    );
    h.finish();
    expect((await op.result).failure, 'COMMAND_RESULT_UNKNOWN');
  });
  test('confirmed exit is retained on loss while draining', () async {
    accept();
    final op = run();
    await turns();
    h.send(
      SSH_Message_Channel_Request.exitStatus(
        recipientChannel: h.opens.single.senderChannel,
        exitStatus: 6,
      ),
    );
    await turns();
    await h.client.close();
    final result = await op.result;
    expect(result.exitCode, 6);
    expect(result.truncated, isTrue);
  });

  for (final lateAck in [true, false]) {
    test(
      'open deadline wins delayed reply before timer, confirmation=$lateAck',
      () async {
        var elapsed = const Duration(seconds: 11);
        h.replyClose = false;
        final op = run(monotonicNow: () => elapsed);
        await turns();
        final id = h.opens.single.senderChannel;
        elapsed += const Duration(seconds: 5);
        if (lateAck) {
          h.accept();
        } else {
          h.send(
            SSH_Message_Channel_Open_Failure(
              recipientChannel: id,
              reasonCode: 4,
              description: 'no more sessions',
              languageTag: '',
            ),
          );
        }
        await turns();
        expect((await op.result).failure, 'SSH_CHANNEL_OPEN_TIMEOUT');
        expect(h.requests, isEmpty);
        expect(h.client.sessionChannelsUsed, lateAck ? 1 : 0);
        if (lateAck) {
          expect(h.closes, 1);
          h.send(SSH_Message_Channel_Close(recipientChannel: id));
        }
        await op.retired;
        expect(h.client.sessionChannelsUsed, 0);
      },
    );
  }

  test(
    'stdin EOF precedes stalled drain and competing channel writes',
    () async {
      accept();
      h.replyClose = false;
      final drain = Completer<void>();
      final first = run(drain: drain);
      await turns();
      expect(h.packets, [90, 98, 96]);
      final second = run(command: 'other');
      await turns();
      expect(h.packets, [90, 98, 96, 90, 98, 96]);
      h.finish(status: 4);
      expect((await second.result).exitCode, 4);
      final id = h.opens.first.senderChannel;
      h.send(
        SSH_Message_Channel_Request.exitStatus(
          recipientChannel: id,
          exitStatus: 0,
        ),
      );
      h.send(SSH_Message_Channel_Close(recipientChannel: id));
      expect((await first.result).exitCode, 0);
      drain.complete();
      await turns();
      expect(h.packets.where((v) => v == 96), hasLength(2));
    },
  );

  for (final status in [0, 37, null]) {
    test(
      'exact exec with stdin EOF and two synchronous streams, status $status',
      () async {
        accept();
        final op = run();
        await turns();
        expect(h.requests.single.command, 'printf "one"\n');
        expect(h.requests.single.requestType, 'exec');
        expect(h.packets.where((v) => v == 96), hasLength(1));
        expect(h.packets, isNot(contains(94)));
        h.data(3);
        h.data(7, type: 1);
        h.finish(status: status);
        final result = await op.result;
        expect(data, [(false, 3), (true, 7)]);
        expect(result.exitCode, status);
        expect(
          result.failure,
          status == null ? 'COMMAND_RESULT_UNKNOWN' : null,
        );
        expect(result.sent, isTrue);
        await op.retired;
        expect(h.client.sessionChannelsUsed, 0);
      },
    );
  }
  test('denial before exec or ambiguous failure after commit keep different evidence', () async {
    accept();
    final refused = await run(failBefore: true).result;
    expect(refused.sent, isFalse);
    expect(h.requests, isEmpty);
    await turns();
    final ambiguous = await run(failAfter: true).result;
    expect(ambiguous.sent, isTrue);
    expect(ambiguous.failure, 'COMMAND_RESULT_UNKNOWN');
    await turns();
    expect(h.requests, hasLength(1));
  });
  test(
    'cancel before confirmation never sends the command after late ACK',
    () async {
      h.replyClose = false;
      final op = run();
      await turns();
      op.cancel();
      expect((await op.result).sent, isFalse);
      h.accept();
      await turns();
      expect(h.requests, isEmpty);
      expect(h.closes, 1);
      expect(h.client.sessionChannelsClosing, 1);
      h.send(
        SSH_Message_Channel_Close(
          recipientChannel: h.opens.single.senderChannel,
        ),
      );
      await op.retired;
      expect(h.client.sessionChannelsUsed, 0);
    },
  );
  for (final signal in ['TERM', 'KILL', null]) {
    test(
      'cancel requests TERM once, requires proof of termination $signal',
      () async {
        accept();
        h.replyClose = false;
        final op = run();
        await turns();
        op.cancel();
        op.cancel();
        await turns();
        expect(h.requests.last.signalName, 'TERM');
        expect(h.requests, hasLength(2));
        expect(h.closes, 1);
        if (signal != null)
          h.send(
            SSH_Message_Channel_Request.exitSignal(
              recipientChannel: h.opens.single.senderChannel,
              exitSignalName: signal,
              errorMessage: '',
              languageTag: '',
            ),
          );
        h.finish(status: null);
        final result = await op.result;
        expect(result.terminated, signal == 'TERM');
        expect(
          result.failure,
          signal == 'TERM' ? null : 'COMMAND_RESULT_UNKNOWN',
        );
      },
    );
  }
  test('exit beats cancel, channel stays reserved until peer CLOSE', () async {
    accept();
    h.replyClose = false;
    final op = run();
    await turns();
    op.cancel();
    await turns();
    expect(h.client.sessionChannelsUsed, 1);
    h.finish(status: 5);
    expect((await op.result).exitCode, 5);
    await op.retired;
    expect(h.client.sessionChannelsUsed, 0);
  });
  test('transport loss after send cannot be mistaken for success', () async {
    accept();
    final op = run();
    await turns();
    await h.client.close();
    expect((await op.result).failure, 'COMMAND_RESULT_UNKNOWN');
    await op.retired;
  });
}
