part of 'files_owner.dart';

final class _FileWork {
  _FileWork(this.owner, this.action, this.session) : id = owner.newId();
  final FilesOwner owner;
  final FileAction action;
  final FileSession session;
  final String id;
  final interrupted = Completer<void>();
  final released = Completer<void>();
  FileLease? lease;
  FilePrompt? prompt;
  ReleaseFileWrite? unlock;
  FilePhase phase = FilePhase.check;
  String? stopped, temporary, documentName;
  bool sent = false, confirmed = false, partial = false, refreshing = false;
  bool existingDestination = false;
  bool missingSourceSize = false;
  bool localFailure = false;

  Future<T> localCall<T>(Future<T> Function() call) async {
    check();
    try {
      return await call();
    } on FileIssue {
      localFailure = true;
      rethrow;
    }
  }

  bool localOpen = false, waiting = false, pendingRelease = false;
  bool _completed = false, _aborted = false;
  int bytes = 0;
  int? total;
  late Duration _deadline;
  Duration? _idle, _opening;
  VoidCallback? _timer, _retirementTimer, _dialog;
  Completer<void>? _resumed;

  bool get interruptible =>
      !_completed &&
      stopped == null &&
      !confirmed &&
      action != FileAction.list &&
      action != FileAction.config &&
      action != FileAction.preview;
  bool get transfer =>
      action == FileAction.download || action == FileAction.upload;
  void check() {
    if (stopped != null) throw FileIssue(stopped!);
    if (_completed ||
        !identical(owner._work, this) ||
        !identical(owner._session, session))
      throw const FileIssue('STALE');
    if (owner._stopped) throw const FileIssue('SHUTTING_DOWN');
    if (owner.now() >= _next) throw const FileIssue('TIMEOUT');
    session.check(owner._config);
  }

  Duration get _next {
    var t = _deadline;
    if (_idle != null && _idle! < t) t = _idle!;
    if (_opening != null && _opening! < t) t = _opening!;
    return t;
  }

  void _arm() {
    _timer?.call();
    _timer = owner.schedule(_next - owner.now(), () {
      if (!_completed && stopped == null) {
        if (owner.now() >= _next) {
          stop('TIMEOUT');
        } else {
          _arm();
        }
      }
    });
  }

  void start({bool transmitting = false}) {
    final now = owner.now();
    _deadline =
        now +
        (transmitting
            ? const Duration(minutes: 30)
            : const Duration(seconds: 30));
    _idle = transmitting ? now + const Duration(seconds: 30) : null;
    _opening = null;
    _arm();
  }

  void progress(int count) {
    check();
    bytes += count;
    _idle = owner.now() + const Duration(seconds: 30);
    _arm();
    owner._changed();
  }

  void stage(FilePhase value) {
    check();
    phase = value;
    owner._changed();
    check();
  }

  void _watchRelease() {
    _retirementTimer ??= owner.schedule(const Duration(seconds: 5), () {
      if (!released.isCompleted) {
        waiting = true;
        owner._changed();
      }
    });
  }

  void _abort() {
    final l = lease;
    if (l == null || _aborted) return;
    _aborted = true;
    l.onDataCommit = null;
    l.abort();
    if (!l.isRetired) _watchRelease();
  }

  void _cancelLocal() {
    if (!localOpen) return;
    localOpen = false;
    unawaited(owner.local.cancel(id).catchError((Object _) {}));
  }

  void stop(String reason) {
    if (stopped != null || _completed) return;
    stopped = reason;
    _timer?.call();
    _abort();
    _cancelLocal();
    final pending = prompt;
    if (pending != null && !pending._answer.isCompleted)
      pending._answer.complete('');
    resume();
    interrupted.complete();
  }

  Future<SftpClient> connect() async {
    stage(FilePhase.connecting);
    _opening = owner.now() + const Duration(seconds: 5);
    _arm();
    _aborted = false;
    final l = lease = session.start(check);
    final client = await l.ready;
    check();
    final hello = await client.handshake;
    check();
    if (hello.version != 3) throw const FileIssue('UNSUPPORTED');
    _opening = null;
    _arm();
    stage(FilePhase.read);
    return client;
  }

  Future<void> disconnect() async {
    check();
    _abort();
    await lease?.retired;
    check();
    _retirementTimer?.call();
    _retirementTimer = null;
    waiting = false;
    lease = null;
  }

  Future<void> reserve() async {
    check();
    final release = await owner.writes.reserveFileWrite(
      session.profile.profileId,
      check,
    );
    try {
      check();
      unlock = release;
    } catch (_) {
      await release();
      rethrow;
    }
  }

  void _beginDialog(FilePhase value) {
    check();
    _deadline = owner.now() + const Duration(minutes: 10);
    _idle = null;
    _arm();
    _dialog = owner.updateActivity?.begin(UpdateBlocker.dialog);
    stage(value);
  }

