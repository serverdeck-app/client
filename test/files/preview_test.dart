import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/preview.dart';

SftpFileAttrs _regular(int? size, {int? uid = 7}) => SftpFileAttrs(
  mode: const SftpFileMode.value(0x8180),
  size: size,
  userID: uid,
  modifyTime: 9,
);

Matcher _issue(String code) =>
    throwsA(isA<FileIssue>().having((e) => e.code, 'code', code));

final class _Client extends Fake implements SftpClient {
  _Client(this.content) : attrs = _regular(content.length);
  final Uint8List content;
  SftpFileAttrs attrs;
  SftpFileAttrs? opened, finished, finalPath;
  final calls = <String>[];
  int fragment = 16384;
  bool badClose = false;
  Uint8List? Function(int length, int offset)? overrideRead;
  Uint8List? lastChunk;

  @override
  Future<SftpFile> open(
    String path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
    SftpFileAttrs? attrs,
  }) async {
    expect(mode, SftpFileOpenMode.read);
    expect(attrs, isNull);
    calls.add('open $path');
    return _Handle(this);
  }

  @override
  Future<SftpFileAttrs> stat(String path, {bool followLink = true}) async {
    expect(followLink, isFalse);
    calls.add('lstat $path');
    if (path == '/')
      return SftpFileAttrs(mode: const SftpFileMode.value(0x41c0));
    return finalPath ?? attrs;
  }

  Future<FilePreview> preview() => readPreview(this, '/config', attrs);
}

final class _Handle extends Fake implements SftpFile {
  _Handle(this.source);
  final _Client source;
  bool first = true;

  @override
  Future<SftpFileAttrs> stat() async {
    source.calls.add('fstat');
    final attrs = first ? source.opened : source.finished;
    first = false;
    return attrs ?? source.attrs;
  }

  @override
  Future<Uint8List?> readChunk(int length, [int offset = 0]) async {
    expect(length, inInclusiveRange(1, fileChunkLimit));
    source.calls.add('read $length $offset');
    if (source.overrideRead != null) {
      return source.lastChunk = source.overrideRead!(length, offset);
    }
    if (offset >= source.content.length) return null;
    final count = min(length, source.fragment);
    final end = min(offset + count, source.content.length);
    return source.lastChunk = source.content.sublist(offset, end);
  }

  @override
  Future<void> close() async {
    source.calls.add('close');
    if (source.badClose) throw SftpStatusError(4, 'sensitive');
  }
}

