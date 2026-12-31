import 'dart:async';
import 'dart:math';
import 'dart:typed_data' show BytesBuilder;
import 'dart:convert';

import 'service_commands.dart';
import 'file_protocol.dart';
import 'file_channel.dart';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../files/write_access.dart';
import '../files/models.dart' show FileIssue;
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../runtime/capability.dart';
import '../runtime/owned_work.dart';
import '../runtime/update_activity.dart';
import '../storage/records.dart';
import '../software/software_owner.dart';
import '../software/check_owner.dart';
import 'command_port.dart';
import 'change_feed.dart';
import 'models.dart';
import 'operation_output.dart';
import 'operation_store.dart';

/// Local presentation excludes protected metadata and command contents.
typedef LocalOperation = ({
  String id,
  String profileId,
  String clientId,
  int version,
  String clientName,
  String kind,
  String state,
  int createdAt,
  int durationMs,
  int? exitCode,
  String? reason,
  bool cancelling,
  bool truncated,
  bool canRevoke,
  bool previousTarget,
});
typedef LocalDetails = ({
  LocalOperation item,
  String? command,
  OutputPage? output,
});

final class _Job {
  _Job(
    this.row,
    this.actor,
    this.binding,
    this.command,
    this.start,
    this.deadline,
    this.buffer,
    this.release,
  );
  OperationRecord row;
  String get id => row.operationId;
  final McpActor actor;
  final CommandBinding binding;
  String command;
  FileWrite? file;
  String? fileLock;
  final Duration start, deadline;
  final OperationOutput buffer;
  final VoidCallback? release;
  final waiters = <VoidCallback>{};
  CommandChannel? channel;
  VoidCallback? timer, retry, cleanup;
  int? lastOutput;
  bool pendingWrite = false,
      stopping = false,
      timeout = false,
      finalizing = false,
      persisted = false;
  void wake() {
    for (final done in waiters.toList()) {
      done();
    }
  }
}

VoidCallback _timer(Duration d, VoidCallback f) => Timer(d, f).cancel;

/// The pipe owns only the waiting request. An accepted operation belongs to
/// this runtime until both its durable transition and SSH retirement.
final class OperationOwner implements RuntimeCapability, FileWriteAccess {
  OperationOwner({
    required this.store,
    required this.port,
    required this.state,
    required this.actors,
    this.activity,
    SoftwareOwner? software,
    this.sshState,
    Stream<void>? sshChanges,
    Duration Function()? now,
    this.schedule = _timer,
    this.recordFault,
  }) {
    checks = software == null ? null : CheckOwner(store, software, _authorize);
    software?.latestCheck = checks?.local;
    software?.checkHistory = checks?.localHistory;
    final clock = Stopwatch()..start();
    this.now = now ?? () => clock.elapsed;
    _createFeed = () =>
        ChangeFeed(store, actors.ownerEpoch, this.now, schedule, [
          store.repository.domainChanges,
          store.repository.observationChanges,
          if (sshChanges != null) sshChanges,
        ]);
    outputs = OperationOutputPool(
      cursors: OperationCursors(store, actors.ownerEpoch),
      now: this.now,
    );
  }
  final OperationStore store;
  late final ChangeFeed Function() _createFeed;
  ChangeFeed? _feed;
  ChangeFeed get feed {
    if (_closed) throw const OperationException('SHUTTING_DOWN');
    return _feed ??= _createFeed();
  }

  final String Function(String)? sshState;
  void checkReader(McpActor actor) {
    _authorize(actor);
    if (!store.ready) throw const OperationException('STORAGE_UNAVAILABLE');
  }

  late final CheckOwner? checks;
  final CommandPort port;
  final OperationState state;
  final ActorAuthority actors;
  final UpdateActivity? activity;
  final ScheduleOwnedDeadline schedule;
  final void Function(McpActor, McpFault)? recordFault;
  late final Duration Function() now;
  late final OperationOutputPool outputs;
  final revision = ValueNotifier<int>(0);
  final _jobs = <String, _Job>{};
  final _fileUsers = <String>{};

