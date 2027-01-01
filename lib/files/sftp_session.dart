part of 'files_owner.dart';

typedef _Map = Map<String, dynamic>;
const _staleAction = FileIssue('CONFLICT');
const _occupied = FileIssue('BUSY');

/// A server-side coroutine advances by exactly one validated request at a time.
/// The caller sees the write acknowledgement only on the next source read.
class _Exchange {
  _Exchange(this.id, this.session, this.link, this.kind, this.path);
  final String id, kind, path;
  final FileSession session;
  final ConfigLink? link;
  String phase = 'running';
  int size = 0, offset = 0;
  bool eof = false;
  _Map? previous, response;
  final completed = Completer<_Map>();
  var outgoing = Completer<_Map>();
  Completer<_Map>? incoming;
  _Map get status => {
    'actionId': id,
    'phase': phase,
    'size': size,
    'bytes': offset,
    'outcome': null,
  };
  Future<_Map> pause(String state, _Map message) {
    phase = state;
    final next = incoming = Completer<_Map>();
    outgoing.complete(message);
    return next.future;
  }

  Future<_Map> send(_Map request) {
    final next = incoming;
    if (next == null) throw _occupied;
    incoming = null;
    phase = 'running';
    outgoing = Completer<_Map>();
    next.complete(request);
    return outgoing.future;
  }

  void finish(_Map result) {
    phase = 'done';
    completed.complete(result);
    previous = response = null;
    incoming?.complete({});
    incoming = null;
    if (!outgoing.isCompleted) outgoing.complete(result);
    outgoing = completed;
  }

  void guard() => session.check(link);
}

class _Listing {
  _Listing(this.session, this.folder, this.end, String Function() id)
    : snapshot = id(),
      ids = [for (final _ in folder.entries) id()];
  final FileSession session;
  final FileDirectory folder;
  final Duration end;
  final String snapshot;
  final List<String> ids;
  final cursors = <String, int>{};
  FileEntry find(String id) {
    final i = ids.indexOf(id);
    if (i < 0) throw _staleAction;
    final e = folder.entries[i];
    if (!e.available) throw const FileIssue('UNSUPPORTED_TYPE');
    return e;
  }

  _Map page(int start, String Function() id) {
    final next = start + 50;
    String? cursor;
    if (next < ids.length) {
      cursor =
          cursors.keys.where((k) => cursors[k] == next).firstOrNull ?? id();
      cursors[cursor] = next;
    }
    return {
      'snapshotId': snapshot,
      'type': 'directory',
      'path': folder.path,
      'nextCursor': cursor,
      'items': [for (var i = start; i < min(next, ids.length); i++) _row(i)],
    };
  }

  _Map _row(int i) {
    final entry = folder.entries[i], a = entry.attrs;
    if (entry.path == null)
      return {'index': entry.unavailableIndex ?? i, 'reason': 'INVALID_PATH'};
    if ((a.size ?? 0) > 9007199254740991) throw const FileIssue('LIMIT');
    return {
      'entryId': ids[i],
      'name': entry.name,
      'type': entry.type.name,
      'size': a.size,
      'mode': a.mode?.value,
      'mtime': a.modifyTime,
      'uid': a.userID,
      'gid': a.groupID,
    };
  }
}

class SftpSession {
  SftpSession(
    this.parent,
    McpActor actor,
    this.profile,
    Future<SoftwareCardView?> Function(String) getCard,
    bool Function() admitted,
  ) {
    final src = parent.sources;
    child = FilesOwner(
      sources: FileSources(
        actor: actor,
        port: src.port,
        admitted: () => !closed && admitted(),
        matches: src.matches,
        session: src.session,
        getCard: getCard,
        card: src.card,
        changes: src.changes,
      ),
      newId: parent.newId,
      local: parent.local,
      now: parent.now,
      schedule: parent.schedule,
      updateActivity: parent.updateActivity,
    )..writes = parent.writes;
  }
  final FilesOwner parent;
  late final FilesOwner child;
  final Future<ProfileView> Function(String) profile;
  _Listing? _listing;
  _Exchange? _active;
  final _past = <String, ({Duration end, _Map value, void Function() guard})>{};
  bool closed = false, _binding = false;
  VoidCallback? _expiry;