void main() {
  test(
    'short reads advance by actual bytes, verify EOF and both snapshots',
    () async {
      final client = _Client(utf8.encode('aЯb'))..fragment = 2;
      final preview = await client.preview();
      expect(preview.text, 'aЯb');
      expect(preview.bom, isFalse);
      expect(client.calls, [
        'open /config',
        'fstat',
        'read 4 0',
        'read 2 2',
        'read 1 4',
        'fstat',
        'lstat /',
        'lstat /config',
        'close',
      ]);
      expect(client.lastChunk, [0, 0]);
    },
  );

  test('0 bytes and exactly 1 MiB are both verified and displayed', () async {
    for (final size in [0, filePreviewLimit]) {
      final text = 'x' * size;
      final client = _Client(utf8.encode(text));
      final preview = await client.preview();
      expect(preview.text, text);
      expect(preview.reason, isNull);
      expect(client.calls, contains('read 1 $size'));
      expect(client.calls.last, 'close');
    }
  });

  test('one BOM is marked, a second and line endings remain literal', () async {
    const text = '\ufeffline\r\n\tline\nline\rhttps://example.test';
    final client = _Client(utf8.encode('\ufeff' + text))..fragment = 1;
    final preview = await client.preview();
    expect(preview.bom, isTrue);
    expect(preview.text, text);
  });

  test(
    'malformed text, ANSI and control characters leave no partial text',
    () async {
      for (final content in [
        Uint8List.fromList([97, 0xc3]),
        for (final suffix in [
          '\x00',
          '\x08',
          '\x0b',
          '\x0c',
          '\x0e',
          '\x1b[31m',
          '\x1f',
          '\x7f',
          '\x80',
          '\x9f',
          '\u202a',
          '\u202e',
          '\u2066',
          '\u2069',
        ])
          utf8.encode('private' + suffix),
      ]) {
        final client = _Client(content);
        final result = await client.preview();
        expect(result.text, isNull);
        expect(result.reason, 'UNSUPPORTED_TEXT');
        expect(result.canDownload, isTrue);
        expect(result.toString(), isNot(contains('private')));
        expect(client.lastChunk, everyElement(0));
      }
    },
  );

  test(
    'size and type policy before OPEN retains only allowed download action',
    () async {
      final client = _Client(Uint8List(0));
      for (final size in [
        filePreviewLimit + 1,
        fileTransferLimit,
        fileTransferLimit + 1,
        null,
      ]) {
        client.attrs = _regular(size);
        final result = await client.preview();
        expect(result.reason, size == null ? 'UNSUPPORTED' : 'LIMIT');
        expect(result.text, isNull);
        expect(result.canDownload, size != null && size <= fileTransferLimit);
      }
      client.attrs = _regular(-1);
      await expectLater(client.preview(), _issue('INVALID_RESPONSE'));
      client.attrs = SftpFileAttrs(mode: const SftpFileMode.value(0xa1ff));
      await expectLater(client.preview(), _issue('UNSUPPORTED_TYPE'));
      expect(client.calls, isEmpty);
    },
  );

  test('early EOF, extra bytes and malformed DATA prevent success', () async {
    for (final declared in [0, 2, 4]) {
      final client = _Client(utf8.encode('abc'))..attrs = _regular(declared);
      final output = <int>[];
      await expectLater(
        readFileBytes(
          client,
          '/config',
          client.attrs,
          (bytes) async => output.addAll(bytes),
        ),
        _issue('CONFLICT'),
      );
      expect(output, client.content.take(declared));
      expect(client.calls.last, 'close');
      expect(client.lastChunk, everyElement(0));
    }
    for (final length in [0, 2]) {
      final client = _Client(utf8.encode('x'))
        ..overrideRead = (_, _) => Uint8List(length)..fillRange(0, length, 1);
      await expectLater(client.preview(), _issue('INVALID_RESPONSE'));
      expect(client.calls.last, 'close');
      expect(client.lastChunk, everyElement(0));
    }
  });

  test(
    'changed or missing attributes at any checkpoint withhold the result',
    () async {
      for (final client in [
        _Client(utf8.encode('a'))..opened = _regular(2),
        _Client(utf8.encode('a'))..finished = _regular(1, uid: null),
        _Client(utf8.encode('a'))..finalPath = _regular(1, uid: 3),
        _Client(utf8.encode('a'))
          ..finalPath = SftpFileAttrs(mode: const SftpFileMode.value(0xa1ff)),
      ]) {
        await expectLater(client.preview(), _issue('CONFLICT'));
        expect(client.calls.last, 'close');
        if (client.opened != null)
          expect(client.calls, ['open /config', 'fstat', 'close']);
      }
    },
  );

  test(
    'no read-ahead, clear the borrowed buffer and close on consumer failure',
    () async {
      final client = _Client(utf8.encode('abcd'))..fragment = 2;
      await expectLater(
        readFileBytes(client, '/config', client.attrs, (bytes) async {
          await Future<void>.delayed(Duration.zero);
          expect(client.calls.last, 'read 4 0');
          expect(bytes, [97, 98]);
          throw const FileIssue('LOCAL_IO');
        }),
        _issue('LOCAL_IO'),
      );
      expect(client.calls, ['open /config', 'fstat', 'read 4 0', 'close']);
      expect(client.lastChunk, [0, 0]);
    },
  );

  test('CLOSE failure invalidates an otherwise complete empty file', () async {
    final client = _Client(Uint8List(0))..badClose = true;
    await expectLater(client.preview(), throwsA(isA<SftpStatusError>()));
    expect(client.calls.last, 'close');
  });

  test(
    '64 MiB use bounded sequential reads then a single-byte probe',
    () async {
      final client = _Client(Uint8List(0))..attrs = _regular(fileTransferLimit);
      var received = 0;
      client.overrideRead = (length, offset) {
        expect(offset, received);
        if (offset == fileTransferLimit) {
          expect(length, 1);
          return null;
        }
        expect(length, fileChunkLimit);
        return Uint8List(length)..[0] = (offset ~/ fileChunkLimit) & 255;
      };
      await readFileBytes(client, '/config', client.attrs, (bytes) async {
        expect(bytes.first, (received ~/ fileChunkLimit) & 255);
        received += bytes.length;
      });
      expect(received, fileTransferLimit);
      expect(client.calls.last, 'close');
      client.calls.clear();
      await expectLater(
        readFileBytes(
          client,
          '/config',
          _regular(fileTransferLimit + 1),
          (_) async {},
        ),
        _issue('LIMIT'),
      );
      expect(client.calls, isEmpty);
    },
  );
}
