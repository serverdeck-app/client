part of 'console_owner.dart';

/// Task identity comes from a verified grant. Input leases are shorter lived
/// and remain tied to an individual transport binding.
final class _ManagedTask {
  _ManagedTask(McpActor actor, this.options)
    : clientId = actor.clientId,
      grantVersion = actor.grantVersion;
  final String clientId;
  final int grantVersion;
  final ConsoleTask options;

  bool matches(McpActor actor, String id) =>
      clientId == actor.clientId &&
      grantVersion == actor.grantVersion &&
      options.id == id;
}

final class _ClosingConsole {
  _ClosingConsole(
    this.profileId,
    this.shellId,
    this.task,
    this.physical,
    this.unblock,
  );
  final String profileId, shellId;
  final _ManagedTask? task;
  final ConsoleOpening physical;
  final VoidCallback? unblock;
  VoidCallback? cancelTimer;
  void finish() {
    cancelTimer?.call();
    unblock?.call();
  }
}

extension _ConsoleTasks on ConsoleOwner {
  void _touchTask(_ConsoleSession session) {
    final task = session.task;
    if (task == null) return;
    final duration = Duration(milliseconds: task.options.idleTimeoutMs);
    final expires = now + duration;
    session.managedDeadline?.call();
    session.idleAt = expires;
    final generation = session.generation;
    void checkDeadline() {
      if (identical(_sessions[session.id], session) &&
          identical(session.task, task) &&
          session.generation == generation &&
          session.idleAt == expires) {
        final remaining = expires - now;
        if (remaining > Duration.zero) {
          session.managedDeadline = _schedule(remaining, checkDeadline);
        } else {
          _expireTask(session);
        }
      }
    }

    session.managedDeadline = _schedule(duration, checkDeadline);
  }

  bool _expireTask(_ConsoleSession session) {
    if (session.pendingDone ||
        session.task == null ||
        session.idleAt == null ||
        now < session.idleAt!)
      return false;
    _terminate(session, 'ended', 'idleTimeout');
    return true;
  }

  void _observeClose(
    _ConsoleSession session,
    VoidCallback? unblock,
    McpActor? principal,
  ) {
    final physical = session.physical;
    session.physical = null;
    if (physical == null || physical.isRetired) {
      unblock?.call();
      return;
    }
    final id = session.id;
    final entry = _ClosingConsole(
      session.profileId,
      session.shell.id,
      session.task,
      physical,
      unblock,
    );
    _closing[id] = entry;
    entry.cancelTimer = _schedule(const Duration(seconds: 5), () {
      if (!identical(_closing[id], entry) || physical.isRetired) return;
      if (principal != null)
        onFault?.call(principal, 'CONSOLE_CLEANUP_PENDING');
      final history = _history[id];
      if (history != null &&
          (history.reason == null || history.reason == 'closed')) {
        history.reason = 'CONSOLE_CLEANUP_PENDING';
      }
      _notify();
    });
    unawaited(
      physical.retired.then((_) {
        if (!identical(_closing[id], entry)) return;
        _closing.remove(id);
        entry.finish();
        final history = _history[id];
        if (history?.reason == 'CONSOLE_CLEANUP_PENDING')
          history!.reason = null;
        _notify();
      }),
    );
  }

  ConsoleActionValue? _reuseTask(
    ConsoleCaller caller,
    String profileId,
    ConsoleShellProfile shell,
    ConsoleTask options,
    int sequence,
  ) {
    final actor = caller.actor;
    if (actor is! McpActor || !options.valid) {
      throw const OperationFailure(FailureCode.invalidArgument);
    }
    for (final session in _sessions.values.toList()) {
      if (session.profileId != profileId || session.shell.id != shell.id)
        continue;
      if (session.claimedTask?.matches(actor, options.id) == true) {
        throw const OperationFailure(FailureCode.consoleOwnedByUser);
      }
      final managed = session.task;
      if (managed == null ||
          !managed.matches(actor, options.id) ||
          _expireTask(session))
        continue;
      _checkBase(session);
      if (!options.reuse ||
          managed.options.autoClose != options.autoClose ||
          managed.options.idleTimeoutMs != options.idleTimeoutMs ||
          session.shell.path != shell.path ||
          session.pendingDone) {
        throw const OperationFailure(FailureCode.conflict);
      }
      var lease = _lease(session);
      if (lease != null && !identical(lease.binding, caller.binding)) {
        throw const OperationFailure(FailureCode.consoleOwnedByOtherClient);
      }
      lease ??= _issue(session, caller);
      _notify();
      return ConsoleActionValue(
        sessionId: session.id,
        generation: session.generation,
        state: session.state,
        leaseToken: lease.token,
        operationSequence: sequence,
        capacityWarning: capacityWarning(profileId),
      );
    }
    if (_closing.values.any(
      (c) =>
          !c.physical.isRetired &&
          c.profileId == profileId &&
          c.shellId == shell.id &&
          c.task?.matches(actor, options.id) == true,
    )) {
      throw const OperationFailure(FailureCode.consoleCleanupPending);
    }
    return null;
  }

  ConsoleCleanupValue _cleanupTask(
    ConsoleCaller caller,
    String profileId,
    String taskId,
  ) {
    final actor = caller.actor;
    if (actor is! McpActor || !ConsoleTask.validId(taskId)) {
      throw const OperationFailure(FailureCode.invalidArgument);
    }
    _sanitizeSessions();
    if (repository.read((r) => r.profile(profileId)) == null) {
      throw const OperationFailure(FailureCode.profileNotFound);
    }
    final closed = <String>[], skipped = <String>[];
    for (final session in _sessions.values.toList()) {
      if (session.profileId != profileId ||
          session.task?.matches(actor, taskId) != true)
        continue;
      if (!_expireTask(session)) {
        if (session.pendingDone || _lease(session) != null) {
          skipped.add(session.id);
          continue;
        }
        _terminate(session, 'ended', 'closed');
      }
      if (_closing[session.id]?.physical.isRetired != false)
        closed.add(session.id);
    }
    final pending = [
      for (final entry in _closing.entries)
        if (entry.value.profileId == profileId &&
            !entry.value.physical.isRetired &&
            entry.value.task?.matches(actor, taskId) == true)
          entry.key,
    ];
    return ConsoleCleanupValue(closed, pending, skipped);
  }
}
