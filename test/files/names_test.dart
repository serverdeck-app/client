import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:dartssh2/src/sftp/sftp_packet.dart';
import 'package:dartssh2/src/ssh_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/directory.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/path_rules.dart';

SftpName _name(String filename, [List<int>? bytes]) => SftpName(
  filename: filename,
  filenameBytes: bytes == null ? null : Uint8List.fromList(bytes),
  longname: '/do/not/use',
  attr: SftpFileAttrs(),
);

/// Only the v3 response decoder and handle lifetime are under test here.
final class _NamesChannel extends Fake implements SSHChannel {
  final _stream = StreamController<SSHChannelData>();
  final calls = <String>[];
  var home = [_name('/home')];
  final pages = <List<SftpName>>[];
  int end = SftpStatusCode.eof;
  int closeStatus = SftpStatusCode.ok;
  Uint8List Function(Uint8List)? corrupt;

  SftpClient connect() {
    final client = SftpClient(this);
    addTearDown(client.close);
    return client;
  }

  @override
  Stream<SSHChannelData> get stream => _stream.stream;
  @override
  Future<void> close() => _stream.close();

  @override
  void addData(Uint8List data, {int? type}) {
    final payload = Uint8List.sublistView(data, 4);
    final id = ByteData.sublistView(payload).getUint32(1);
    Uint8List status(int code) =>
        SftpStatusPacket(requestId: id, code: code, message: '').encode();

    final Uint8List reply;
    switch (payload.first) {
      case SftpInitPacket.packetType:
        reply = SftpVersionPacket(3, {}).encode();
      case SftpRealpathPacket.packetType:
        calls.add('home ' + SftpRealpathPacket.decode(payload).path);
        final packet = SftpNamePacket(id, home).encode();
        reply = corrupt?.call(packet) ?? packet;
      case SftpLStatPacket.packetType:
        calls.add('lstat ' + SftpLStatPacket.decode(payload).path);
        reply = SftpAttrsPacket(
          id,
          SftpFileAttrs(mode: const SftpFileMode.value(0x41c0)),
        ).encode();
      case SftpOpenDirPacket.packetType:
        calls.add('open ' + SftpOpenDirPacket.decode(payload).path);
        reply = SftpHandlePacket(id, Uint8List.fromList([7])).encode();
      case SftpReadDirPacket.packetType:
        calls.add(
          'read ' + SftpReadDirPacket.decode(payload).handle.single.toString(),
        );
        reply = pages.isEmpty
            ? status(end)
            : SftpNamePacket(id, pages.removeAt(0)).encode();
      case SftpClosePacket.packetType:
        calls.add(
          'close ' + SftpClosePacket.decode(payload).handle.single.toString(),
        );
        reply = status(closeStatus);
      default:
        fail('Unexpected packet');
    }
    final frame = Uint8List(reply.length + 4)..setAll(4, reply);
    ByteData.sublistView(frame).setUint32(0, reply.length);
    _stream.add(SSHChannelData(frame));
  }
}