  void close() {
    if (closed) return;
    closed = true;
    _expiry?.call();
    _past.clear();
    _listing = null;
    child.cancel();
    unawaited(child.dispose());
  }

  void _expire() {
    _expiry?.call();
    final now = parent.now();
    _past.removeWhere((_, v) => now >= v.end);
    if (_listing != null && now >= _listing!.end) _listing = null;
    final dates = [
      if (_listing != null) _listing!.end,
      for (final v in _past.values) v.end,
    ];
    if (!closed && dates.isNotEmpty)
      _expiry = parent.schedule(
        dates.reduce((a, b) => a < b ? a : b) - now,
        _expire,
      );
  }

  Future<_Map> call(
    String name,
    _Map a,
    void Function(void Function()) guard, [
    WorkCancellation? signal,
  ]) async {
    signal?.check();
    void bind(_Exchange x) {
      signal?.listen(() {
        final work = child._work;
        if (identical(_active, x) &&
            work != null &&
            !work.sent &&
            !work.confirmed)
          work.stop('CANCELLED');
      });
    }

    if (closed) throw _staleAction;
    _expire();
    final id = a['actionId'];
    if (id != null) {
      final prior = _past[id];
      if (prior != null) {
        prior.guard();
        guard(prior.guard);
        if (name == 'sftp.chunk') throw _staleAction;
        return prior.value;
      }
      final x = _active;
      if (x == null || x.id != id) throw _staleAction;
      x.guard();
      guard(x.guard);
      if (name == 'sftp.status') return x.status;
      if (name == 'sftp.cancel') {
        child.cancel();
        return x.completed.future;
      }
      if (name == 'sftp.confirm' && x.phase != 'approval') return x.status;
      if (name == 'sftp.finish' && x.phase == 'running') return x.status;
      if (x.incoming == null) throw _occupied;
      if (name == 'sftp.confirm') {
        bind(x);
        return x.send(a);
      }
      if (x.phase != 'transfer') throw _staleAction;
      if (name == 'sftp.finish') {
        if (x.offset != x.size || x.kind != 'upload' && !x.eof)
          throw _staleAction;
        bind(x);
        return x.send(a);
      }
      if (mapEquals(a, x.previous)) return x.response!;
      if (a['offset'] != x.offset) throw _staleAction;
      if (x.kind == 'upload') {
        final data = a['bytesBase64'];
        if (data is! String) throw _staleAction;
        try {
          final bytes = base64Decode(data);
          try {
            if (bytes.isEmpty ||
                bytes.length > fileChunkLimit ||
                base64Encode(bytes) != data ||
                bytes.length + x.offset > x.size)
              throw _staleAction;
          } finally {
            bytes.fillRange(0, bytes.length, 0);
          }
        } on FormatException {
          throw _staleAction;
        }
      } else {
        if (a['count'] == null) throw _staleAction;
        if (x.eof)
          return {'nextOffset': x.offset, 'bytesBase64': '', 'eof': true};
      }
      bind(x);
      final result = await x.send(a);
      if (!result.containsKey('nextOffset'))
        throw FileIssue(result['issue'] ?? 'CONFLICT');
      if (identical(_active, x)) {
        x.previous = a;
        x.response = result;
      }
      return result;
    }
    final listing = _listing;
    if (a['snapshotId'] != null || a['cursor'] != null) {
      if (listing == null ||
          listing.session.profile.profileId != a['profileId'] ||
          listing.session.sessionId != a['sessionId'])
        throw _staleAction;
      listing.session.check();
      if (a['cursor'] != null) {
        guard(listing.session.check);
        return listing.page(
          listing.cursors[a['cursor']] ?? (throw _staleAction),
          parent.newId,
        );
      }
      if (listing.snapshot != a['snapshotId']) throw _staleAction;
    }
    if (_binding || parent.busy || _active != null) throw _occupied;
    _binding = true;
    try {
      final target = await profile(a['profileId']);
      final session = child.sources.bind(target);
      if (session.sessionId != a['sessionId']) throw _staleAction;
      ConfigLink? link;
      if (a['softwareId'] != null) {
        final card = await child.sources.getCard(a['softwareId']);
        if (card == null || card.revision != a['revision']) throw _staleAction;
        link = ConfigLink(card, a['path']);
      }
      if (a['snapshotId'] != null) {
        listing!.session.check();
        if (parent.now() >= listing.end) throw _staleAction;
      }
      session.check(link);
      if (parent._admission() != null || closed) throw _occupied;
      final entry = a['entryId'] == null ? null : listing!.find(a['entryId']);
      final kind = a['mode'] ?? a['kind'] ?? 'list';
      final path = entry?.path ?? a['path'] ?? listing?.folder.path ?? '/';
      signal?.check();
      final x = _active = _Exchange(parent.newId(), session, link, kind, path);
      guard(x.guard);
      parent._agent = child;
      child._session = session;
      child._config = link;
      child._directory = listing?.folder;
      child._stale = false;
      child._remotePrompt = (prompt) async {
        final name = a['name'] as String? ?? '';
        if (!prompt.accepts(name)) throw const FileIssue('INVALID_PATH');
        final dest = name.isEmpty
            ? null
            : childPath(listing!.folder.path, name);
        await x.pause('approval', {
          'phase': 'approval',
          'kind': kind,
          'actionId': x.id,
          'path': prompt.path,
          if (dest != null) 'target': dest,
          'warnings': [
            kind == 'remove' ? 'PERMANENT' : 'NO_OVERWRITE',
            'EXTERNAL_CHANGE_POSSIBLE',
          ],
        });
        return name;
      };
      parent._changed();
      unawaited(_execute(x, a, entry));
      bind(x);
      final result = await x.outgoing.future;
      if (result['phase'] == 'done' || result['phase'] == 'retiring')
        throw FileIssue(result['issue'] ?? 'CONFLICT');
      return result;
    } finally {
      _binding = false;
    }
  }

