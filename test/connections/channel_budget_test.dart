import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/message/msg_channel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'monitoring_channel_test.dart' show ChannelHarness, turns;

void main() {
  late ChannelHarness h;
  setUp(() async {
    h = ChannelHarness();
    await h.client.authenticated;
  });
  tearDown(() => h.dispose());

  SSHOwnedPtyOperation open() => h.client.startOwnedPty(
    SSHOwnedPtyOptions(
      onData: (_) {},
      send: (bytes, guard, committed, wait) async {
        guard();
        if (!h.client.trySendOwnedPacket(bytes)) throw StateError('rekey');
        committed();
      },
    ),
  );

  test(
    '1000 completed checks each restore the original channel count',
    () async {
      h.onOpen = (_) => h.accept();
      h.onRequest = (_) {
        h.send(
          SSH_Message_Channel_Success(
            recipientChannel: h.opens.last.senderChannel,
          ),
        );
        h.finish();
      };
      for (var i = 0; i < 1000; i++) {
        final result = await h.client.startBoundedExec('synthetic read').result;
        expect(result.failure, isNull);
        expect(h.client.sessionChannelsUsed, 0);
      }
      expect(h.opens, hasLength(1000));
    },
  );

  test(
    'mixed channels reserve before send and hold until peer close',
    () async {
      h.replyClose = false;
      final consoles = List.generate(9, (_) => open());
      final read = h.client.startBoundedExec('synthetic read');
      await turns();
      expect(h.client.sessionChannelsUsed, 10);
      expect(
        () => open(),
        throwsA(
          isA<SSHOwnedPtyError>().having(
            (e) => e.reason,
            'reason',
            'SSH_LOCAL_CAPACITY',
          ),
        ),
      );
      await expectLater(
        h.client.sftp(),
        throwsA(isA<SSHChannelCapacityError>()),
      );
      expect(h.opens, hasLength(10));
      read.cancel();
      for (final console in consoles) {
        console.cancel();
      }
      h.accept();
      await turns();
      expect(h.client.sessionChannelsUsed, 10);
      expect(h.requests, isEmpty);
      h.send(
        SSH_Message_Channel_Close(recipientChannel: h.opens.last.senderChannel),
      );
      await turns();
      expect(h.client.sessionChannelsUsed, 9);
      final next = open();
      await turns();
      expect(h.client.sessionChannelsUsed, 10);
      next.cancel();
    },
  );

  test('ten active PTYs prevent a first collector until peer CLOSE', () async {
    h.onOpen = (_) => h.accept();
    h.onRequest = (_) => h.send(
      SSH_Message_Channel_Success(recipientChannel: h.opens.last.senderChannel),
    );
    final terminals = <SSHOwnedPtySession>[];
    for (var i = 0; i < 10; i++) {
      terminals.add(await open().opened);
    }
    expect(h.client.sessionChannelsClosing, 0);
    expect(
      (await h.client.startBoundedExec('read').result).failure,
      SSHBoundedExecFailure.localCapacity,
    );
    expect(h.opens, hasLength(10));
    h.replyClose = false;
    terminals.last.abort();
    await turns();
    expect(h.client.sessionChannelsClosing, 1);
    expect(
      (await h.client.startBoundedExec('read').result).failure,
      SSHBoundedExecFailure.localCapacity,
    );
    expect(h.opens, hasLength(10));
    h.send(
      SSH_Message_Channel_Close(recipientChannel: h.opens.last.senderChannel),
    );
    await turns();
    expect(h.client.sessionChannelsClosing, 0);
    h.onRequest = (_) {
      h.send(
        SSH_Message_Channel_Success(
          recipientChannel: h.opens.last.senderChannel,
        ),
      );
      h.finish();
    };
    expect((await h.client.startBoundedExec('read').result).failure, isNull);
    expect(h.opens, hasLength(11));
    expect(h.client.sessionChannelsUsed, 9);
  });

  for (final entry in {
    'no more sessions': 'SSH_CHANNEL_LIMIT',
    'resource shortage': 'SSH_CHANNEL_OPEN_FAILED',
    'channel open failed': 'SSH_CHANNEL_OPEN_FAILED',
    'not a no more sessions refusal': 'SSH_CHANNEL_OPEN_FAILED',
  }.entries) {
    test(
      'open rejection classifies only explicit evidence ${entry.key}',
      () async {
        h.onOpen = (request) => h.send(
          SSH_Message_Channel_Open_Failure(
            recipientChannel: request.senderChannel,
            reasonCode: 4,
            description: entry.key,
            languageTag: '',
          ),
        );
        await expectLater(
          open().opened,
          throwsA(
            isA<SSHOwnedPtyError>().having(
              (e) => e.reason,
              'reason',
              entry.value,
            ),
          ),
        );
        expect(h.client.sessionChannelsUsed, 0);
        final result = await h.client.startBoundedExec('read').result;
        expect(
          result.failure,
          entry.value == 'SSH_CHANNEL_LIMIT'
              ? SSHBoundedExecFailure.channelLimit
              : SSHBoundedExecFailure.openFailed,
        );
        expect(h.client.sessionChannelsUsed, 0);
      },
    );
  }
}
