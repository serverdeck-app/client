import 'dart:convert';

import 'models.dart';

const filePathLimit = 4096;
const fileNameLimit = 255;

bool validFileName(String name) {
  if (name.isEmpty ||
      name == '.' ||
      name == '..' ||
      name.length > fileNameLimit) {
    return false;
  }
  for (final rune in name.runes) {
    if (rune == 0x2f ||
        rune < 0x20 ||
        (rune >= 0x7f && rune <= 0x9f) ||
        (rune >= 0x2028 && rune <= 0x202e) ||
        (rune >= 0x2066 && rune <= 0x2069) ||
        (rune >= 0xd800 && rune <= 0xdfff) ||
        rune == 0xfeff) {
      return false;
    }
  }
  return utf8.encode(name).length <= fileNameLimit;
}

bool validFilePath(String path) =>
    path == '/' ||
    (path.startsWith('/') &&
        path.length <= filePathLimit &&
        utf8.encode(path).length <= filePathLimit &&
        path.split('/').skip(1).every(validFileName));

String childPath(String parent, String name) {
  if (!validFilePath(parent) || !validFileName(name)) {
    throw const FileIssue('INVALID_PATH');
  }
  final path = parent == '/' ? '/$name' : '$parent/$name';
  if (utf8.encode(path).length > filePathLimit) {
    throw const FileIssue('INVALID_PATH');
  }
  return path;
}

String parentPath(String path) {
  if (!validFilePath(path)) throw const FileIssue('INVALID_PATH');
  final index = path.lastIndexOf('/');
  return index == 0 ? '/' : path.substring(0, index);
}