  Future<void> _execute(_Exchange x, _Map a, FileEntry? entry) async {
    FileDirectory? folder;
    FileResult result;
    try {
      result = await switch (x.kind) {
        'mkdir' => child.mkdir(),
        'remove' => child.remove(entry!),
        'rename' => child.rename(entry!),
        'upload' => _upload(x, a),
        'list' => child._run(FileAction.list, (w) async {
          final client = await w.connect();
          w.check();
          folder = await readDirectory(client, a['path']);
        }),
        _ => _read(x, entry, (d) => folder = d),
      };
    } catch (error) {
      result = FileResult(
        FileAction.list,
        FileOutcome.failed,
        issue: fileIssue(error),
      );
    }
    final terminal = <String, dynamic>{
      'phase': child.busy ? 'retiring' : 'done',
      'actionId': x.id,
      'bytes': x.offset,
      'size': x.size,
      'outcome': result.outcome.name,
      'issue': result.issue,
      'partial': result.partial,
      'temporaryPath': result.temporaryPath,
      'refreshFailed': result.refreshFailed,
    };
    _Map reply = terminal;
    if (!closed) {
      if (folder != null && result.outcome == FileOutcome.ok) {
        final listing = _listing = _Listing(
          x.session,
          folder!,
          parent.now() + const Duration(minutes: 10),
          parent.newId,
        );
        try {
          reply = listing.page(0, parent.newId);
        } on FileIssue catch (e) {
          terminal['issue'] = e.code;
          _listing = null;
        }
      } else if (x.kind != 'list') {
        if (!{'preview', 'download'}.contains(x.kind)) _listing = null;
        if (_past.length >= 32) _past.remove(_past.keys.first);
        _past[x.id] = (
          end: parent.now() + const Duration(minutes: 10),
          value: terminal,
          guard: x.guard,
        );
      }
      _expire();
    }
    _active = null;
    child._remotePrompt = null;
    x.finish(reply);
    if (child._work case final w?) await w.released.future;
    terminal['phase'] = 'done';
    child._session = null;
    child._config = null;
    child._directory = null;
    child._result = null;
    if (identical(parent._agent, child)) {
      parent._agent = null;
      parent._changed();
    }
  }

