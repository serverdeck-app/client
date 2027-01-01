import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../runtime/capability.dart';
import '../runtime/update_activity.dart';
import 'codex_bundle.dart';
import 'codex_cli.dart';

enum CodexStatus { idle, absent, running, installed, present, failed }

final class CodexPlugin implements RuntimeCapability {
  CodexPlugin(
    String dataRoot, {
    CodexCli? cli,
    this.activity,
    this.publish = publishCodexBundle,
  }) : inbox = Directory('$dataRoot/codex-connect'),
       root = Directory('$dataRoot/codex-plugin').absolute.path,
       _cli = cli ?? LocalCodexCli();

  @override
  String get id => 'codex-plugin';
  final String root;
  final Directory inbox;
  final UpdateActivity? activity;
  final CodexCli _cli;
  final Future<void> Function(String) publish;
  final status = ValueNotifier(CodexStatus.idle);
  CodexFailure? failure;
  bool _closed = false;
  Completer<void>? _pending;

  String? source, installed;
  bool _checked = false;

  Future<void> onReady() async {
    if (_checked) return;
    _checked = true;
    await _attempt(true);
  }

  Future<void> install() => _attempt(false);
  Future<void> _attempt(bool automatic) async {
    if (_closed || _pending != null) return;
    final done = _pending = Completer<void>();
    VoidCallback? release;
    failure = null;
    try {
      status.value = CodexStatus.running;
      if (activity?.pendingAdmission != null) throw CodexFailure.busy;
      release = activity?.begin(UpdateBlocker.data);
      final result = await _install(automatic);
      if (!_closed) status.value = result;
    } catch (e) {
      failure = e is CodexFailure ? e : CodexFailure.cli;
      if (!_closed) status.value = CodexStatus.failed;
    } finally {
      release?.call();
      _pending = null;
      done.complete();
    }
  }

  Future<Map<String, dynamic>> _run(List<String> args) async {
    if (_closed) throw CodexFailure.cli;
    final result = await _cli.run(['plugin', ...args]);
    if (_closed) throw CodexFailure.cli;
    return result;
  }

  bool _sameRoot(String path) {
    String normalize(String s) => Platform.isWindows
        ? s
              .replaceFirst(RegExp(r'^\\\\\?\\'), '')
              .replaceAll('/', '\\')
              .toLowerCase()
        : s;
    return normalize(path) == normalize(root);
  }

  Map? _one(dynamic rows, String field, String value) {
    final matches = (rows as List).cast<Map>().where((row) {
      if (row[field] is! String) throw CodexFailure.cli;
      return row[field] == value;
    }).toList();
    if (matches.length > 1) throw CodexFailure.conflict;
    return matches.singleOrNull;
  }

  Future<({bool registered, String? version})> _inspect() async {
    final markets = await _run(['marketplace', 'list']);
    final market = _one(markets['marketplaces'], 'name', codexMarket);
    if (market != null) {
      final path = market['root'];
      if (path is! String || path.trim().isEmpty || !File(path).isAbsolute) {
        throw CodexFailure.cli;
      }
    }
    final list = await _run(['list', '--marketplace', codexMarket]);
    final plugin = _one(list['installed'], 'pluginId', codexId);
    final version = plugin?['version'];
    if (plugin != null &&
        (plugin['installed'] != true || plugin['enabled'] is! bool)) {
      throw CodexFailure.cli;
    }
    final managed = market != null && _sameRoot(market['root'] as String);
    source = market == null
        ? 'не зарегистрирован'
        : managed
        ? 'ServerDeck'
        : 'сторонний';
    installed = plugin == null ? 'нет' : 'неизвестна';
    if (plugin != null) {
      if (version is! String || version.length > 64)
        throw CodexFailure.invalidVersion;
      try {
        compareVersions(version, codexVersion);
        installed = version;
      } on FormatException {
        throw CodexFailure.invalidVersion;
      }
    }
    if (!managed && (market != null || plugin != null))
      throw CodexFailure.conflict;
    if (plugin != null) {
      if (plugin['enabled'] == false) throw CodexFailure.disabled;
      if (version is! String) throw CodexFailure.invalidVersion;
      if (compareVersions(version, codexVersion) > 0) throw CodexFailure.newer;
    }
    return (registered: managed, version: version as String?);
  }

  Future<CodexStatus> _install(bool automatic) async {
    final before = await _inspect();
    if (before.version == codexVersion) return CodexStatus.present;
    if (automatic && before.version == null) return CodexStatus.absent;
    final check = await _inspect();
    if (check.version == codexVersion) return CodexStatus.present;
    if (check != before) throw CodexFailure.conflict;
    try {
      await publish(root);
    } catch (_) {
      throw CodexFailure.storage;
    }
    if (!before.registered) {
      final check = await _inspect();
      if (check.version == codexVersion) return CodexStatus.present;
      if (check != before) throw CodexFailure.conflict;
      final response = await _run(['marketplace', 'add', root]);
      if (response['marketplaceName'] != codexMarket ||
          !_sameRoot(response['installedRoot'] as String))
        throw CodexFailure.conflict;
    }
    final ready = await _inspect();
    if (ready.version == codexVersion) return CodexStatus.present;
    if (!ready.registered || ready.version != before.version)
      throw CodexFailure.conflict;
    final added = await _run(['add', codexId]);
    final actual = await _inspect();
    if (added['pluginId'] != codexId ||
        added['version'] != codexVersion ||
        actual.version != codexVersion)
      throw CodexFailure.cli;
    return CodexStatus.installed;
  }

  @override
  Future<void> stopAdmission() async {
    _closed = true;
  }

  @override
  Future<void> cancelPending() async {
    _cli.cancel();
  }

  @override
  Future<void> closeSessions() async {}
  @override
  Future<void> drain() async {
    await _pending?.future;
  }

  bool _disposed = false;
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stopAdmission();
    await cancelPending();
    await drain();
    status.dispose();
  }
}