  @override
  Future<ReleaseFileWrite> reserveFileWrite(
    String profileId,
    void Function() check,
  ) => _serial(() async {
    check();
    if (_closed) throw const FileIssue('SHUTTING_DOWN');
    if (_jobs.values.any(
          (j) => j.fileLock != null && j.row.profileId == profileId,
        ) ||
        !_fileUsers.add(profileId))
      throw const FileIssue('BUSY');
    var released = false;
    return () => _serial(() async {
      if (released) return;
      released = true;
      _fileUsers.remove(profileId);
      _pump();
    });
  });
  @visibleForTesting
  int retainedOutputBytes(String id) => _jobs[id]?.buffer.allocatedBytes ?? 0;
  int get activeCount => _jobs.values.where((j) => !j.finalizing).length;
  bool _closed = false, _pumping = false;
  VoidCallback? _poll;
  Future<void> _tail = Future.value();
  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _tail.then((_) => body());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  void _authorize(Actor actor) {
    if (_closed) throw const OperationException('SHUTTING_DOWN');
    if (!actors.owns(actor) || !state.isAuthorizedNow(actor))
      throw const OperationFailure(FailureCode.accessRevoked);
  }

  int _elapsed(_Job job) => (now() - job.start).inMilliseconds;
  bool _expired(_Job job) => now() >= job.deadline;

  final _readers = <void Function(String), String>{};
  Future<Map<String, Object?>> readFile(
    McpActor actor,
    CommandBinding binding,
    Map<String, Object?> args,
    WorkCancellation signal,
  ) {
    late FileChannel file;
    return _remoteRead(
      actor,
      binding,
      signal,
      (guard, stop) => file = FileChannel(binding, guard, read: args),
      (evidence) {
        if (!evidence.fileConfirmed)
          throw OperationException(evidence.failure ?? 'NETWORK_ERROR');
        return file.snapshot!;
      },
    );
  }

  Future<List<Map<String, Object?>>> serviceList(
    McpActor actor,
    CommandBinding binding,
    String? unit,
    WorkCancellation signal,
  ) {
    final stdout = BytesBuilder(), stderr = BytesBuilder();
    return _remoteRead(
      actor,
      binding,
      signal,
      (guard, stop) => binding.start(ServiceCommands.list, (data, err) {
        if (data.length + stdout.length + stderr.length > 1048576) {
          stop('OUTPUT_BUFFER_FULL');
          return;
        }
        (err ? stderr : stdout).add(data);
      }, guard),
      (evidence) {
        if (evidence.exitCode == null) {
          final reason = evidence.failure;
          throw OperationException(
            reason == null || reason == 'COMMAND_RESULT_UNKNOWN'
                ? 'NETWORK_ERROR'
                : reason,
          );
        }
        if (evidence.truncated)
          throw const OperationException('INVALID_RESPONSE');
        if (evidence.exitCode != 0)
          throw OperationException(
            ServiceCommands.failure(
              evidence.exitCode!,
              utf8.decode(stderr.takeBytes(), allowMalformed: true),
            ),
          );
        return ServiceCommands.parse(stdout.takeBytes(), unit);
      },
    );
  }

  Future<T> _remoteRead<T>(
    McpActor actor,
    CommandBinding binding,
    WorkCancellation signal,
    CommandChannel Function(void Function(), void Function(String)) start,
    T Function(CommandEvidence) decode,
  ) async {
    checkReader(actor);
    signal.check();
    binding.check();
    if (activity?.pendingAdmission != null)
      throw const OperationException('SHUTTING_DOWN');
    if (!binding.available())
      throw const OperationException('SSH_LOCAL_CAPACITY');
    final release = activity?.begin(UpdateBlocker.mcp);
    final deadline = now() + const Duration(seconds: 15);

    final done = Completer<CommandEvidence>();
    CommandChannel? channel;
    VoidCallback? cleanup;
    String? stopped;
    void stop(String code) {
      if (stopped != null) return;
      stopped = code;
      if (!done.isCompleted)
        done.complete(CommandEvidence(sent: false, failure: code));
      channel?.abort();
    }

    void checkAdmission() {
      checkReader(actor);
      if (now() >= deadline) stop('TIMEOUT');
      if (stopped != null) throw OperationException(stopped!);
    }

    void guard() {
      checkAdmission();
      binding.check();
    }

    void free() {
      cleanup?.call();
      _readers.remove(stop);
      release?.call();
    }

    _readers[stop] = actor.clientId;
    final timer = schedule(deadline - now(), () => stop('TIMEOUT'));
    final remove = signal.listen(() => stop('CANCELLED'));
    try {
      guard();
      final ch = start(guard, stop);
      channel = ch;
      unawaited(
        ch.retired.then((_) {
          free();
          _pump();
        }),
      );
      unawaited(
        ch.result.then((value) {
          if (!done.isCompleted) done.complete(value);
        }, onError: (Object _, StackTrace __) => stop('NETWORK_ERROR')),
      );
      if (stopped != null) ch.abort();
      final evidence = await done.future;
      checkAdmission();
      final value = decode(evidence);
      guard();
      return value;
    } finally {
      timer();
      remove();
      if (channel == null) {
        free();
      } else if (!channel.isRetired) {
        cleanup = schedule(const Duration(seconds: 5), () {
          if (!channel!.isRetired) _recordReaderCleanup(actor);
        });
      }
    }
  }

