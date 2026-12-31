import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'directory.dart';
import 'models.dart';
import 'path_rules.dart';

final _controls = RegExp(
  r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]',
);

String? _readLimit(String path, SftpFileAttrs attrs, int limit) {
  if (!validFilePath(path)) throw const FileIssue('INVALID_PATH');
  if (!attrs.isFile || path == '/') throw const FileIssue('UNSUPPORTED_TYPE');
  final size = attrs.size;
  if (size == null) return 'UNSUPPORTED';
  if (size < 0) throw const FileIssue('INVALID_RESPONSE');
  return size > limit ? 'LIMIT' : null;
}

/// [attrs] is the fresh LSTAT snapshot from [inspectPath]. The consumer
/// borrows one chunk until its future completes. Never pipeline reads.
Future<void> readFileBytes(
  SftpClient client,
  String path,
  SftpFileAttrs attrs,
  Future<void> Function(Uint8List) consume,
) async {
  final reason = _readLimit(path, attrs, fileTransferLimit);
  if (reason != null) throw FileIssue(reason);
  final size = attrs.size!;
  final file = await client.open(path, mode: SftpFileOpenMode.read);
  try {
    final opened = await file.stat();
    matchAttributes(attrs, opened);
    var offset = 0;
    while (true) {
      final probe = offset == size;
      final count = probe ? 1 : min(fileChunkLimit, size - offset);
      final chunk = await file.readBoundedChunk(count, offset);
      if (chunk == null) {
        if (!probe) throw const FileIssue('CONFLICT');
        break;
      }
      try {
        if (chunk.isEmpty || chunk.length > count) {
          throw const FileIssue('INVALID_RESPONSE');
        }
        if (probe) throw const FileIssue('CONFLICT');
        await consume(chunk);
        offset += chunk.length;
      } finally {
        chunk.fillRange(0, chunk.length, 0);
      }
    }
    matchAttributes(opened, await file.stat());
    await inspectPath(client, path, expected: attrs);
  } finally {
    await file.close();
  }
}

Future<FilePreview> readPreview(
  SftpClient client,
  String path,
  SftpFileAttrs attrs,
) async {
  final reason = _readLimit(path, attrs, filePreviewLimit);
  if (reason != null) return FilePreview(path, attrs, reason: reason);

  final bytes = Uint8List(attrs.size!);
  try {
    var offset = 0;
    await readFileBytes(client, path, attrs, (chunk) async {
      bytes.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    });

    // utf8.decode removes exactly the first leading UTF-8 signature.
    final bom =
        bytes.length >= 3 &&
        bytes[0] == 0xef &&
        bytes[1] == 0xbb &&
        bytes[2] == 0xbf;
    try {
      final text = utf8.decode(bytes);
      if (!_controls.hasMatch(text)) {
        return FilePreview(path, attrs, text: text, bom: bom);
      }
    } on FormatException {
      // A malformed sequence anywhere rejects the entire preview.
    }
    return FilePreview(path, attrs, reason: 'UNSUPPORTED_TEXT');
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}
