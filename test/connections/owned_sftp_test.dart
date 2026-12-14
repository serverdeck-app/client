import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'monitoring_channel_test.dart' show ChannelHarness, turns;

void main() {
  late ChannelHarness h;
  setUp(() async {
    h = ChannelHarness();
    await h.client.authenticated;
    h.onOpen = (_) => h.accept();
    h.onRequest = (req) {
      expect(req.requestType, 'subsystem');
      h.send(
        SSH_Message_Channel_Success(
          recipientChannel: h.opens.single.senderChannel,
        ),
      );
    };
  });
  tearDown(() => h.dispose());
  SSHOwnedSftp open({
    Completer<void>? subsystem,
    Completer<void>? hold,
    void Function()? guardData,
  }) => h.client.startOwnedSftp(
    send: (payload, guard, committed, wait) async {
      if (payload.first == 98 && subsystem != null) await subsystem.future;
      if (payload.first == 94) {
        if (hold != null) await hold.future;
        guardData?.call();
      }
      guard();
      if (!h.client.trySendOwnedPacket(payload)) throw StateError('rekey');
      committed();
    },
  );
  for (final failure in [false, true]) {
    test('ignore uncommitted OPEN response, failure=$failure', () async {
      final wait = Completer<void>();
      final opening = Completer<int>();
      final op = h.client.startOwnedSftp(
        send: (payload, guard, committed, deadline) async {
          if (payload.first == 90) {
            opening.complete(
              SSH_Message_Channel_Open.decode(payload).senderChannel,
            );
            await wait.future;
          }
          guard();
          if (!h.client.trySendOwnedPacket(payload)) throw StateError('rekey');
          committed();
        },
      );
      final id = await opening.future;
      if (failure) {
        h.send(
          SSH_Message_Channel_Open_Failure(
            recipientChannel: id,
            reasonCode: 4,
            description: 'no more sessions',
            languageTag: '',
          ),
        );
      } else {
        h.send(
          SSH_Message_Channel_Confirmation(
            recipientChannel: id,
            senderChannel: 17,
            initialWindowSize: 65536,
            maximumPacketSize: 32768,
            data: Uint8List(0),
          ),
        );
      }
      await turns();
      wait.complete();
      await expectLater(
        op.ready,
        throwsA(
          isA<SSHOwnedSftpError>().having(
            (e) => e.code,
            'code',
            'SSH_CHANNEL_OPEN_FAILED',
          ),
        ),
      );
      await op.retired;
      await turns();
      expect(h.opens, isEmpty);
      expect(h.requests, isEmpty);
      expect(h.client.isClosed, false);
      expect(h.client.sessionChannelsUsed, 0);
    });
  }
  void success() => h.send(
    SSH_Message_Channel_Success(recipientChannel: h.opens.single.senderChannel),
  );
  Future<void> checkClose(SSHOwnedSftp op) async {
    await turns();
    expect(h.closes, 1);
    expect(h.client.sessionChannelsUsed, 1);
    expect(op.isRetired, false);
    h.send(
      SSH_Message_Channel_Close(recipientChannel: h.opens.single.senderChannel),
    );
    await op.retired;
    expect(h.client.sessionChannelsUsed, 0);
  }

  for (final immediate in [false, true]) {
    test('reject premature subsystem reply, immediate=$immediate', () async {
      h.replyClose = false;
      final gate = Completer<void>();
      if (immediate)
        h.onOpen = (_) {
          h.accept();
          success();
        };
      final op = open(subsystem: gate);
      await turns();
      if (!immediate) success();
      await turns();
      gate.complete();
      await expectLater(
        op.ready,
        throwsA(
          isA<SSHOwnedSftpError>().having(
            (e) => e.code,
            'code',
            'SSH_CHANNEL_OPEN_FAILED',
          ),
        ),
      );
      await checkClose(op);
      expect(h.packets, isNot(contains(94)));
      expect(h.requests, isEmpty);
    });
  }
  test('duplicate subsystem reply aborts only the affected channel', () async {
    h.replyClose = false;
    final op = open();
    final sftp = await op.ready;
    await turns();
    success();
    await expectLater(sftp.handshake, throwsA(anything));
    await checkClose(op);
    expect(h.client.isClosed, false);
  });
  test(
    'subsystem rejection never starts SFTP and holds capacity until CLOSE',
    () async {
      h.replyClose = false;
      h.onRequest = (_) => h.send(
        SSH_Message_Channel_Failure(
          recipientChannel: h.opens.single.senderChannel,
        ),
      );
      final op = open();
      await expectLater(
        op.ready,
        throwsA(
          isA<SSHOwnedSftpError>().having((e) => e.code, 'code', 'UNSUPPORTED'),
        ),
      );
      await turns();
      expect(h.packets, isNot(contains(94)));
      expect(h.client.sessionChannelsUsed, 1);
      h.send(
        SSH_Message_Channel_Close(
          recipientChannel: h.opens.single.senderChannel,
        ),
      );
      await op.retired;
      expect(h.client.sessionChannelsUsed, 0);
    },
  );
  for (final confirmed in [false, true]) {
    test(
      'transport loss before subsystem ACK, channel confirmed=$confirmed',
      () async {
        if (!confirmed) h.onOpen = null;
        h.onRequest = null;
        final op = open();
        await turns();
        expect(h.requests.length, confirmed ? 1 : 0);
        await h.client.close();
        await expectLater(
          op.ready,
          throwsA(
            isA<SSHOwnedSftpError>().having(
              (e) => e.code,
              'code',
              'SSH_CHANNEL_OPEN_FAILED',
            ),
          ),
        );
        await op.retired;
        expect(h.client.sessionChannelsUsed, 0);
      },
    );
  }
  test(
    'premature SFTP data cannot confirm an INIT awaiting admission',
    () async {
      final hold = Completer<void>();
      final op = open(hold: hold);
      final client = await op.ready;
      await turns();
      h.send(
        SSH_Message_Channel_Data(
          recipientChannel: h.opens.single.senderChannel,
          data: Uint8List.fromList([0, 0, 0, 5, 2, 0, 0, 0, 3]),
        ),
      );
      await turns();
      hold.complete();
      await expectLater(client.handshake, throwsA(anything));
      await op.retired;
      expect(h.packets, isNot(contains(94)));
    },
  );
  test('late open after abort is closed without a subsystem request', () async {
    h.onOpen = null;
    final op = open();
    await turns();
    op.abort();
    await expectLater(op.ready, throwsA(isA<SSHOwnedSftpError>()));
    expect(h.client.sessionChannelsClosing, 1);
    h.accept();
    await op.retired;
    expect(h.requests, isEmpty);
  });
  test('data still waiting for the socket cannot escape after abort', () async {
    final hold = Completer<void>();
    final op = open(hold: hold);
    final client = await op.ready;
    await turns();
    expect(h.packets, isNot(contains(94)));
    op.abort();
    hold.complete();
    await op.retired;
    await expectLater(client.handshake, throwsA(anything));
    expect(h.packets, isNot(contains(94)));
  });
  test(
    'ordered replies after INIT confirm serial renames on one channel',
    () async {
      final op = open();
      final client = await op.ready;
      void packet(List<int> data) => h.send(
        SSH_Message_Channel_Data(
          recipientChannel: h.opens.single.senderChannel,
          data: Uint8List.fromList(data),
        ),
      );
      await turns();
      packet([0, 0, 0, 5, 2, 0, 0, 0, 3]);
      await client.handshake;
      for (final id in [0, 1]) {
        final result = client.renameNoReplace('/tmp', '/target');
        await turns();
        packet([
          0,
          0,
          0,
          17,
          101,
          0,
          0,
          0,
          id,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
        ]);
        await result;
      }
      op.abort();
      await op.retired;
      expect(h.packets.where((v) => v == 94), hasLength(3));
    },
  );
  test('SFTP INIT and subsequent packets use current authorization', () async {
    var admission = true;
    var sent = 0;
    final op = open(
      guardData: () {
        if (!admission) throw StateError('revoked');
        sent++;
      },
    );
    final client = await op.ready;
    await turns();
    expect(sent, 1);
    h.send(
      SSH_Message_Channel_Data(
        recipientChannel: h.opens.single.senderChannel,
        data: Uint8List.fromList([0, 0, 0, 5, 2, 0, 0, 0, 3]),
      ),
    );
    await client.handshake;
    admission = false;
    await expectLater(client.stat('/example'), throwsA(anything));
    await op.retired;
    expect(h.packets.where((v) => v == 94), hasLength(1));
    expect(h.client.sessionChannelsUsed, 0);
  });
}
