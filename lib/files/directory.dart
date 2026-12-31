import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'models.dart';
import 'path_rules.dart';

const _maxEntries = 5000;
const _invalid = FileIssue('INVALID_RESPONSE');
const _conflict = FileIssue('CONFLICT');

// Retain only the fields used for display and identity. In particular, do not
// pin arbitrary extension data from each NAME packet for the life of a list.
SftpFileAttrs _snapshot(SftpFileAttrs attrs) {
  if ((attrs.size ?? 0) < 0) throw _invalid;
  return SftpFileAttrs(
    size: attrs.size,
    userID: attrs.userID,
    groupID: attrs.groupID,
    mode: attrs.mode,
    modifyTime: attrs.modifyTime,
  );
}

void matchAttributes(
  SftpFileAttrs expected,
  SftpFileAttrs actual, {
  bool ownCreation = false,
}) {
  if ((actual.size ?? 0) < 0) throw _invalid;
  bool changed(int? before, int? after, {bool allowChange = false}) =>
      before != null && (after == null || (!allowChange && before != after));

  if ((ownCreation && !expected.isDirectory) ||
      changed(expected.mode?.value, actual.mode?.value) ||
      changed(expected.userID, actual.userID) ||
      changed(expected.groupID, actual.groupID) ||
      changed(
        expected.modifyTime,
        actual.modifyTime,
        allowChange: ownCreation,
      ) ||
      changed(expected.size, actual.size, allowChange: ownCreation)) {
    throw _conflict;
  }
}

/// Resolve every component with LSTAT, including the root and the leaf.
Future<SftpFileAttrs> inspectPath(
  SftpClient client,
  String path, {
  SftpFileAttrs? expected,
  bool ownCreation = false,
}) async {
  if (!validFilePath(path)) throw const FileIssue('INVALID_PATH');
  var current = '/';
  try {
    while (true) {
      final attrs = await client.stat(current, followLink: false);
      final leaf = current == path;
      if (leaf && expected != null)
        matchAttributes(expected, attrs, ownCreation: ownCreation);
      if (!attrs.isDirectory && !(leaf && current != '/' && attrs.isFile)) {
        if (expected != null && !leaf) throw _conflict;
        throw const FileIssue('UNSUPPORTED_TYPE');
      }
      if (leaf) return _snapshot(attrs);
      final start = current == '/' ? 1 : current.length + 1;
      final end = path.indexOf('/', start);
      current = end == -1 ? path : path.substring(0, end);
    }
  } on SftpStatusError catch (error) {
    if (expected != null && error.code == SftpStatusCode.noSuchFile) {
      throw _conflict;
    }
    rethrow;
  }
}

String? _decode(Uint8List bytes, int limit) {
  // Dart's UTF-8 decoder consumes a leading BOM. It is not a path alias.
  if (bytes.length > limit ||
      (bytes.length >= 3 &&
          bytes[0] == 0xef &&
          bytes[1] == 0xbb &&
          bytes[2] == 0xbf)) {
    return null;
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

Future<String> _home(SftpClient client) async {
  final bytes = (await client.absoluteName('.')).filenameBytes;
  try {
    final path = _decode(bytes, filePathLimit);
    if (path == null || !validFilePath(path)) throw _invalid;
    return path;
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

Future<void> _scan(
  SftpClient client,
  String path,
  void Function(String? name, SftpFileAttrs attrs, int index) visit,
) async {
  var count = 0;
  await for (final batch in client.readdir(path)) {
    if (batch.isEmpty) throw _invalid;
    try {
      for (final item in batch) {
        final name = _decode(item.filenameBytes, fileNameLimit);
        if (name == '.' || name == '..') continue;
        if (++count > _maxEntries) throw const FileIssue('LIMIT');
        visit(name, item.attr, count);
      }
    } finally {
      for (final item in batch) {
        final bytes = item.filenameBytes;
        bytes.fillRange(0, bytes.length, 0);
      }
    }
  }
}

int _group(SftpFileAttrs attrs) =>
    attrs.isDirectory ? 0 : (attrs.isFile ? 1 : 2);

// Canonical UTF-8 has scalar-value order. Dart's String.compareTo compares
// UTF-16 code units, which would sort supplementary characters incorrectly.
int _byBytes(String a, String b) {
  final left = a.runes.iterator;
  final right = b.runes.iterator;
  while (left.moveNext()) {
    if (!right.moveNext()) return 1;
    final order = left.current.compareTo(right.current);
    if (order != 0) return order;
  }
  return right.moveNext() ? -1 : 0;
}

Future<FileDirectory> readDirectory(
  SftpClient client,
  String? path, {
  SftpFileAttrs? expected,
}) async {
  final target = path ?? await _home(client);
  final before = await inspectPath(client, target, expected: expected);
  if (!before.isDirectory) throw const FileIssue('UNSUPPORTED_TYPE');

  final prefix = target == '/' ? '/' : '$target/';
  final room = filePathLimit - utf8.encode(prefix).length;
  final seen = <String>{};
  final named = <MapEntry<String, SftpFileAttrs>>[];
  final unavailable = <FileEntry>[];
  try {
    await _scan(client, target, (name, attrs, index) {
      final snapshot = _snapshot(attrs);
      if (name != null && validFileName(name)) {
        if (!seen.add(name)) throw _invalid;
        if (utf8.encode(name).length <= room) {
          named.add(MapEntry(name, snapshot));
          return;
        }
      }
      unavailable.add(FileEntry(null, snapshot, unavailableIndex: index));
    });
  } on SftpStatusError catch (error) {
    if (error.code == SftpStatusCode.noSuchFile) throw _conflict;
    rethrow;
  }

  final after = await inspectPath(client, target, expected: before);
  named.sort((a, b) {
    final group = _group(a.value).compareTo(_group(b.value));
    return group != 0 ? group : _byBytes(a.key, b.key);
  });
  return FileDirectory(target, after, [
    for (final row in named) FileEntry(prefix + row.key, row.value),
    ...unavailable,
  ]);
}

/// The caller has already checked the target's attributes before removal.
Future<void> requireEmpty(SftpClient client, String path) async {
  if (path == '/' || !validFilePath(path))
    throw const FileIssue('INVALID_PATH');
  await _scan(client, path, (_, _, _) => throw const FileIssue('NOT_EMPTY'));
}
