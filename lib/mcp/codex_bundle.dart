import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

const codexVersion = '0.6.0';
const codexMarket = 'serverdeck-local';
const codexId = 'serverdeck@$codexMarket';
const _market = '.agents/plugins/marketplace.json';
const _plugin = 'plugins/serverdeck';
const _manifest = '$_plugin/.codex-plugin/plugin.json';
const _skills = [
  'inventory',
  'diagnostics',
  'logs',
  'install',
  'server-updates',
  'remove',
  'catalog',
  'files',
];

int compareVersions(String a, String b) {
  List<int> parts(String s) {
    if (!RegExp(r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$').hasMatch(s)) {
      throw const FormatException();
    }
    return s.split('.').map(int.parse).toList();
  }

  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

Future<void> publishCodexBundle(String root) async {
  final raw = await rootBundle.loadString('assets/codex.json');
  await Isolate.run(() => writeCodexBundle(root, raw));
}

FileSystemEntityType _type(String path) =>
    FileSystemEntity.typeSync(path, followLinks: false);

void _directory(String path) {
  if (_type(path) == FileSystemEntityType.notFound)
    Directory(path).createSync();
  if (_type(path) != FileSystemEntityType.directory)
    throw const FileSystemException();
}

void writeCodexBundle(String root, String raw, {bool? windows}) {
  if (utf8.encode(raw).length > 256 * 1024) throw const FormatException();
  final files = Map<String, String>.from(jsonDecode(raw) as Map);
  final expected = {
    _market,
    _manifest,
    '$_plugin/launch.sh',
    '$_plugin/.mcp.json',
    '$_plugin/.mcp.unix.json',
    for (final suffix in _skills) '$_plugin/skills/serverdeck-$suffix/SKILL.md',
  };
  if (files.length != expected.length || !expected.containsAll(files.keys)) {
    throw const FormatException();
  }
  final plugin = jsonDecode(files[_manifest]!);
  if (plugin['name'] != 'serverdeck' ||
      plugin['version'] != codexVersion ||
      plugin['skills'] != './skills/' ||
      plugin['mcpServers'] != './.mcp.json' ||
      files['$_plugin/launch.sh']?.isNotEmpty != true)
    throw const FormatException();
  const config = '$_plugin/.mcp.json';
  final unix = files.remove('$_plugin/.mcp.unix.json')!;
  if (!(windows ?? Platform.isWindows)) files[config] = unix;
  final server = jsonDecode(files[config]!)['mcpServers']['serverdeck'];
  if (server['command'] !=
          ((windows ?? Platform.isWindows) ? 'powershell.exe' : '/bin/sh') ||
      server['startup_timeout_sec'] != 95)
    throw const FormatException();
  for (final suffix in _skills) {
    final name = 'serverdeck-$suffix';
    if (!files['$_plugin/skills/$name/SKILL.md']!.startsWith(
      '---\nname: $name\n',
    )) {
      throw const FormatException();
    }
  }
  final market = jsonDecode(files.remove(_market)!);
  final entry = (market['plugins'] as List).single;
  if (market['name'] != codexMarket ||
      entry['name'] != 'serverdeck' ||
      entry['source']['source'] != 'local' ||
      entry['source']['path'] != './$_plugin') {
    throw const FormatException();
  }
  String pointer(String version) {
    entry['source']['path'] = './versions/$version/$_plugin';
    return jsonEncode(market);
  }

  _directory(root);
  _directory('$root/.agents');
  _directory('$root/.agents/plugins');
  _directory('$root/versions');
  final index = File('$root/$_market');
  final type = _type(index.path);
  if (type != FileSystemEntityType.notFound) {
    if (type != FileSystemEntityType.file || index.lengthSync() > 16384) {
      throw const FileSystemException();
    }
    final old = index.readAsStringSync();
    final path = jsonDecode(old)['plugins'][0]['source']['path'] as String;
    final version = path.split('/')[2];
    if (old != pointer(version) || compareVersions(version, codexVersion) > 0) {
      throw const FileSystemException();
    }
  }
  final target = '$root/versions/$codexVersion';
  if (_type(target) == FileSystemEntityType.notFound) {
    final stage = Directory('$root/versions').createTempSync('install-');
    try {
      for (final file in files.entries) {
        final out = File(stage.path + '/' + file.key);
        out.parent.createSync(recursive: true);
        out.writeAsStringSync(file.value, flush: true);
      }
      stage.renameSync(target);
    } finally {
      if (stage.existsSync()) stage.deleteSync(recursive: true);
    }
  }
  // Reject modified snapshots, including any extra hooks or executable files.
  if (_type(target) != FileSystemEntityType.directory)
    throw const FileSystemException();
  final pending = {...files};
  for (final item in Directory(
    target,
  ).listSync(recursive: true, followLinks: false)) {
    final key = item.path
        .substring(Directory(target).path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    if (item is Directory && files.keys.any((name) => name.startsWith('$key/')))
      continue;
    final value = pending.remove(key);
    if (item is! File ||
        value == null ||
        item.lengthSync() > 256 * 1024 ||
        item.readAsStringSync() != value)
      throw const FileSystemException();
  }
  if (pending.isNotEmpty) throw const FileSystemException();
  final tmp = index.parent.createTempSync('publish-');
  try {
    final staged = File(tmp.path + '/marketplace.json');
    staged.writeAsStringSync(pointer(codexVersion), flush: true);
    staged.renameSync(index.path);
  } finally {
    tmp.deleteSync(recursive: true);
  }
}
