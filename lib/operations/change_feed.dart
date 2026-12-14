import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../runtime/owned_work.dart';
import 'models.dart';
import 'operation_output.dart';
import 'operation_store.dart';

typedef FleetRow = Map<String, Object?>;
typedef _Snapshot = ({
  int at,
  Duration expires,
  String client,
  Uint8List bytes,
});
const historyGap = OperationException('HISTORY_GAP');

/// Positions advance on commits even for fields hidden by a selection. Retain
/// the projections at issued revisions, so intermediate writes coalesce.
final class ChangeFeed {
  ChangeFeed(
    this.store,
    String epoch,
    this.now,
    this.schedule,
    Iterable<Stream<void>> sources,
  ) : cursors = OperationCursors(store, epoch) {
    for (final source in sources) {
      _subscriptions.add(source.listen((_) => changed()));
    }
  }
  final OperationStore store;
  final Duration Function() now;
  final ScheduleOwnedDeadline schedule;
  final OperationCursors cursors;
  final _subscriptions = <StreamSubscription<void>>[];
  final _history = LinkedHashMap<String, _Snapshot>();
  final _pending = <Completer<void>, String>{};
  int _size = 0, _position = 0;
  int get position => _position;
  int get waiters => _pending.length;
  bool _closed = false;
  static const maxBytes = 16 * 1024 * 1024, maxEvents = 4096;
  void Function()? _expiry;
  void _drop(String key) {
    final bytes = _history.remove(key)!.bytes;
    _size -= bytes.length + key.length;
    bytes.fillRange(0, bytes.length, 0);
  }

  void _trim() {
    while (_history.isNotEmpty) {
      final first = _history.values.first;
      if (first.expires > now() &&
          _position - first.at <= maxEvents &&
          _history.length <= maxEvents &&
          _size <= maxBytes)
        break;
      _drop(_history.keys.first);
    }
    _expiry?.call();
    _expiry = _history.isEmpty
        ? null
        : schedule(_history.values.first.expires - now(), _trim);
  }

  void changed() {
    if (_closed) return;
    _position++;
    _trim();
    for (final c in _pending.keys.toList()) {
      if (!c.isCompleted) c.complete();
    }
  }

  void invalidate(String client) {
    for (final key
        in _history.keys.where((k) => _history[k]!.client == client).toList()) {
      _drop(key);
    }
    _trim();
    for (final entry in _pending.entries.toList()) {
      if (entry.value == client && !entry.key.isCompleted) entry.key.complete();
    }
  }

  Future<void> wait(
    String client,
    int after,
    Duration timeout,
    WorkCancellation signal,
  ) async {
    if (_closed ||
        _position != after ||
        signal.isCancelled ||
        timeout <= Duration.zero)
      return;
    final done = Completer<void>();
    void wake() {
      if (!done.isCompleted) done.complete();
    }

    _pending[done] = client;
    final unlisten = signal.listen(wake);
    final cancel = schedule(timeout, wake);
    try {
      await done.future;
    } finally {
      cancel();
      unlisten();
      _pending.remove(done);
    }
  }

  // Keep field comparisons bounded even for 32 KiB software instructions.
  // Never place a row, query or identifier in a cursor.
  String _key(FleetRow row) =>
      "${row['profileId']}/${row.containsKey('cardId') ? row['cardId'] ?? 'os' : 'host'}";
  Map<String, String> _fields(FleetRow row) => {
    for (final e in row.entries)
      if (e.key != 'profileId' && e.key != 'cardId')
        e.key: store.digest('fleet.field', {'value': e.value}),
  };
  Map<String, Object?> _selection(FleetRow view) => {
    'type': 'fleet.revision',
    ...view,
  };
  String revision(GrantKey grant, FleetRow view, {String? fingerprint}) =>
      cursors.encode(grant, _selection(view), [_position, fingerprint]);
  String publish(
    GrantKey grant,
    FleetRow view,
    List<FleetRow> rows, {
    String? revisionToken,
  }) {
    if (_closed) throw const OperationException('SHUTTING_DOWN');
    final selection = _selection(view);
    final token = revisionToken ?? revision(grant, view);
    if (cursors.decode(token, grant, selection).first != _position)
      throw historyGap;
    if (!_history.containsKey(token)) {
      final bytes = utf8.encode(
        jsonEncode({for (final row in rows) _key(row): _fields(row)}),
      );
      if (bytes.length + token.length > maxBytes)
        throw const OperationException('RESOURCE_EXHAUSTED');
      _history[token] = (
        at: _position,
        expires: now() + const Duration(minutes: 10),
        client: grant.$1,
        bytes: bytes,
      );
      _size += bytes.length + token.length;
      _trim();
    }
    return token;
  }

  List<FleetRow> diff(
    GrantKey grant,
    FleetRow view,
    String token,
    List<FleetRow> rows,
  ) {
    final pos = cursors.decode(token, grant, _selection(view));
    _trim();
    final base = _history[token];
    if (base == null || base.at != pos.first) throw historyGap;
    final old = jsonDecode(utf8.decode(base.bytes)) as Map;
    final changed = <FleetRow>[];
    for (final row in rows) {
      final fields = old.remove(_key(row)) as Map?;
      if (fields == null ||
          fields.containsKey('error') != row.containsKey('error')) {
        changed.add(full(row, view));
        continue;
      }
      final delta = <String, Object?>{};
      for (final e in _fields(row).entries) {
        if (fields.remove(e.key) != e.value) delta[e.key] = row[e.key];
      }
      for (final key in fields.keys) {
        delta[key as String] = null;
      }
      if (delta.isNotEmpty)
        changed.add({
          'profileId': row['profileId'],
          if (row.containsKey('cardId')) 'cardId': row['cardId'],
          ...delta,
        });
    }
    for (final key in old.keys.cast<String>()) {
      final parts = key.split('/');
      changed.add({
        'profileId': parts.first,
        if (parts.last != 'host')
          'cardId': parts.last == 'os' ? null : parts.last,
        'deleted': true,
      });
    }
    return changed;
  }

  FleetRow full(FleetRow row, FleetRow view) => view['compact'] != true
      ? row
      : {
          for (final e in row.entries)
            if (e.value != null || e.key == 'cardId') e.key: e.value,
        };
  Future<void> dispose() async {
    if (_closed) return;
    _closed = true;
    _expiry?.call();
    for (final key in _history.keys.toList()) {
      _drop(key);
    }
    for (final c in _pending.keys.toList()) {
      if (!c.isCompleted) c.complete();
    }
    for (final s in _subscriptions) {
      await s.cancel();
    }
  }
}
