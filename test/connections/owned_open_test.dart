import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'monitoring_channel_test.dart' show ChannelHarness, turns;

void main() {
  late ChannelHarness h;
  late Duration now;
  setUp(() async {
    h = ChannelHarness();
    await h.client.authenticated;
    now = const Duration(seconds: 11);
  });
  tearDown(() => h.dispose());
  void success(int id) =>
      h.send(SSH_Message_Channel_Success(recipientChannel: id));
  void reject(int id) => h.send(
    SSH_Message_Channel_Open_Failure(
      recipientChannel: id,
      reasonCode: 4,
      description: 'no more sessions',
      languageTag: '',
    ),
  );
  void confirm(int id) => h.send(
    SSH_Message_Channel_Confirmation(
      recipientChannel: id,
      senderChannel: 123,
      initialWindowSize: 65536,
      maximumPacketSize: 32768,
      data: Uint8List(0),
    ),
  );
  for (final kind in ['pty', 'exec', 'sftp']) {
    late Completer<int> opening;
    late Completer<void> gate;
    late Future<void> retired;
    Future<String?> begin({bool delay = false, int? pauseAt}) async {
      opening = Completer<int>();
      gate = Completer<void>();
      Future<void> send(
        Uint8List bytes,
        void Function() check,
        void Function() committed,
        SSHOwnedPacketWait wait,
      ) async {
        if (bytes.first == 90) {
          opening.complete(
            SSH_Message_Channel_Open.decode(bytes).senderChannel,
          );
          if (delay) await gate.future;
        }
        if (bytes.first == pauseAt) await gate.future;
        check();
        if (!h.client.trySendOwnedPacket(bytes)) throw StateError('rekey');
        committed();
      }

      if (kind == 'exec') {
        final op = h.client.startOwnedExec(
          'true',
          send: send,
          onData: (_, _) {},
          monotonicNow: () => now,
        );
        retired = op.retired;
        return (await op.result).failure;
      }
      if (kind == 'pty') {
        final op = h.client.startOwnedPty(
          SSHOwnedPtyOptions(
            send: send,
            onData: (_) {},
            monotonicNow: () => now,
          ),
        );
        retired = op.retired;
        try {
          (await op.opened).abort();
          return null;
        } on SSHOwnedPtyError catch (e) {
          return e.reason;
        }
      }
      final op = h.client.startOwnedSftp(send: send, monotonicNow: () => now);
      retired = op.retired;
      try {
        await op.ready;
        op.abort();
        return null;
      } on SSHOwnedSftpError catch (e) {
        return e.code;
      }
    }

    for (final failure in [true, false]) {
      test(
        '$kind ignores premature OPEN reply failure=$failure without disturbing another channel',
        () async {
          h.onOpen = (_) => h.accept();
          final other = h.client.startOwnedExec(
            'true',
            onData: (_, _) {},
            send: (bytes, check, commit, wait) async {
              check();
              h.client.trySendOwnedPacket(bytes);
              commit();
            },
          );
          await turns();
          h.onOpen = null;
          final result = begin(delay: true);
          final id = await opening.future;
          if (failure) {
            reject(id);
          } else {
            confirm(id);
          }
          await turns();
          gate.complete();
          expect(await result, 'SSH_CHANNEL_OPEN_FAILED');
          await retired;
          await turns();
          expect(h.opens, hasLength(1));
          expect(h.client.sessionChannelsUsed, 1);
          expect(h.client.isClosed, false);
          expect(other.isRetired, false);
          other.abort();
          await other.retired;
        },
      );
    }
    test('$kind suppresses OPEN at send deadline', () async {
      final result = begin(delay: true);
      await opening.future;
      now += const Duration(seconds: 5);
      gate.complete();
      expect(await result, 'SSH_CHANNEL_OPEN_TIMEOUT');
      await retired;
      expect(h.opens, isEmpty);
    });
    for (final ms in [4999, 5000]) {
      test('$kind classifies rejection at ${ms}ms', () async {
        final result = begin();
        final id = await opening.future;
        await turns();
        now += Duration(milliseconds: ms);
        reject(id);
        expect(
          await result,
          ms == 4999 ? 'SSH_CHANNEL_LIMIT' : 'SSH_CHANNEL_OPEN_TIMEOUT',
        );
        await retired;
      });
      if (kind != 'exec') {
        test('$kind OPEN confirmation at ${ms}ms', () async {
          final result = begin();
          final id = await opening.future;
          await turns();
          h.onRequest = (_) => success(id);
          now += Duration(milliseconds: ms);
          confirm(id);
          expect(
            await result,
            ms == 4999 ? isNull : 'SSH_CHANNEL_OPEN_TIMEOUT',
          );
          await retired;
          expect(h.requests.isEmpty, ms == 5000);
        });
      }
    }
    if (kind == 'sftp') {
      for (final accepted in [false, true]) {
        test('SFTP subsystem reply at deadline, accepted=$accepted', () async {
          h.onOpen = (_) => h.accept();
          final result = begin();
          final id = await opening.future;
          await turns();
          now += const Duration(seconds: 5);
          if (accepted) {
            success(id);
          } else {
            h.send(SSH_Message_Channel_Failure(recipientChannel: id));
          }
          expect(await result, 'SSH_CHANNEL_OPEN_TIMEOUT');
          await retired;
        });
      }
    }
    if (kind == 'pty') {
      test(
        'PTY response before socket admission cannot start the shell',
        () async {
          h.onOpen = (_) => h.accept();
          final result = begin(pauseAt: 98);
          final id = await opening.future;
          await turns();
          success(id);
          await turns();
          gate.complete();
          expect(await result, isNotNull);
          await retired;
          expect(h.requests, isEmpty);
        },
      );
    }
  }
}
