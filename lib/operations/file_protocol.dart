import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pointycastle/digests/sha256.dart';

import 'operation_store.dart';

String fileFailure(Object error) => switch (error) {
  OperationException e => e.code,
  SSHOwnedSftpError e => e.code,
  SftpExtensionError() => 'UNSUPPORTED',
  SftpStatusError e => switch (e.code) {
    SftpStatusCode.permissionDenied => 'PERMISSION_DENIED',
    SftpStatusCode.noSuchFile => 'NOT_FOUND',
    SftpStatusCode.opUnsupported => 'UNSUPPORTED',
    _ => 'SFTP_FAILED',
  },
  SftpAbortError() => 'NETWORK_ERROR',
  SftpError e when e.message.startsWith('Version mismatch:') => 'UNSUPPORTED',
  SftpError() => 'INVALID_RESPONSE',
  _ => 'NETWORK_ERROR',
};

abstract final class FileProtocol {
  static const maximum = 65536;
  static const privateMode = 0x180;
  static const _conflict = OperationException('REVISION_CONFLICT');
  static bool validPath(String path) =>
      path.startsWith('/') &&
      !path.contains('\x00') &&
      utf8.encode(path).length <= 4096 &&
      path
          .split('/')
          .skip(1)
          .every((s) => s.isNotEmpty && s != '.' && s != '..');
  static Uint8List decode(String data) {
    final bytes = base64.decode(data);
    if (bytes.length > maximum || base64.encode(bytes) != data)
      throw const FormatException('Invalid base64');
    return bytes;
  }

  static String tag(Uint8List data) => SHA256Digest()
      .process(data)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  static int _regular(SftpFileAttrs attrs) {
    if (attrs.mode?.type != SftpFileType.regularFile || attrs.size == null)
      throw const OperationException('UNSUPPORTED');
    if (attrs.size! < 0 || attrs.size! > maximum)
      throw const OperationException('FILE_TOO_LARGE');
    return attrs.size!;
  }

  static Future<Uint8List?> _snapshot(SftpClient client, String path) async {
    final SftpFileAttrs attrs;
    try {
      attrs = await client.stat(path, followLink: false);
    } on SftpStatusError catch (e) {
      if (e.code == SftpStatusCode.noSuchFile) return null;
      rethrow;
    }
    final size = _regular(attrs);
    final SftpFile file;
    try {
      file = await client.open(path);
    } on SftpStatusError catch (e) {
      if (e.code == SftpStatusCode.noSuchFile) return null;
      rethrow;
    }
    try {
      if (_regular(await file.stat()) != size) throw _conflict;
      final data = Uint8List(size);
      var offset = 0;
      while (offset < size) {
        final count = min(16384, size - offset);
        final chunk = await file.readBoundedChunk(count, offset);
        if (chunk == null || chunk.isEmpty || chunk.length > count)
          throw _conflict;
        data.setRange(offset, offset + chunk.length, chunk);
        offset += chunk.length;
      }
      if (await file.readBoundedChunk(1, size) != null ||
          _regular(await file.stat()) != size)
        throw _conflict;
      return data;
    } finally {
      await file.close();
    }
  }

  static Future<Map<String, Object?>> read(
    SftpClient client,
    Map<String, Object?> args,
  ) async {
    final path = args['path'] as String;
    final bytes = await _snapshot(client, path);
    final expected = args['expectedTag'];
    if (bytes == null)
      throw expected == null
          ? const OperationException('NOT_FOUND')
          : _conflict;
    final hash = tag(bytes);
    if (expected != null && expected != hash) throw _conflict;
    final offset = args['offset'] as int? ?? 0;
    if (offset > bytes.length)
      throw const OperationException('INVALID_ARGUMENT');
    final end = min(bytes.length, offset + (args['maxBytes'] as int? ?? 16384));
    final stat = args['statOnly'] == true;
    return {
      'size': bytes.length,
      'tag': hash,
      'data': stat
          ? null
          : base64.encode(Uint8List.sublistView(bytes, offset, end)),
      'nextOffset': stat || end == bytes.length ? null : end,
    };
  }

  static Future<void> write(
    SftpClient client,
    String path,
    Uint8List bytes,
    String? expected,
    String nonce,
    void Function() arm,
    void Function() rejected,
  ) async {
    Future<void> compare() async {
      if (expected == null) {
        try {
          await client.stat(path, followLink: false);
        } on SftpStatusError catch (e) {
          if (e.code == SftpStatusCode.noSuchFile) return;
          rethrow;
        }
        throw _conflict;
      }
      final data = await _snapshot(client, path);
      if (data == null || tag(data) != expected) throw _conflict;
    }

    await compare();
    if (expected != null &&
        (await client.handshake).extensions['posix-rename@openssh.com'] != '1')
      throw const OperationException('UNSUPPORTED');
    final temp = '${path.substring(0, path.lastIndexOf('/') + 1)}.sd-$nonce';
    if (temp == path || !validPath(temp))
      throw const OperationException('INVALID_ARGUMENT');
    const mode = SftpFileMode.value(privateMode);
    final file = await client.open(
      temp,
      mode:
          SftpFileOpenMode.write |
          SftpFileOpenMode.create |
          SftpFileOpenMode.exclusive,
      attrs: SftpFileAttrs(mode: mode),
    );
    var cleanup = true;
    try {
      try {
        final initial = await file.stat();
        if (_regular(initial) != 0) throw _conflict;
        if (initial.mode!.value & 0xfff != privateMode)
          await file.setStat(SftpFileAttrs(mode: mode));
        final check = await file.stat();
        if (_regular(check) != 0 || check.mode!.value & 0xfff != privateMode)
          throw const OperationException('PERMISSION_DENIED');
        if (bytes.isNotEmpty)
          await file.writeBytes(bytes, chunkSize: 16384, maxPendingRequests: 1);
        if (_regular(await file.stat()) != bytes.length) throw _conflict;
      } finally {
        await file.close();
      }
      await compare();
      arm();
      cleanup = false;
      try {
        if (expected == null) {
          await client.renameNoReplace(temp, path);
        } else {
          await client.renamePosix(temp, path);
        }
      } on SftpStatusError catch (e) {
        if (![2, 3, 4, 5, 8].contains(e.code)) rethrow;
        rejected();
        cleanup = true;
        if (expected == null && e.code == SftpStatusCode.failure)
          await compare();
        rethrow;
      }
    } finally {
      if (cleanup) {
        try {
          await client.remove(temp);
        } catch (_) {
          /* Best effort on the original authenticated session only. */
        }
      }
    }
  }
}
