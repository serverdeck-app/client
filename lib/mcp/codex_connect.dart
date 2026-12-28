import 'dart:async';
import 'dart:io';

import '../domain/actor.dart';
import '../runtime/update_activity.dart';
import 'grant_owner.dart';

typedef CodexConsent = Future<bool> Function(
  bool enable,
  bool renew,
  bool Function() live,
);

/// The inbox carries no authority. The native bridge still authenticates using
/// the OS vault, and GrantOwner checks the version on every operation.
final class CodexConnect {
  CodexConnect(
    this.inbox,
    this.owner,
    this.actor,
    this.ask, {
    this.activity,
    this.onError,
  });
  final Directory inbox;
  final GrantOwner owner;
  final UiActor actor;
  final CodexConsent ask;
  final UpdateActivity? activity;
  final void Function()? onError;
  static final _name = RegExp(
    r'^ask-(?:[a-zA-Z0-9]{20}|[a-f0-9]{32})(?:\.reply)?$',
  );
  Timer? _timer;
  bool _closed = false, _busy = false;
  final _clock = Stopwatch()..start();
  int _retryAfter = 0;

  void start() {
    _timer ??= Timer.periodic(
      const Duration(milliseconds: 750),
      (_) => unawaited(poll()),
    );
    unawaited(poll());
  }

  void dispose() {
    _closed = true;
    _timer?.cancel();
  }

  FileSystemEntityType _type(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false);
  bool _live(File file) {
    if (_closed ||
        activity?.pendingAdmission != null ||
        _type(inbox.path) != FileSystemEntityType.directory ||
        _type(file.path) != FileSystemEntityType.file)
      return false;
    final stat = file.statSync();
    return stat.size == 0 &&
        DateTime.now().difference(stat.modified).inMilliseconds.abs() < 4000;
  }

  Future<void> poll() async {
    if (_closed || _busy || activity?.pendingAdmission != null) return;
    _busy = true;
    void Function()? release;
    try {
      if (_type(inbox.path) == FileSystemEntityType.notFound)
        inbox.createSync();
      if (_type(inbox.path) != FileSystemEntityType.directory) return;
      final batch = <File>[];
      await for (final entry in inbox.list(followLinks: false)) {
        if (_closed) return;
        if (entry is! File || !_name.hasMatch(entry.uri.pathSegments.last))
          continue;
        final stat = entry.statSync();
        if (stat.type != FileSystemEntityType.file) continue;
        if (DateTime.now().difference(stat.modified).inSeconds > 120) {
          try {
            entry.deleteSync();
          } on FileSystemException {
            /* already removed */
          }
          continue;
        }
        if (!entry.path.endsWith('.reply') &&
            _live(entry) &&
            _type('${entry.path}.reply') == FileSystemEntityType.notFound)
          batch.add(entry);
        if (batch.length == 16) break;
      }
      bool live() => batch.any(_live);
      if (!live()) return;
      release = activity?.begin(UpdateBlocker.mcp);
      McpConfiguration? config;
      try {
        config = await authorize(live);
      } catch (_) {
        if (!_closed) onError?.call();
      }
      for (final file in batch) {
        if (!_live(file)) continue;
        final target = '${file.path}.reply';
        if (_type(target) != FileSystemEntityType.notFound) continue;
        final tmp = inbox.createTempSync('send-');
        try {
          final out = File('${tmp.path}/response');
          final value = config == null || !owner.enabled || !owner.available
              ? 'denied'
              : Platform.isWindows
              ? config.clientId
              : '${config.clientId}\n${config.command}\n';
          out.writeAsStringSync(value);
          out.renameSync(target);
        } finally {
          tmp.deleteSync(recursive: true);
        }
      }
    } on FileSystemException {
      // The launcher can disappear between enumeration and reply.
    } catch (_) {
      if (!_closed) onError?.call();
    } finally {
      release?.call();
      _busy = false;
    }
  }

  Future<McpConfiguration?> authorize(bool Function() live) async {
    GrantInfo? selected(List<GrantInfo> grants) {
      final active = grants.where((g) => g.codexPlugin && !g.revoked);
      return active.isEmpty ? null : active.single;
    }

    final before = selected(await owner.list(actor));
    if (!live() || _closed) return null;
    final enable = !owner.enabled;
    final renew =
        before != null &&
        (before.clockRollback || before.expiresAt <= owner.utcNow());
    if (before != null &&
        (before.exportPending || (before.cleanupRequired && !renew))) {
      throw StateError('Grant recovery required');
    }
    String id;
    if (before == null || renew || enable) {
      if (_clock.elapsedMilliseconds < _retryAfter) return null;
      if (!await ask(enable, renew, live)) {
        _retryAfter = _clock.elapsedMilliseconds + 60000;
        return null;
      }
      if (!live() || _closed) return null;
      final current = selected(await owner.list(actor));
      if (!live() ||
          _closed ||
          owner.enabled == enable ||
          current?.clientId != before?.clientId ||
          current?.version != before?.version)
        return null;
      if (enable) await owner.setEnabled(actor, true);
      if (!live() || _closed || !owner.enabled || !owner.available) return null;
      if (before == null) {
        id = (await owner.issueCodex(actor, confirmed: true)).clientId;
      } else {
        id = before.clientId;
        if (renew) {
          // Expiration closes the old channels and quarantines the credential.
          if (current!.cleanupRequired) await owner.retry(actor, id);
          if (!live() || _closed || !owner.enabled) return null;
          await owner.rotate(actor, id, confirmed: true);
        }
      }
    } else {
      id = before.clientId;
    }
    if (!live() || _closed || !owner.enabled || !owner.available) return null;
    return owner.configuration(actor, id);
  }
}