void main() {
  test('POSIX byte limits, exact components and no path expansion', () {
    final exact = 'я' * 127 + 'a';
    expect(validFileName(exact), isTrue);
    expect(validFileName('я' * 128), isFalse);
    final path = ('/' + exact) * 16;
    expect(utf8.encode(path), hasLength(4096));
    expect(validFilePath(path), isTrue);
    final longPath = ('/' + exact) * 15 + '/' + 'a' * 254 + '/z';
    expect(utf8.encode(longPath), hasLength(4097));
    expect(validFilePath(longPath), isFalse);
    expect(() => childPath(path, 'x'), throwsA(isA<FileIssue>()));
    expect(parentPath('/'), '/');
    expect(parentPath('/t'), '/');
    expect(parentPath('/a/b'), '/a');
    expect(childPath('/', ' x '), '/ x ');
    expect(childPath('/t', r'~$HOME*?\x'), r'/t/~$HOME*?\x');
    expect(validFilePath('/😀/é/e\u0301'), isTrue);
    for (final invalid in [
      '',
      'relative',
      '//',
      '/a/',
      '/a//b',
      '/./b',
      '/a/..',
    ]) {
      expect(validFilePath(invalid), isFalse);
      expect(() => childPath(invalid, 'x'), throwsA(isA<FileIssue>()));
    }
    for (final invalid in [
      '',
      '.',
      '..',
      'a/b',
      '\u0000',
      '\u001f',
      '\u007f',
      '\u009f',
      '\u2028',
      '\u202e',
      '\u2066',
      '\u2069',
      '\ufeff',
      '\ud800',
      '\udfff',
    ]) {
      expect(validFileName(invalid), isFalse);
      expect(() => childPath('/', invalid), throwsA(isA<FileIssue>()));
    }
  });

  test(
    'single REALPATH and READDIR through EOF followed by CLOSE and LSTAT',
    () async {
      final channel = _NamesChannel()
        ..pages.addAll([
          [_name('.'), _name('..'), _name('.hidden')],
          [_name('file')],
        ]);
      final dir = await readDirectory(channel.connect(), null);
      expect(dir.path, '/home');
      expect(dir.entries.map((row) => row.path), [
        '/home/.hidden',
        '/home/file',
      ]);
      expect(channel.calls, [
        'home .',
        'lstat /',
        'lstat /home',
        'open /home',
        'read 7',
        'read 7',
        'read 7',
        'close 7',
        'lstat /',
        'lstat /home',
      ]);
    },
  );

  test('no fallback for ambiguous, malformed or relative REALPATH', () async {
    for (final names in [
      <SftpName>[],
      [_name('/one'), _name('/two')],
      [_name('home')],
      [_name('\ufeff/home')],
      [
        _name('/home', [47, 0xff]),
      ],
    ]) {
      final channel = _NamesChannel()..home = names;
      await expectLater(
        readDirectory(channel.connect(), null),
        throwsA(anyOf(isA<SftpError>(), isA<FileIssue>())),
      );
      expect(channel.calls, ['home .']);
    }
    for (final corrupt in <Uint8List Function(Uint8List)>[
      (packet) => Uint8List.fromList([...packet, 0]),
      (packet) {
        ByteData.sublistView(packet).setUint32(5, 0xffffffff);
        return packet;
      },
    ]) {
      final channel = _NamesChannel()..corrupt = corrupt;
      await expectLater(
        readDirectory(channel.connect(), null),
        throwsA(isA<SftpError>()),
      );
      expect(channel.calls, ['home .']);
    }
  });

  test(
    'malformed bytes and BOM cannot alias replacement, dot or valid names',
    () async {
      final channel = _NamesChannel()
        ..pages.add([
          _name('x', [0xff]),
          _name('\ufffd'),
          _name('\ufeffx'),
          _name('x'),
          _name('\ufeff.'),
          _name('..'),
          _name('x/y'),
          _name('a' * 256),
        ]);
      final dir = await readDirectory(channel.connect(), '/');
      expect(dir.entries.map((row) => row.name), [
        'x',
        '\ufffd',
        null,
        null,
        null,
        null,
        null,
      ]);
      expect(dir.entries.skip(2).map((row) => row.unavailableIndex), [
        1,
        3,
        5,
        6,
        7,
      ]);
      expect(dir.entries.skip(2).every((row) => !row.available), isTrue);
    },
  );

  test(
    'empty NAME or duplicate across pages aborts and closes the handle',
    () async {
      for (final page in [
        <SftpName>[],
        [_name('a')],
      ]) {
        final channel = _NamesChannel()
          ..pages.addAll([
            [_name('a')],
            page,
            [_name('b')],
          ]);
        await expectLater(
          readDirectory(channel.connect(), '/'),
          throwsA(
            isA<FileIssue>().having((e) => e.code, 'code', 'INVALID_RESPONSE'),
          ),
        );
        expect(channel.calls, [
          'lstat /',
          'open /',
          'read 7',
          'read 7',
          'close 7',
        ]);
      }
    },
  );

  test(
    'OK is not READDIR EOF and CLOSE failure cannot publish a list',
    () async {
      for (final channel in [
        _NamesChannel()..end = SftpStatusCode.ok,
        _NamesChannel()..end = SftpStatusCode.permissionDenied,
        _NamesChannel()..closeStatus = SftpStatusCode.failure,
      ]) {
        await expectLater(
          readDirectory(channel.connect(), '/'),
          throwsA(isA<SftpError>()),
        );
        expect(channel.calls, ['lstat /', 'open /', 'read 7', 'close 7']);
      }
    },
  );
}