  void _recordReaderCleanup(McpActor actor) {
    if (_closed) return;
    // The SSH slot outlives the cancelled request, but never its grant.
    final principal = actors.mcp(
      clientId: actor.clientId,
      grantVersion: actor.grantVersion,
    );
    try {
      _authorize(principal);
    } catch (_) {
      return;
    }
    recordFault?.call(principal, const McpFault('CLEANUP_REQUIRED', 'cleanup'));
  }

  Future<String> writeFile(
    McpActor caller,
    String profile,
    Map<String, Object?> args,
    String key,
  ) {
    final path = args['path'] as String;
    final data = args['data'] as String;
    final tag = args['expectedTag'] as String?;
    return _enqueue(
      caller,
      profileId: profile,
      kind: 'write',
      payload: {'path': path, 'data': data, 'expectedTag': tag},
      command: '',
      key: key,
      file: (
        path: path,
        bytes: FileProtocol.decode(data),
        expected: tag,
        nonce: store.newId(),
      ),
    );
  }

  Future<String> restart(
    McpActor actor,
    String profile,
    String unit,
    String key,
  ) => _enqueue(
    actor,
    profileId: profile,
    command: ServiceCommands.restart(unit),
    kind: 'restart',
    payload: {'unit': unit},
    key: key,
  );
  Future<String> execute(
    McpActor caller, {
    required String profileId,
    required String command,
    String? key,
    String? taskId,
    String? checkId,
    int timeoutMs = 60000,
  }) => _enqueue(
    caller,
    profileId: profileId,
    command: command,
    kind: 'exec',
    payload: {'command': command},
    key: key,
    taskId: taskId,
    checkId: checkId,
    timeoutMs: timeoutMs,
  );

  Future<String> _enqueue(
    McpActor caller, {
    required String profileId,
    required String kind,
    FileWrite? file,
    required Map<String, Object?> payload,
    required String command,
    String? key,
    String? taskId,
    String? checkId,
    int timeoutMs = 60000,
  }) async {
    _authorize(caller);
    if (activity?.pendingAdmission != null)
      throw const OperationException('SHUTTING_DOWN');
    final release = activity?.begin(UpdateBlocker.mcp);
    var transferred = false;
    try {
      return await _serial(() async {
        final actor = actors.mcp(
          clientId: caller.clientId,
          grantVersion: caller.grantVersion,
        );
        late CommandBinding binding;
        late Duration start;
        final admission = await store.reserve(
          grant: grantOf(actor),
          profileId: profileId,
          kind: kind,
          payload: payload,
          key: key,
          taskId: taskId,
          checkId: checkId,
          linkCheck: key == null ? null : checks?.link,
          timeoutMs: timeoutMs,
          authorize: () => _authorize(caller),
          requireConnected: () {
            binding = port.bindCommand(actor, profileId);
            start = now();
          },
        );
        final row = admission.record, id = row.operationId;
        if (!admission.created) return id;
        final deadline = start + Duration(milliseconds: timeoutMs);
        final job = _Job(
          row,
          actor,
          binding,
          command,
          start,
          deadline,
          outputs.reserve(id),
          release,
        );
        if (file != null) {
          job.file = file;
          job.fileLock = store.digest('file.lock', {
            'profile': profileId,
            'path': file.path,
          });
        }
        _jobs[id] = job;
        transferred = true;
        job.timer = schedule(deadline - now(), () => _stop(job, timeout: true));
        revision.value++;
        if (_closed) {
          _stop(job);
        } else {
          _pump();
        }
        return id;
      });
    } finally {
      if (!transferred) release?.call();
    }
  }

