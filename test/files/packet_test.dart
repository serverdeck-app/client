import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/sftp/sftp_packet.dart';
import 'package:dartssh2/src/ssh_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/preview.dart';
import 'package:serverdeck/files/sftp_port.dart';
import 'package:serverdeck/operations/file_protocol.dart';

import 'fakes.dart';

/// Keep the request ID and outer frame length correct, including any damage.
final class _ReplyChannel extends Fake implements SSHChannel {
  _ReplyChannel(this.reply);

  final Uint8List Function(Uint8List request, int id) reply;
  final _stream = StreamController<SSHChannelData>();

  @override
  Stream<SSHChannelData> get stream => _stream.stream;
  @override
  Future<void> close() => _stream.close();

  @override
  void addData(Uint8List data, {int? type}) {
    final request = Uint8List.sublistView(data, 4);
    final payload = request.first == SftpInitPacket.packetType
        ? SftpVersionPacket(3, {'posix-rename@openssh.com': '1'}).encode()
        : reply(request, ByteData.sublistView(request).getUint32(1));
    final frame = Uint8List(4 + payload.length)..setAll(4, payload);
    ByteData.sublistView(frame).setUint32(0, payload.length);
    // A final byte delivered separately still belongs to this reply.
    _stream.add(SSHChannelData(frame.sublist(0, frame.length - 1)));
    _stream.add(SSHChannelData(frame.sublist(frame.length - 1)));
  }

  SftpClient connect() {
    final client = SftpClient(this, acceptSerialReply: () {});
    addTearDown(client.close);
    return client;
  }
}

Uint8List _status(int id, int code) => SftpStatusPacket(
  requestId: id,
  code: code,
  message: 'Ответ',
  language: 'ru',
).encode();

Uint8List _extra(Uint8List data) => Uint8List.fromList([...data, 0]);
Uint8List _handle(int id) =>
    SftpHandlePacket(id, Uint8List.fromList([0, 0xff])).encode();

void main() {
  final directory = SftpFileAttrs(mode: const SftpFileMode.value(0x41c0));
  final invalidReplies = <String, Uint8List Function(int)>{
    'trailing OK byte': (id) => _extra(_status(id, SftpStatusCode.ok)),
    'trailing denial byte': (id) =>
        _extra(_status(id, SftpStatusCode.permissionDenied)),
    'truncated language': (id) {
      final packet = _status(id, SftpStatusCode.ok);
      return packet.sublist(0, packet.length - 1);
    },
    'unknown reply type': (id) => _status(id, SftpStatusCode.ok)..[0] = 0xff,
  };
  for (final reply in invalidReplies.entries) {
    test('MKDIR with ${reply.key} leaves the outcome unknown', () async {
      late TestFiles host;
      var attempts = 0;
      final channel = _ReplyChannel((request, id) {
        switch (request.first) {
          case SftpRealpathPacket.packetType:
            return SftpNamePacket(id, [
              SftpName(filename: '/', longname: '', attr: directory),
            ]).encode();
          case SftpLStatPacket.packetType:
            return SftpLStatPacket.decode(request).path == '/'
                ? SftpAttrsPacket(id, directory).encode()
                : _status(id, SftpStatusCode.noSuchFile);
          case SftpOpenDirPacket.packetType:
            return _handle(id);
          case SftpReadDirPacket.packetType:
            return _status(id, SftpStatusCode.eof);
          case SftpClosePacket.packetType:
            return _status(id, SftpStatusCode.ok);
          case SftpMkdirPacket.packetType:
            host.current.send();
            attempts++;
            return reply.value(id);
          default:
            fail('Unexpected request');
        }
      });
      host = TestFiles(channel.connect());
      final owner = host.owner();
      addTearDown(owner.dispose);
      expect((await owner.enter(host.profile)).outcome, FileOutcome.ok);
      final change = owner.mkdir();
      await tick();
      owner.confirm(owner.prompt!, name: 'new');
      final result = await change;
      expect(result.outcome, FileOutcome.unknown);
      expect(result.issue, 'INVALID_RESPONSE');
      expect(owner.stale, isTrue);
      expect((await owner.mkdir()).issue, 'STALE');
      expect(attempts, 1);
    });
  }

  test('012 only accepts complete STATUS for both rename variants', () async {
    for (final replace in [false, true]) {
      final client = _ReplyChannel(
        (_, id) => _extra(_status(id, SftpStatusCode.ok)),
      ).connect();
      await expectLater(
        replace
            ? client.renamePosix('/temp', '/target')
            : client.renameNoReplace('/temp', '/target'),
        throwsA(predicate<Object>((e) => fileFailure(e) == 'INVALID_RESPONSE')),
      );
    }
  });

  final file = SftpFileAttrs(
    size: 1,
    mode: const SftpFileMode.value(0x8180),
    extended: {'key': 'value'},
  );
  for (final damaged in [null, 'HANDLE', 'ATTRS', 'DATA', 'EOF', 'CLOSE']) {
    test(
      'bounded read with ${damaged == null ? 'valid replies' : 'extra byte in $damaged'}',
      () async {
        final accepted = <int>[];
        final client = _ReplyChannel((request, id) {
          Uint8List send(String name, Uint8List payload) =>
              name == damaged ? _extra(payload) : payload;
          switch (request.first) {
            case SftpOpenPacket.packetType:
              return send('HANDLE', _handle(id));
            case SftpFStatPacket.packetType:
              return send('ATTRS', SftpAttrsPacket(id, file).encode());
            case SftpReadPacket.packetType:
              return SftpReadPacket.decode(request).offset == 0
                  ? send(
                      'DATA',
                      SftpDataPacket(id, Uint8List.fromList([42])).encode(),
                    )
                  : send('EOF', _status(id, SftpStatusCode.eof));
            case SftpLStatPacket.packetType:
              final root = SftpLStatPacket.decode(request).path == '/';
              return SftpAttrsPacket(id, root ? directory : file).encode();
            case SftpClosePacket.packetType:
              return send('CLOSE', _status(id, SftpStatusCode.ok));
            default:
              fail('Unexpected request');
          }
        }).connect();
        final read = readFileBytes(client, '/file', file, (chunk) async {
          accepted.addAll(chunk);
        });
        if (damaged == null) {
          await read;
        } else {
          await expectLater(
            read,
            throwsA(
              predicate<Object>((e) => fileIssue(e) == 'INVALID_RESPONSE'),
            ),
          );
        }
        expect(
          accepted,
          const {'HANDLE', 'ATTRS', 'DATA'}.contains(damaged) ? [] : [42],
        );
      },
    );
  }
}
