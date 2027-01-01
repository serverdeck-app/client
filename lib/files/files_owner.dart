import 'dart:async';
import 'dart:convert';

import '../domain/actor.dart';
import '../software/software_models.dart';

import 'dart:math';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

import '../domain/models.dart';
import '../operations/file_port.dart';
import '../runtime/capability.dart';
import '../runtime/owned_work.dart';
import '../runtime/update_activity.dart';
import 'directory.dart';
import 'local_file_port.dart';
import 'models.dart';
import 'path_rules.dart';
import 'preview.dart';
import 'sftp_port.dart';
import 'write_access.dart';

part 'file_work.dart';
part 'mutations.dart';
part 'transfer.dart';
part 'sftp_session.dart';

final class FilePrompt {
  FilePrompt._(
    this.action,
    this.path, {
    this.name,
    this.source,
    this.beforePick = false,
  });
  final FileAction action;
  final String path;
  final String? name, source;
  final bool beforePick;
  final _answer = Completer<String>();
  bool get needsName => name != null;
  bool accepts(String value) {
    if (!needsName) return true;
    if (!validFileName(value)) return false;
    try {
      final dest = childPath(
        action == FileAction.rename ? parentPath(path) : path,
        value,
      );
      return dest != path;
    } on FileIssue {
      return false;
    }
  }
}

/// One in-memory view per runtime. A binding is never silently replaced after
/// disconnect. The write fence and the update blocker outlive the UI result.
final class FilesOwner implements RuntimeCapability, Listenable {
  FilesOwner({
    required this.sources,
    required this.local,
    required this.newId,
    this.android = false,
    this.pickerClock,
    this.updateActivity,
    Duration Function()? now,
    ScheduleOwnedDeadline? schedule,
  }) : _resumed = !android,
       schedule = schedule ?? _schedule {
    final clock = Stopwatch()..start();
    this.now = now ?? () => clock.elapsed;
    for (final stream in sources.changes) {
      _subscriptions.add(stream.listen((_) => revalidate()));
    }
  }
  static VoidCallback _schedule(Duration d, VoidCallback f) =>
      Timer(d, f).cancel;
  @override
  String get id => 'files';
  final FileSources sources;
  final LocalFilePort local;
  final bool android;
  final Future<Duration> Function()? pickerClock;
  final UpdateActivity? updateActivity;
  late final Duration Function() now;
  final ScheduleOwnedDeadline schedule;
  final String Function() newId;
  FileWriteAccess writes = LocalFileWriteAccess();
  final _subscriptions = <StreamSubscription<void>>[];
  final _revision = ValueNotifier(0);
  @override
  void addListener(VoidCallback listener) => _revision.addListener(listener);
  @override
  void removeListener(VoidCallback listener) =>
      _revision.removeListener(listener);
  void _changed() {
    if (!_disposed) _revision.value++;
  }

  bool _stopped = false, _disposed = false, _resumed;
  int _generation = 0;
  int _focusGeneration = 0;
  _FileWork? _work;
  FileSession? _session;
  ConfigLink? _config;
  FileDirectory? _directory;
  FilePreview? _preview;
  FileResult? _result;
  bool _stale = false;
  bool get visible => _resumed && !_stopped;
  int get generation => _generation;

  /// Event handlers belong to the view and action that created them. Even
  /// if the screen is reused, an old event cannot target its successor.
  ({int generation, String? actionId}) get origin =>
      (generation: _generation, actionId: _work?.id);
  bool accepts(({int generation, String? actionId}) source) =>
      visible && source == origin;

  FutureOr<void> Function() event(FutureOr<void> Function() callback) {
    final source = origin;
    return () {
      if (accepts(source)) return callback();
    };
  }

  FilesOwner? _agent;
  Future<String> Function(FilePrompt)? _remotePrompt;
  bool get agentBusy => _agent != null;
  bool get busy => _work != null || agentBusy;
  bool get waitingForRelease => _work?.waiting == true;
  bool get needsLeaveDecision => _work?.interruptible == true;
  bool get stale => _stale;
  bool get attached => _session != null;
  String? get activeProfileId => _session?.profile.profileId;
  FileDirectory? get directory => visible ? _directory : null;
  FilePreview? get preview => visible ? _preview : null;
  FileResult? get result => visible ? _result : null;
  FilePrompt? get prompt => visible && attached ? _work?.prompt : null;
  FileAction? get action => _work?.action;
  FilePhase? get phase => _work?.phase;
  int get bytes => _work?.bytes ?? 0;
  int? get total => _work?.total;
  String? get documentName => visible && attached ? _work?.documentName : null;