  void _guard(_Job job) {
    if (_expired(job)) _stop(job, timeout: true);
    if (job.stopping || job.finalizing)
      throw const OperationException('CANCELLED');
    _authorize(job.actor);
    if (job.row.checkId != null && !checks!.dispatchable(job.row)) {
      _stop(job);
      throw const OperationException('CANCELLED');
    }
    job.binding.check();
  }

  void _pump() {
    if (_closed || _pumping) return;
    _poll?.call();
    _pumping = true;
    unawaited(
      _serial(() async {
        var poll = false;
        try {
          for (final job in _jobs.values.toList()) {
            if (_closed) break;
            if (job.stopping || job.finalizing || job.channel != null) continue;
            if (job.fileLock != null && _fileUsers.contains(job.row.profileId))
              continue;
            if (job.fileLock != null &&
                _jobs.values.any(
                  (other) =>
                      other.row.sequence < job.row.sequence &&
                      other.fileLock == job.fileLock,
                ))
              continue;
            try {
              _guard(job);
              if (!job.binding.available()) {
                poll = true;
                continue;
              }
              if (job.row.state == 'queued') {
                job.row = await store.start(job.id, () => _guard(job));
                revision.value++;
              }
              _guard(job);
              if (!job.binding.available()) {
                poll = true;
                continue;
              }
              final channel = job.file != null
                  ? FileChannel(job.binding, () => _guard(job), write: job.file)
                  : job.binding.start(job.command, (bytes, stderr) {
                      if (job.finalizing || bytes.isEmpty) return;
                      job.buffer.add(bytes, stderr: stderr);
                      job.lastOutput = store.utcNow();
                    }, () => _guard(job));
              job.channel = channel;
              unawaited(
                channel.retired.then((_) {
                  _release(job);
                  _pump();
                }),
              );
              unawaited(
                channel.result.then(
                  (result) => _complete(job, result),
                  onError: (Object _, StackTrace __) => _complete(
                    job,
                    CommandEvidence(sent: channel.sent, truncated: true),
                  ),
                ),
              );
            } catch (error) {
              final reason = switch (error) {
                OperationException e => e.code,
                OperationFailure e => e.code.wire,
                _ => 'SSH_CHANNEL_OPEN_FAILED',
              };
              if (reason == 'RESOURCE_EXHAUSTED' ||
                  reason == 'SSH_LOCAL_CAPACITY') {
                poll = true;
                continue;
              }
              if (_expired(job) || _closed || job.stopping) {
                _stop(job, timeout: _expired(job));
                continue;
              }
              await _finish(job, CommandEvidence(sent: false, failure: reason));
            }
          }
        } finally {
          _pumping = false;
          if (poll && !_closed)
            _poll = schedule(const Duration(milliseconds: 100), _pump);
        }
      }),
    );
  }

  Future<void> _complete(_Job job, CommandEvidence evidence) =>
      _serial(() async {
        if (job.finalizing) return;
        await _finish(job, evidence);
        _pump();
      });

  Future<void> _finish(_Job job, CommandEvidence evidence) async {
    job.finalizing = true;
    job.command = '';
    job.file = null;
    job.timer?.call();
    outputs.finish(job.id, transportLoss: evidence.truncated);
    final exit = evidence.exitCode;
    final (status, reason) = switch (exit) {
      _ when evidence.fileConfirmed => ('completed', null),
      0 => ('completed', null),
      int() => (
        'failed',
        job.row.kind == 'restart'
            ? ServiceCommands.failure(
                exit,
                outputs.localPreview(job.id)?.stderr ?? '',
              )
            : 'NON_ZERO_EXIT',
      ),
      _ when job.stopping && (!evidence.sent || evidence.terminated) => (
        'cancelled',
        job.timeout ? 'TIMEOUT' : 'CANCELLED',
      ),
      _ when !evidence.sent || evidence.failure == 'SSH_EXEC_REJECTED' => (
        'failed',
        evidence.failure ?? 'SSH_CHANNEL_OPEN_FAILED',
      ),
      _ => ('unknown', 'COMMAND_RESULT_UNKNOWN'),
    };
    if (reason != null && status != 'cancelled') {
      recordFault?.call(
        job.actor,
        McpFault.classify(switch (job.row.kind) {
          'write' => 'files.write',
          'restart' => 'services.restart',
          _ => 'commands.execute',
        }, reason),
      );
    }
    job.row
      ..cancelRequested = job.stopping
      ..state = status
      ..reason = reason
      ..exitCode = exit
      ..endedAt = store.utcNow()
      ..lastOutputAt = job.lastOutput
      ..durationMs = _elapsed(job)
      ..truncated = job.buffer.truncated;
    _watchCleanup(job);
    await _persist(job);
    job.wake();
    revision.value++;
  }