  void _endDialog() {
    _dialog?.call();
    _dialog = null;
  }

  Future<String> ask(
    String path, {
    String? name,
    String? source,
    bool beforePick = false,
  }) async {
    final p = prompt = FilePrompt._(
      action,
      path,
      name: name,
      source: source,
      beforePick: beforePick,
    );
    try {
      _beginDialog(FilePhase.confirm);
      final value = await (owner._remotePrompt?.call(p) ?? p._answer.future);
      check();
      return value;
    } finally {
      prompt = null;
      _endDialog();
    }
  }

  Duration? _pickStarted;
  // Only a sample belonging to the current foreground can authorize I/O.
  // Android may reject the previous sample when focus changes while awaiting it.
  Future<Duration?> _sample(int epoch) async {
    try {
      final time = await owner.pickerClock!();
      return owner._resumed && epoch == owner._focusGeneration ? time : null;
    } catch (_) {
      if (!owner._resumed || epoch != owner._focusGeneration) return null;
      throw const FileIssue('TIMEOUT');
    }
  }

  // The Android uptime clock may stop while the device sleeps in SAF.
  // Recheck before accepting a result and also when the provider is stuck.
  Future<void> _checkPickerDeadline() async {
    final start = _pickStarted;
    if (start == null || stopped != null || _completed || !owner._resumed)
      return;
    final epoch = owner._focusGeneration;
    try {
      final time = await _sample(epoch);
      if (_pickStarted == null ||
          time == null ||
          epoch != owner._focusGeneration ||
          !owner._resumed ||
          stopped != null ||
          _completed)
        return;
      final elapsed = time - start;
      if (elapsed.isNegative || elapsed >= const Duration(minutes: 10)) {
        stop('TIMEOUT');
        return;
      }
      final end = owner.now() + const Duration(minutes: 10) - elapsed;
      if (end < _deadline) {
        _deadline = end;
        _arm();
      }
    } catch (_) {
      if (_pickStarted != null &&
          owner._resumed &&
          epoch == owner._focusGeneration)
        stop('TIMEOUT');
    }
  }

  void resume() {
    if (_pickStarted != null && stopped == null)
      unawaited(_checkPickerDeadline());
    final value = _resumed;
    _resumed = null;
    value?.complete();
  }

  Future<LocalSelection> pick({required bool upload}) async {
    try {
      _beginDialog(FilePhase.pick);
      while (true) {
        if (!owner._resumed) await (_resumed = Completer<void>()).future;
        check();
        if (!owner._resumed) continue;
        if (owner.pickerClock == null) break;
        final epoch = owner._focusGeneration;
        final time = await _sample(epoch);
        check();
        if (time == null || epoch != owner._focusGeneration || !owner._resumed)
          continue;
        // Sampling or an overlay must never reset the ten-minute budget.
        final spent = owner.now() + const Duration(minutes: 10) - _deadline;
        _pickStarted = time - spent;
        break;
      }
      localOpen = true;
      if (!upload && owner.android) partial = true;
      final selected = await localCall(
        () => owner.local.pick(id, upload: upload),
      );
      check();
      while (true) {
        if (!owner._resumed) await (_resumed = Completer<void>()).future;
        check();
        if (!owner._resumed) continue;
        final epoch = owner._focusGeneration;
        if (_pickStarted != null) await _checkPickerDeadline();
        check();
        if (owner._resumed && epoch == owner._focusGeneration) break;
      }
      if (selected == null) {
        partial = false;
        localOpen = false;
        throw const FileIssue('CANCELLED');
      }
      documentName = selected.name;
      return selected;
    } finally {
      _pickStarted = null;
      _endDialog();
    }
  }

  FileResult result(String? issue) {
    final outcome = confirmed || issue == null
        ? FileOutcome.ok
        : sent
        ? FileOutcome.unknown
        : issue == 'CANCELLED'
        ? FileOutcome.cancelled
        : FileOutcome.failed;
    return FileResult(
      action,
      outcome,
      issue: issue,
      phase: phase,
      partial: partial,
      existingDestination: existingDestination,
      missingSourceSize: missingSourceSize,
      localFailure: localFailure,
      temporaryPath: partial && identical(owner._session, session)
          ? temporary
          : null,
      documentName: identical(owner._session, session) ? documentName : null,
      bytes: bytes,
      refreshFailed: confirmed && refreshing && issue != null,
    );
  }

  Future<void> finish() async {
    _completed = true;
    _timer?.call();
    _endDialog();
    prompt = null;
    _abort();
    _cancelLocal();
    phase = FilePhase.retiring;
    pendingRelease = lease?.isRetired == false;
    if (pendingRelease) await lease!.retired;
    await unlock?.call();
    _retirementTimer?.call();
    released.complete();
  }
}