  void revalidate() {
    final session = _session;
    if (session == null || _stopped) return;
    try {
      session.check(_config);
    } catch (error) {
      _forget(fileIssue(error));
    }
  }

  void lifecycle(AppLifecycleState? state) {
    if (!android || _stopped) return;
    if (_resumed != (state == AppLifecycleState.resumed)) _focusGeneration++;
    _resumed = state == AppLifecycleState.resumed;
    final work = _work;
    if (_resumed) {
      revalidate();
      work?.resume();
    } else if (state != AppLifecycleState.inactive) {
      if (state != AppLifecycleState.detached &&
          work?.phase == FilePhase.pick &&
          work?.localOpen == true &&
          work?.stopped == null) {
        // Keep only the selected object and picker context inside the action.
        _directory = null;
        _preview = null;
        _result = null;
        _stale = true;
      } else {
        _forget(state == AppLifecycleState.detached ? 'REVOKED' : 'CANCELLED');
        return;
      }
    }
    _changed();
  }

  void _forget(String reason, {bool hideResult = false}) {
    final work = _work;
    _generation++;
    _session = null;
    _config = null;
    _directory = null;
    _preview = null;
    _stale = false;
    work?.stop(reason);
    final old = work?.result(reason) ?? _result;
    final confirmed =
        old?.outcome == FileOutcome.ok &&
        switch (old?.action) {
          FileAction.upload ||
          FileAction.download ||
          FileAction.mkdir ||
          FileAction.rename ||
          FileAction.remove => true,
          _ => false,
        };
    _result = hideResult
        ? null
        : FileResult(
            old?.action ?? FileAction.list,
            confirmed
                ? FileOutcome.ok
                : old?.outcome == FileOutcome.unknown
                ? FileOutcome.unknown
                : reason == 'CANCELLED'
                ? FileOutcome.cancelled
                : FileOutcome.failed,
            issue: reason,
            redacted: true,
            refreshFailed: old?.refreshFailed ?? false,
            partial: old?.partial ?? false,
          );
    _changed();
  }

  void leave() => _forget('CANCELLED', hideResult: true);
  void cancel() => _work?.stop('CANCELLED');
  void confirm(FilePrompt prompt, {String name = ''}) {
    final work = _work;
    if (!visible ||
        work == null ||
        !identical(prompt, work.prompt) ||
        prompt._answer.isCompleted ||
        !prompt.accepts(name))
      return;
    try {
      work.check();
    } catch (e) {
      work.stop(fileIssue(e));
      return;
    }
    prompt._answer.complete(name);
  }

  void closePreview() {
    if (_preview != null && _directory != null) {
      if (busy) cancel();
      _preview = null;
      _result = null;
      _config = null;
      _generation++;
      _changed();
    }
  }

  String? _admission() {
    if (_stopped || updateActivity?.pendingAdmission != null)
      return 'SHUTTING_DOWN';
    if (busy) return 'BUSY';
    if (!_resumed) return 'REVOKED';
    return null;
  }

  Future<FileResult> enter(ProfileView profile, {ConfigLink? config}) {
    final kind = config == null ? FileAction.list : FileAction.config;
    final denied = _admission();
    if (denied != null) {
      if (!attached) _generation++;
      return _failure(kind, denied, publish: !attached && visible);
    }
    _generation++;
    _directory = null;
    _preview = null;
    _config = config;
    _stale = false;
    try {
      _session = sources.bind(profile);
      _session!.check(config);
    } catch (e) {
      _session = null;
      _config = null;
      return _failure(kind, fileIssue(e), publish: true);
    }
    if (config == null) return list(null);
    return _run(kind, (work) async {
      final card = await sources.getCard(config.card.softwareId);
      work.check();
      if (!config.matches(profile, card)) throw const FileIssue('STALE');
      await _open(work, config.path, null);
    });
  }