  Future<void> _persist(_Job job) async {
    job.retry?.call();
    if (job.persisted) return;
    try {
      final r = job.row;
      job.row = await store.finish(
        job.id,
        state: r.state,
        durationMs: r.durationMs,
        exitCode: r.exitCode,
        endedAt: r.endedAt,
        reason: r.reason,
        lastOutputAt: r.lastOutputAt,
        truncated: r.truncated,
        cancelRequested: job.stopping,
      );
      job.persisted = true;
      _release(job);
    } catch (_) {
      job.pendingWrite = true;
      if (job.channel?.sent == true) {
        job.row
          ..state = 'unknown'
          ..reason = 'COMMAND_RESULT_UNKNOWN'
          ..exitCode = null;
      }
      if (!_closed)
        job.retry = schedule(
          const Duration(seconds: 1),
          () => unawaited(
            _serial(() async {
              await _persist(job);
              _pump();
            }),
          ),
        );
    }
  }

  void _release(_Job job) {
    if (!job.persisted || job.channel?.isRetired == false) return;
    job.cleanup?.call();
    _jobs.remove(job.id);
    job.release?.call();
  }

  void _watchCleanup(_Job job) {
    if (job.channel?.isRetired != false) return;
    job.cleanup ??= schedule(const Duration(seconds: 5), () {
      if (job.channel?.isRetired == false)
        recordFault?.call(
          job.actor,
          const McpFault('CLEANUP_REQUIRED', 'cleanup'),
        );
    });
  }

  void _stop(_Job job, {bool timeout = false}) {
    if (job.finalizing || job.stopping) return;
    job.stopping = true;
    job.timeout = timeout;
    job.timer?.call();
    job.channel?.cancel();
    _watchCleanup(job);
    unawaited(_serial(() => _recordStop(job)));
  }

  Future<void> _recordStop(_Job job) async {
    if (job.finalizing) return;
    if (job.channel == null) {
      await _finish(job, const CommandEvidence(sent: false));
      _pump();
      return;
    }
    try {
      job.row = await store.cancel(
        job.id,
        _elapsed(job),
        guard: () {},
        timeout: job.timeout,
      );
    } catch (_) {
      // A failed cancellation write cannot withdraw a TERM already requested.
      // The final settlement records the request as well.
    }
    revision.value++;
  }

  Future<void> cancel(Actor actor, String id) async {
    read(actor, id);
    final job = _jobs[id];
    if (job != null) _stop(job);
    await _tail;
    _authorize(actor);
  }

  void invalidateClient(String clientId) {
    _feed?.invalidate(clientId);
    for (final r in _readers.entries.toList()) {
      if (r.value == clientId) r.key('ACCESS_REVOKED');
    }
    for (final job in _jobs.values.where((j) => j.actor.clientId == clientId)) {
      job.wake();
      _stop(job);
    }
  }

  OperationRecord read(Actor actor, String id) {
    _authorize(actor);
    final row = store.get(id);
    if (row == null ||
        actor is McpActor &&
            (row.targetChanged ||
                grantOf(actor) != (row.clientId, row.grantVersion)))
      throw const OperationException('OPERATION_NOT_FOUND');
    final job = _jobs[id];
    if (job != null && row.endedAt == null) {
      if (job.pendingWrite) {
        // Only overlay the outcome. The target may have changed since dispatch.
        final pending = job.row;
        return row
          ..state = pending.state
          ..reason = pending.reason
          ..endedAt = pending.endedAt
          ..durationMs = pending.durationMs
          ..lastOutputAt = pending.lastOutputAt
          ..exitCode = pending.exitCode
          ..truncated = pending.truncated
          ..cancelRequested = pending.cancelRequested;
      }
      row
        ..durationMs = _elapsed(job)
        ..lastOutputAt = job.lastOutput
        ..cancelRequested = job.stopping
        ..truncated = job.buffer.truncated;
    }
    return row;
  }