  Future<FileResult> _upload(_Exchange x, _Map a) => child._run(
    FileAction.upload,
    (w) async {
      final folder = child._require();
      final target = childPath(folder.path, a['name']);
      final temp = childPath(folder.path, '.sd-${parent.newId()}');
      if (temp == target) throw _staleAction;
      w.total = x.size = a['size'];
      w._beginDialog(FilePhase.confirm);
      try {
        await x.pause('approval', {
          'phase': 'approval',
          'mode': 'upload',
          'actionId': x.id,
          'path': target,
          'size': x.size,
          'warnings': ['NO_OVERWRITE', 'EXTERNAL_CHANGE_POSSIBLE'],
        });
        w.check();
      } finally {
        w._endDialog();
      }
      w.start(transmitting: true);
      var first = true;
      await child._streamUpload(w, folder, target, temp, x.size, (count) async {
        x.offset = w.bytes;
        final request = await x.pause(
          'transfer',
          first
              ? {
                  'phase': 'transfer',
                  'actionId': x.id,
                  'size': x.size,
                  'bytes': 0,
                }
              : {'nextOffset': x.offset},
        );
        w.check();
        first = false;
        return request['bytesBase64'] == null
            ? null
            : base64Decode(request['bytesBase64']);
      }, () async {});
    },
  );

  Future<FileResult> _read(
    _Exchange x,
    FileEntry? entry,
    void Function(FileDirectory) directory,
  ) => child._run(
    x.kind == 'preview' ? FileAction.preview : FileAction.download,
    (w) async {
      final client = await w.connect();
      w.check();
      final attrs = await inspectPath(client, x.path, expected: entry?.attrs);
      if (attrs.isDirectory) {
        directory(await readDirectory(client, x.path, expected: attrs));
        return;
      }
      final preview = x.kind == 'preview';
      Uint8List? text;
      var bom = false;
      if (preview) {
        final view = await readPreview(client, x.path, attrs);
        if (view.text == null)
          throw FileIssue(view.reason ?? 'UNSUPPORTED_TEXT');
        bom = view.bom;
        text = utf8.encode(view.text!);
        await w.disconnect();
      }
      try {
        final size = x.size =
            text?.length ??
            attrs.size ??
            (throw const FileIssue('UNSUPPORTED'));
        _size(size);
        w.total = size;
        w.start(transmitting: true);
        if (preview) w._deadline = child.now() + const Duration(minutes: 10);
        var req = await x.pause('transfer', {
          'phase': 'transfer',
          'actionId': x.id,
          'path': x.path,
          'mode': x.kind,
          'size': size,
          if (preview) 'bom': bom,
        });
        w.check();
        String last = '';
        Future<void> consume(Uint8List bytes) async {
          var start = 0;
          while (start < bytes.length) {
            w.check();
            final n = min(req['count'] as int, bytes.length - start);
            last = base64Encode(Uint8List.sublistView(bytes, start, start + n));
            w.progress(n);
            start += n;
            if (w.bytes == size) break;
            x.offset = w.bytes;
            req = await x.pause('transfer', {
              'bytesBase64': last,
              'nextOffset': x.offset,
              'eof': false,
            });
            w.check();
          }
        }

        if (text != null) {
          await consume(text);
        } else {
          await readFileBytes(client, x.path, attrs, consume);
          await w.disconnect();
        }
        w.check();
        x.offset = size;
        x.eof = true;
        await x.pause('transfer', {
          'bytesBase64': last,
          'nextOffset': size,
          'eof': true,
        });
        w.check();
        w.confirmed = true;
      } finally {
        text?.fillRange(0, text.length, 0);
      }
    },
  );
}