  Future<FileResult> list(String? path) => _run(FileAction.list, (work) async {
    final client = await work.connect();
    work.check();
    final directory = await readDirectory(client, path);
    work.check();
    _publishDirectory(directory);
  });

  void _publishDirectory(FileDirectory directory) {
    _directory = directory;
    _preview = null;
    _config = null;
    _stale = false;
    _generation++;
  }

  Future<void> _open(
    _FileWork work,
    String path,
    SftpFileAttrs? expected,
  ) async {
    final client = await work.connect();
    work.check();
    final attrs = await inspectPath(client, path, expected: expected);
    work.check();
    if (attrs.isDirectory) {
      final dir = await readDirectory(client, path, expected: attrs);
      work.check();
      _publishDirectory(dir);
    } else {
      final view = await readPreview(client, path, attrs);
      work.check();
      _preview = view;
      _generation++;
    }
  }

  Future<FileResult> open(FileEntry entry) =>
      _run(FileAction.preview, (work) async {
        _require(entry);
        await _open(work, entry.path!, entry.attrs);
      });
  FileDirectory _require([FileEntry? entry]) {
    final d = _directory;
    if (d == null ||
        _stale ||
        _preview != null ||
        entry != null && !d.entries.contains(entry))
      throw const FileIssue('STALE');
    if (entry != null && !entry.available)
      throw const FileIssue('UNSUPPORTED_TYPE');
    return d;
  }

  Future<FileResult> _failure(
    FileAction action,
    String issue, {
    bool publish = false,
  }) {
    final result = FileResult(action, FileOutcome.failed, issue: issue);
    if (publish) {
      _result = result;
      _changed();
    }
    return Future.value(result);
  }

  Future<FileResult> _run(
    FileAction action,
    Future<void> Function(_FileWork) body,
  ) async {
    final denied = _admission();
    if (denied != null) return _failure(action, denied);
    final session = _session;
    if (session == null)
      return _failure(action, 'NOT_CONNECTED', publish: true);
    _generation++;
    final work = _work = _FileWork(this, action, session);
    _result = null;
    final release = updateActivity?.begin(UpdateBlocker.data);
    work.start();
    String? issue;
    try {
      work.check();
      _changed();
      await Future.any<void>([
        work.interrupted.future,
        Future.sync(() => body(work)),
      ]);
      work.check();
    } catch (e) {
      issue = work.stopped ?? fileIssue(e);
      if (work.stopped == null) {
        try {
          work.check();
        } catch (error) {
          issue = fileIssue(error);
        }
      }
    }
    final result = work.result(issue);
    if (identical(_session, session)) {
      if (const {'NOT_CONNECTED', 'REVOKED', 'SHUTTING_DOWN'}.contains(issue)) {
        _forget(issue!);
      } else {
        try {
          session.check(_config);
        } catch (error) {
          _forget(fileIssue(error));
        }
      }
    }
    if (identical(_session, session)) {
      _result = result;
      if (result.outcome == FileOutcome.unknown ||
          result.refreshFailed ||
          issue == 'CONFLICT' ||
          issue != null &&
              (action == FileAction.list || action == FileAction.preview)) {
        _stale = true;
      }
    }
    final retired = work.finish();
    Future<void> clear() async {
      await retired;
      release?.call();
      if (!identical(_work, work)) return;
      _work = null;
      _changed();
    }

    final cleanup = clear();
    if (work.pendingRelease) {
      _changed();
    } else {
      await cleanup;
    }
    return result;
  }

  @override
  Future<void> stopAdmission() async {
    if (_stopped) return;
    _stopped = true;
    _forget('SHUTTING_DOWN');
    await _agent?.stopAdmission();
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
  }

  @override
  Future<void> cancelPending() async {
    _work?.stop('SHUTTING_DOWN');
  }

  @override
  Future<void> closeSessions() async {}
  @override
  Future<void> drain() async {
    await _agent?.drain();
    final work = _work;
    if (work == null) return;
    final wait = Completer<void>();
    final stop = schedule(const Duration(seconds: 5), wait.complete);
    try {
      await Future.any([work.released.future, wait.future]);
    } finally {
      stop();
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    await stopAdmission();
    await drain();
    _disposed = true;
    _revision.dispose();
  }
}