  LocalOperation localSummary(UiActor actor, String profileId, String id) {
    final r = read(actor, id);
    if (r.profileId != profileId)
      throw const OperationException('OPERATION_NOT_FOUND');
    final grant = store.repository.read((db) => db.grant(r.clientId));
    return (
      id: id,
      profileId: profileId,
      clientId: r.clientId,
      clientName: grant?.name ?? r.clientId,
      version: r.grantVersion,
      kind: r.kind,
      state: r.state,
      createdAt: r.createdAt,
      durationMs: r.durationMs,
      exitCode: r.exitCode,
      reason: r.reason,
      cancelling: r.cancelRequested && r.endedAt == null,
      truncated: r.truncated,
      previousTarget: r.targetChanged,
      canRevoke:
          grant != null &&
          grant.revokedAt == null &&
          grant.grantVersion == r.grantVersion &&
          grant.expiresAt > store.utcNow(),
    );
  }

  ({List<LocalOperation> items, int total, int page}) localHistory(
    UiActor actor,
    String profileId,
    int page,
  ) {
    _authorize(actor);
    if (!store.ready) throw const OperationException('STORAGE_UNAVAILABLE');
    final cutoff = store.utcNow() - OperationStore.retentionMs;
    final rows =
        store.repository
            .read((db) => db.operations(profileId: profileId))
            .where((r) => r.endedAt == null || r.endedAt! > cutoff)
            .toList()
          ..sort((a, b) => b.sequence.compareTo(a.sequence));
    final current = page.clamp(0, max(0, rows.length - 1) ~/ 25);
    final items = rows
        .skip(current * 25)
        .take(25)
        .map((r) => localSummary(actor, profileId, r.operationId))
        .toList();
    return (items: items, total: rows.length, page: current);
  }

  LocalDetails localDetails(UiActor actor, String profileId, String id) {
    final item = localSummary(actor, profileId, id);
    final job = _jobs[id];
    final showCommand =
        item.kind == 'exec' &&
        item.state == 'running' &&
        job != null &&
        !job.finalizing;
    return (
      item: item,
      command: showCommand ? job.command : null,
      output: outputs.localPreview(id),
    );
  }

  OutputPage output(
    Actor actor,
    String id, {
    String? cursor,
    int maxBytes = 16384,
    int maxLines = 200,
    bool plain = true,
  }) {
    final r = read(actor, id);
    return outputs.page(
      id,
      (r.clientId, r.grantVersion),
      cursor: cursor,
      maxBytes: maxBytes,
      maxLines: maxLines,
      plain: plain,
    );
  }

  Future<void> wait(
    McpActor actor,
    String id,
    int waitMs,
    WorkCancellation signal, {
    Duration? until,
  }) async {
    final row = read(actor, id);
    final job = _jobs[id];
    if (row.endedAt != null || job == null || waitMs == 0) return;
    final end = until != null && until < job.deadline ? until : job.deadline;
    final ms = min(waitMs, (end - now()).inMilliseconds);
    if (ms <= 0) return;
    final done = Completer<void>();
    void wake() {
      if (!done.isCompleted) done.complete();
    }

    job.waiters.add(wake);
    final remove = signal.listen(wake);
    final timer = schedule(Duration(milliseconds: ms), wake);
    try {
      await done.future;
    } finally {
      timer();
      remove();
      job.waiters.remove(wake);
    }
  }

  @override
  String get id => 'commands';
  @override
  Future<void> stopAdmission() async {
    _closed = true;
    for (final stop in _readers.keys.toList()) {
      stop('SHUTTING_DOWN');
    }
    if (_feed != null) await _feed!.dispose();
    _poll?.call();
    for (final job in _jobs.values) {
      job.wake();
    }
  }

  @override
  Future<void> cancelPending() async {
    for (final job in _jobs.values) {
      _stop(job);
    }
    await _tail;
  }

  @override
  Future<void> closeSessions() async {}
  @override
  Future<void> drain() async {
    await _tail;
    for (final j in _jobs.values.toList()) {
      final channel = j.channel;
      if (channel != null) {
        try {
          await channel.result;
        } catch (_) {}
        if (!channel.isRetired)
          throw const OperationException('CLEANUP_REQUIRED');
      }
    }
    await _serial(() async {
      for (final job in _jobs.values.toList()) {
        if (job.finalizing) await _persist(job);
      }
    });
    if (_readers.isNotEmpty) throw const OperationException('CLEANUP_REQUIRED');
    if (_jobs.isNotEmpty) throw const OperationException('STORAGE_UNAVAILABLE');
  }

  @override
  Future<void> dispose() async {
    if (_feed != null) await _feed!.dispose();
    outputs.dispose();
    revision.dispose();
  }
}
