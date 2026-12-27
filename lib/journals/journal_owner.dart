import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../runtime/background_timing.dart';
import '../domain/models.dart';
import '../runtime/capability.dart';
import '../runtime/owned_work.dart';
import '../runtime/update_activity.dart';
import '../storage/domain_repository.dart';
import '../storage/payload_blocks.dart';
import '../storage/records.dart';
import 'journal_models.dart';
import 'journal_port.dart';
import 'journal_protocol.dart';
part 'journal_batch.dart';

/// Sole journal scheduler/storage owner. UI receives detached local projections.
final class JournalsOwner implements Listenable, RuntimeCapability {
  JournalsOwner({
    required this.repository,
    required this.actor,
    required this.connections,
    required this.newId,
    required this.utcNow,
    this.updateActivity,
    Duration Function()? monotonicNow,
    ScheduleOwnedDeadline? schedule,
  }) : _monotonic = monotonicNow,
       _schedule = schedule ?? _timer;
  final DomainRepository repository;
  final UiActor actor;
  final JournalConnectionPort connections;
  final String Function() newId;
  final int Function() utcNow;
  final UpdateActivity? updateActivity;
  final Duration Function()? _monotonic;
  final ScheduleOwnedDeadline _schedule;
  final _clock = Stopwatch()..start(), _notifier = _JournalNotifier();
  final _status = <String, JournalStatus>{}, _epoch = <String, int>{};
  final _jobs = <String, (_JournalWork, String)>{};
  final _discovery = <String, _JournalWork>{};
  final _sessions = <String, String>{};
  final _due = <String, Duration>{}, _discoveryDue = <String, Duration>{};
  final _resetCursor = <String>{};
  final _pending = <Future<void>>{};
  final _services = <String, List<String>>{},
      _serviceStates = <String, JournalStatus>{};
  final _serviceRevisions = <String, int>{};
  Map<String, List<String>> get services => _currentDiscovery(_services);
  Map<String, JournalStatus> get serviceStates =>
      _currentDiscovery(_serviceStates);
  Map<String, T> _currentDiscovery<T>(Map<String, T> projection) {
    try {
      return repository.read(
        (r) => Map<String, T>.unmodifiable({
          for (final entry in projection.entries)
            if (r.profile(entry.key) != null &&
                r.profile(entry.key)?.connectionRevision ==
                    _serviceRevisions[entry.key])
              entry.key: entry.value,
        }),
      );
    } catch (_) {
      error = JournalStatus.storageError;
      return {};
    }
  }

  StreamSubscription<void>? _subscription;
  void Function()? _cancelTick;
  void Function()? _cancelExpiry;
  Future<void>? _refresh, _disposal;
  int _highWater = 0, _round = 0;
  Duration _highWaterMono = Duration.zero;
  String? _retrySource;
  bool _started = false, _stopped = false, _disposed = false;
  JournalStatus? error;
  int get retainedSourceStates => {
    ..._status.keys,
    ..._epoch.keys,
    ..._sessions.keys,
    ..._due.keys,
    ..._resetCursor,
  }.length;
  @override
  String get id => 'journals';
  Duration get _now => _monotonic?.call() ?? _clock.elapsed;
  int get now {
    final mono = _now, elapsed = (mono - _highWaterMono).inMilliseconds;
    final floor = _highWater + (elapsed > 0 ? elapsed : 0);
    final current = utcNow();
    if (current > floor) {
      _highWater = current;
      _highWaterMono = mono;
      return current;
    }
    return floor;
  }

  void _observeUtc(int value) {
    final elapsed = (_now - _highWaterMono).inMilliseconds;
    if (value > _highWater + (elapsed > 0 ? elapsed : 0)) {
      _highWater = value;
      _highWaterMono = _now;
    }
  }

  static void Function() _timer(Duration d, void Function() f) {
    final t = Timer(d, f);
    return t.cancel;
  }

  @override
  void addListener(VoidCallback f) => _notifier.addListener(f);
  @override
  void removeListener(VoidCallback f) => _notifier.removeListener(f);
  void _notify() {
    if (!_disposed) _notifier.changed();
  }

  void _track(Future<void> work) {
    _pending.add(work);
    work
        .then(
          (_) => _pending.remove(work),
          onError: (Object _, StackTrace __) => _pending.remove(work),
        )
        .ignore();
  }

  Future<void> start() async {
    if (_started || _stopped) return;
    _started = true;
    _subscription = connections.changes.listen((_) {
      if (_stopped) return;
      try {
        for (final pair in List.of(_jobs.entries)) {
          final source = _source(pair.key);
          final c = source == null ? null : _connection(source.profileId);
          if (source == null ||
              c?.sessionId != pair.value.$2 ||
              c?.state != ConnectionState.connected)
            _invalidate(pair.key);
        }
      } catch (_) {
        error = JournalStatus.storageError;
      }
      _notify();
    });
    await _prune();
    _arm();
  }

  void _arm() {
    if (_stopped || _cancelTick != null) return;
    _cancelTick = _schedule(const Duration(seconds: 5), () {
      _cancelTick = null;
      unawaited(reconcile());
      _arm();
    });
  }

  /// Notify at the nearest expiry outside the retained tail or file fragment.
  /// UI reads filter before asynchronous physical pruning completes.
  void _armExpiry() {
    _cancelExpiry?.call();
    _cancelExpiry = null;
    if (_stopped) return;
    try {
      final at = now;
      int? nearest;
      for (final entry in _cache.values) {
        final expiry = entry.expiry;
        if (expiry != null && (nearest == null || expiry < nearest))
          nearest = expiry;
      }
      if (nearest == null) return;
      _cancelExpiry = _schedule(
        Duration(milliseconds: nearest > at ? nearest - at : 1),
        () {
          _cancelExpiry = null;
          if (_stopped) return;
          _notify();
          final work = _prune().then((_) => _notify());
          _track(work);
        },
      );
    } catch (_) {
      error = JournalStatus.storageError;
    }
  }

  JournalSource? _source(String id) => repository.read(
    (r) => r is BlockRecords
        ? (r as BlockRecords).journalHeader(id)
        : r.journalSource(id),
  );

  /// Read current headers once without hydrating payload blocks on UI rebuilds.
  List<({JournalSource source, List<JournalEntry> entries, bool incomplete})>
  overview() {
    if (_stopped) return [];
    try {
      final sources = repository.read(
        (r) => [
          for (final s in _headers(r))
            if (r.profile(s.profileId)?.connectionRevision ==
                s.connectionRevision)
              s,
        ],
      );
      return sources.map((s) {
        final payload = _cached(s)?.payload;
        final state = status(s);
        return (
          source: s,
          entries: payload == null
              ? const <JournalEntry>[]
              : UnmodifiableListView(payload.entries),
          incomplete:
              payload == null ||
              payload.partial ||
              (state != JournalStatus.ready && state != JournalStatus.empty),
        );
      }).toList();
    } catch (_) {
      error = JournalStatus.storageError;
      return [];
    }
  }

  List<JournalSource> sources(String profileId) {
    try {
      return repository.read((r) {
        final revision = r.profile(profileId)?.connectionRevision;
        return _headers(r)
            .where(
              (s) =>
                  s.profileId == profileId && s.connectionRevision == revision,
            )
            .toList();
      });
    } catch (_) {
      error = JournalStatus.storageError;
      return [];
    }
  }

  // Only ids and sequence numbers are retained. The text always comes from
  // the current 005 retention window.
  final _orders = <String, _ArrivalOrder>{};
  JournalWindow window(String id) {
    _ensureOpen();
    final p = payload(id);
    final rows = retainedJournalEntries(p.entries, now).reversed.toList();
    final order = _orders.putIfAbsent(id, _ArrivalOrder.new);
    order.sync(rows);
    final items = [
      for (final entry in rows) (sequence: order.ids[entry.id]!, entry: entry),
    ]..sort((a, b) => a.sequence.compareTo(b.sequence));
    return (items: items, next: order.next, partial: p.partial);
  }

  JournalPayload payload(String id) {
    final source = _source(id);
    if (source == null) return JournalPayload();
    final cached = _cached(source);
    if (cached != null)
      return JournalPayload(
        checkpoint: Map.of(cached.payload.checkpoint),
        entries: List.of(cached.payload.entries),
        partial: cached.payload.partial,
      );
    final p = JournalPayload.decode(
      repository.read((r) => r.journalSource(id)!.payload),
    );
    for (final e in p.entries) {
      _observeUtc(e.receivedAt);
    }
    return p;
  }

  List<JournalEntry> entries(String id) {
    try {
      final source = _source(id);
      if (source == null) return [];
      final cached = _cached(source);
      if (cached != null && (cached.expiry == null || cached.expiry! > now))
        return List.unmodifiable(cached.payload.entries);
      final p = payload(id), at = now;
      return retainedJournalEntries(p.entries, at);
    } catch (_) {
      _status[id] = JournalStatus.storageError;
      return [];
    }
  }

  ConnectionView _connection(String id) {
    try {
      return connections.connection(id);
    } catch (_) {
      return const ConnectionView(state: ConnectionState.disconnected);
    }
  }

  JournalStatus status(JournalSource source) {
    if (error == JournalStatus.storageError) return error!;
    if (!source.enabled || _stopped) return JournalStatus.paused;
    if (_connection(source.profileId).state != ConnectionState.connected)
      return JournalStatus.disconnected;
    if (!_jobs.containsKey(source.sourceId) &&
        _now >= (_due[source.sourceId] ?? Duration.zero))
      return JournalStatus.waiting;
    return _status[source.sourceId] ?? JournalStatus.waiting;
  }

  void _ensureOpen() {
    if (_stopped) throw StateError('Сбор журналов завершён');
  }

  Future<String> add(
    String profileId,
    JournalKind kind,
    String target,
    String name,
  ) => _mutation(() => _add(profileId, kind, target, name));

  Future<String> ensureService(
    String profileId,
    String unit, {
    required int connectionRevision,
  }) => _mutation(
    () => _add(
      profileId,
      JournalKind.journal,
      unit,
      String.fromCharCodes(unit.runes.take(80)),
      expectedRevision: connectionRevision,
      reuse: true,
    ),
  );

  Future<T> _mutation<T>(Future<T> Function() action) async {
    final pending = updateActivity?.pendingAdmission;
    if (pending != null && !await pending) {
      throw const OperationFailure(FailureCode.shuttingDown);
    }
    final release = updateActivity?.begin(UpdateBlocker.data);
    try {
      return await action();
    } finally {
      release?.call();
    }
  }

  Future<String> _add(
    String profileId,
    JournalKind kind,
    String target,
    String name, {
    int? expectedRevision,
    bool reuse = false,
  }) async {
    _ensureOpen();
    validateJournalTarget(kind, target);
    final label = validateJournalName(name);
    late String id;
    await repository.write((r) {
      _ensureOpen();
      final profile = r.profile(profileId);
      if (profile == null) throw StateError('Сервер больше не существует');
      if (expectedRevision != null &&
          profile.connectionRevision != expectedRevision) {
        throw StateError('Контекст сервера изменился');
      }
      final all = _headers(r);
      if (reuse) {
        for (final source in all) {
          if (source.profileId == profileId &&
              source.kind == kind.name &&
              source.target == target) {
            id = source.sourceId;
            return;
          }
        }
      }
      if (all.length >= 1024 ||
          all.where((s) => s.profileId == profileId).length >= 16)
        throw StateError('Достигнут предел источников журналов');
      if (all.any(
        (s) =>
            s.profileId == profileId &&
            s.kind == kind.name &&
            s.target == target,
      ))
        throw ArgumentError('Источник уже добавлен');
      id = newId();
      r.putJournalSource(
        JournalSource()
          ..sourceId = id
          ..profileId = profileId
          ..connectionRevision = profile.connectionRevision
          ..kind = kind.name
          ..target = target
          ..name = label,
      );
    });
    _notify();
    return id;
  }

  void _invalidate(String id) {
    _epoch[id] = (_epoch[id] ?? 0) + 1;
    final work = _jobs[id]?.$1;
    if (work != null) _status[id] = JournalStatus.waiting;
    work?.cancellation.cancel();
    work?.job.cancel();
  }

  void _forget(String id) {
    if (_retrySource == id) _retrySource = null;
    _cache.remove(id);
    _orders.remove(id);
    _status.remove(id);
    _epoch.remove(id);
    _sessions.remove(id);
    _due.remove(id);
    _resetCursor.remove(id);
  }

  Future<void> _change(
    String id,
    void Function(JournalSource) effect, {
    bool remove = false,
    bool resetSession = false,
  }) async {
    _ensureOpen();
    _invalidate(id);
    await repository.write((r) {
      _ensureOpen();
      final source = r.journalSource(id);
      if (source == null) throw StateError('Источник больше не существует');
      if (remove) {
        r.deleteJournalSource(id);
      } else {
        JournalPayload.decode(
          source.payload,
        ); // Never convert damaged inline data.
        effect(source);
        r.putJournalSource(source);
      }
    });
    if (resetSession || remove) {
      _sessions.remove(id);
      _resetCursor.remove(id);
    }
    if (remove) {
      _forget(id);
    }
    _armExpiry();
    _notify();
  }

  Future<void> rename(String id, String name) {
    final label = validateJournalName(name);
    return _mutation(() => _change(id, (s) => s.name = label));
  }

  Future<void> setEnabled(String id, bool enabled) => _mutation(
    () => _change(id, (s) => s.enabled = enabled, resetSession: true),
  );
  Future<void> deleteSource(String id) =>
      _mutation(() => _change(id, (_) {}, remove: true));
  Future<void> retry(String id) => _mutation(() async {
    _ensureOpen(); // cooldown also applies to manual retry
    if (_source(id) == null) throw StateError('Источник больше не существует');
    _retrySource = id;
    await reconcile();
  });

  Future<void> discover(String profileId) =>
      _mutation(() => _discover(profileId));

  Future<void> _discover(String profileId) async {
    _ensureOpen();
    if (_discovery.containsKey(profileId) ||
        _jobs.values.any(
          (w) => _source(w.$1.sourceId)?.profileId == profileId,
        ) ||
        _now < (_discoveryDue[profileId] ?? Duration.zero))
      return;
    final profile = repository.read((r) => r.profile(profileId)),
        c = _connection(profileId);
    if (profile != null) {
      if (_serviceRevisions[profileId] != profile.connectionRevision) {
        _services.remove(profileId);
        _serviceStates.remove(profileId);
      }
      _serviceRevisions[profileId] = profile.connectionRevision;
    }
    if (profile == null ||
        c.state != ConnectionState.connected ||
        c.sessionId == null) {
      _serviceStates[profileId] = JournalStatus.disconnected;
      _notify();
      return;
    }
    _discoveryDue[profileId] = _now + const Duration(seconds: 5);
    _serviceStates[profileId] = JournalStatus.loading;
    _notify();
    final cancellation = WorkCancellation();
    final job = connections.beginJournal(
      actor,
      profileId,
      c.sessionId!,
      expectedConnectionRevision: profile.connectionRevision,
      request: const JournalRequest.discover(),
      cancellation: cancellation,
    );
    final work = _JournalWork('', job, cancellation);
    _discovery[profileId] = work;
    Future<void> run() async {
      try {
        final reply = await job.result;
        if (_stopped ||
            cancellation.isCancelled ||
            _connection(profileId).sessionId != c.sessionId ||
            repository.read((r) => r.profile(profileId)?.connectionRevision) !=
                profile.connectionRevision)
          return;
        if (reply.failure == null)
          _services[profileId] = List.unmodifiable(reply.units);
        _serviceStates[profileId] =
            reply.failure ??
            (reply.partial
                ? JournalStatus.partial
                : reply.units.isEmpty
                ? JournalStatus.empty
                : JournalStatus.ready);
      } catch (_) {
        if (!_stopped) _serviceStates[profileId] = JournalStatus.unavailable;
      } finally {
        _discovery.remove(profileId);
        _notify();
      }
    }

    final future = run();
    _track(future);
    await future;
  }

  Future<void> reconcile() {
    if (!_started || _stopped) return Future.value();
    if (_refresh != null) return _refresh!;
    final work = _reconcile()
        .catchError((Object _) {
          error = JournalStatus.storageError;
          _notify();
        })
        .whenComplete(() => _refresh = null);
    _refresh = work;
    _track(work);
    return work;
  }

  Future<void> _reconcile() async {
    await _prune();
    if (_stopped) return;
    final all = repository.read(_headers);
    if (all.isEmpty) return;
    final busyProfiles = <String>{..._discovery.keys};
    for (final work in _jobs.values) {
      final s = _source(work.$1.sourceId);
      if (s != null) busyProfiles.add(s.profileId);
    }
    final ordered = [
      ...all.skip(_round % all.length),
      ...all.take(_round % all.length),
    ];
    final retry = _retrySource;
    if (retry != null) {
      final i = ordered.indexWhere((s) => s.sourceId == retry);
      if (i > 0) ordered.insert(0, ordered.removeAt(i));
    }
    _round = (_round + 1) % all.length;
    final started = <Future<void>>[];
    for (final source in ordered) {
      if (_stopped || _jobs.length + _discovery.length >= 4) break;
      if (!source.enabled ||
          _jobs.containsKey(source.sourceId) ||
          busyProfiles.contains(source.profileId) ||
          _now < (_due[source.sourceId] ?? Duration.zero))
        continue;
      final c = _connection(source.profileId);
      if (c.state != ConnectionState.connected || c.sessionId == null) continue;
      busyProfiles.add(source.profileId);
      if (_retrySource == source.sourceId) _retrySource = null;
      started.add(_collect(source, c.sessionId!));
    }
    await Future.wait(started);
    _notify();
  }

  Future<void> _collect(JournalSource source, String session) async {
    final id = source.sourceId, epoch = _epoch[source.sourceId] ?? 0;
    _due[id] = _now + const Duration(seconds: 5);
    _status[id] = JournalStatus.loading;
    _notify();
    try {
      final payload = _cached(source)?.payload ?? this.payload(id),
          fresh = !_sessions.containsKey(id);
      final isFile = source.kind == 'file';
      var request = isFile
          ? JournalRequest.file(
              source.target,
              identity: fresh
                  ? null
                  : payload.checkpoint['identity'] as String?,
              offset: fresh ? 0 : payload.checkpoint['offset'] as int? ?? 0,
            )
          : JournalRequest.journal(
              source.target,
              cursor: _resetCursor.contains(id)
                  ? null
                  : payload.checkpoint['cursor'] as String?,
            );
      final cancellation = WorkCancellation();
      bool current() =>
          !_stopped &&
          !cancellation.isCancelled &&
          (_epoch[id] ?? 0) == epoch &&
          _connection(source.profileId).state == ConnectionState.connected &&
          _connection(source.profileId).sessionId == session;
      // A burst shares one storage transaction, but each SSH page goes
      // through normal admission and queues behind waiting monitoring work.
      final started = _now;
      final pages = <(JournalReply, int)>[];
      final cursors = <String>{if (request.cursor != null) request.cursor!};
      JournalStatus? failure;
      while (current()) {
        final job = connections.beginJournal(
          actor,
          source.profileId,
          session,
          expectedConnectionRevision: source.connectionRevision,
          request: request,
          cancellation: cancellation,
        );
        final work = _JournalWork(id, job, cancellation);
        _jobs[id] = (work, session);
        final page = await timeBackground('journals.ssh', () => job.result);
        if (!current()) return;
        if (page.failure != null) {
          failure = page.failure;
          // The gate can revoke access while the SSH socket still looks live.
          if (failure == JournalStatus.disconnected ||
              failure == JournalStatus.paused) {
            _status[id] = failure!;
            return;
          }
          // Only a rejection of the durable cursor warrants a reset.
          if (pages.isEmpty && page.cursorRejected) _resetCursor.add(id);
          break;
        }
        if (!isFile &&
            page.hasMore &&
            (page.cursor == null ||
                page.events.isEmpty ||
                !cursors.add(page.cursor!))) {
          failure = JournalStatus.invalidResponse;
          break;
        }
        pages.add((page, now));
        if (isFile ||
            !page.hasMore ||
            pages.length >= 4 ||
            _now - started >= const Duration(seconds: 5))
          break;
        request = JournalRequest.journal(source.target, cursor: page.cursor);
      }
      if (!current()) return;
      if (pages.isEmpty) {
        _status[id] = failure ?? JournalStatus.invalidResponse;
        return;
      }
      final batch = (
        id: id,
        fresh: fresh,
        reset: _resetCursor.contains(id),
        isFile: isFile,
        pages: pages,
      );
      final committed = await _update(
        batch: batch,
        expected: source,
        current: current,
      );
      if (!current() || !committed) return;
      final updated = _cache[id]!.payload;
      _sessions[id] = session;
      _resetCursor.remove(id);
      if (failure != null) {
        _status[id] = failure;
        return;
      }
      _status[id] = updated.partial
          ? JournalStatus.partial
          : updated.entries.isEmpty
          ? JournalStatus.empty
          : JournalStatus.ready;
    } catch (_) {
      if (!_stopped) _status[id] = JournalStatus.storageError;
    } finally {
      _jobs.remove(id);
      if (_status[id] == JournalStatus.loading)
        _status[id] = JournalStatus.waiting;
      try {
        if (_source(id) == null) _forget(id);
      } catch (_) {}
      _armExpiry();
      _notify();
    }
  }

  final _cache = <String, _Cached>{};
  _Cached? _cached(JournalSource source) {
    final item = _cache[source.sourceId];
    return item?.header == source.payload &&
            item?.revision == source.connectionRevision
        ? item
        : null;
  }

  static List<JournalSource> _headers(DomainRead r) => r is BlockRecords
      ? (r as BlockRecords).journalHeaders()
      : r.journalSources();

  void _cleanup(DomainRead r, List<JournalSource> sources) {
    final ids = sources
        .where((s) => r.profile(s.profileId) != null)
        .map((s) => s.sourceId)
        .toSet();
    for (final id in {
      ..._status.keys,
      ..._epoch.keys,
      ..._sessions.keys,
      ..._due.keys,
      ..._resetCursor,
    }) {
      if (!ids.contains(id)) {
        _invalidate(id);
        _forget(id);
      }
    }
    for (final id in {
      ..._services.keys,
      ..._serviceStates.keys,
      ..._discoveryDue.keys,
      ..._serviceRevisions.keys,
    }) {
      if (r.profile(id) == null ||
          r.profile(id)?.connectionRevision != _serviceRevisions[id]) {
        _services.remove(id);
        _serviceStates.remove(id);
        _serviceRevisions.remove(id);
        _discoveryDue.remove(id);
        _discovery[id]?.cancellation.cancel();
        _discovery[id]?.job.cancel();
      }
    }

    _cache.removeWhere((id, _) => !ids.contains(id));
    _orders.removeWhere((id, _) => !ids.contains(id));
  }

  // At most one retention plan is in flight, even when SSH pages arrive
  // together. No storage transaction is held across an await.
  Future<void> _tail = Future.value();
  Future<bool> _update({
    _Batch? batch,
    JournalSource? expected,
    bool Function()? current,
  }) {
    final work = _tail.then(
      (_) => timeBackground(
        batch == null ? 'journals.prune' : 'journals.merge',
        () => _apply(batch, expected, current),
      ),
    );
    _tail = work.then<void>((_) {}, onError: (Object _) {});
    return work;
  }

  Future<bool> _apply(
    _Batch? batch,
    JournalSource? expected,
    bool Function()? current, {
    bool retry = true,
  }) async {
    bool valid() => !_stopped && (current?.call() ?? true);
    if (!valid()) return false;
    final at = now;
    final sources = <String, JournalSource>{};
    final orphan = <String>{};
    final dirty = <String>{};
    repository.read((r) {
      final headers = _headers(r);
      if (batch == null) _cleanup(r, headers);
      for (final source in headers) {
        final id = source.sourceId;
        final profile = r.profile(source.profileId);
        if (profile == null) {
          orphan.add(id);
          continue;
        }
        if (profile.connectionRevision != source.connectionRevision) {
          _cache.remove(id);
          continue;
        }
        sources[id] = source;
        final item = _cached(source);
        if (item == null || (item.expiry != null && item.expiry! <= at))
          dirty.add(id);
      }
    });
    if (batch != null) {
      final s = sources[batch.id];
      if (s == null ||
          !s.enabled ||
          s.connectionRevision != expected!.connectionRevision ||
          s.profileId != expected.profileId)
        return false;
      final cached = _cached(s);
      // An empty journal poll with no checkpoint change needs no block reads.
      if (cached == null ||
          (batch.isFile &&
              (batch.pages.first.$1.body.isNotEmpty ||
                  batch.pages.first.$1.identity !=
                      cached.payload.checkpoint['identity'] ||
                  batch.pages.first.$1.size !=
                      cached.payload.checkpoint['offset'])) ||
          batch.fresh ||
          batch.reset ||
          batch.pages.any(
            (x) =>
                x.$1.events.isNotEmpty ||
                x.$1.partial ||
                (x.$1.cursor != null &&
                    x.$1.cursor != cached.payload.checkpoint['cursor']),
          ))
        dirty.add(batch.id);
    }
    if (dirty.isEmpty && orphan.isEmpty) {
      if (batch == null) return true;
      return repository.read((r) {
        final profile = r.profile(sources[batch.id]!.profileId);
        if (profile == null) return false;
        final trust = r.endpoint(profile.endpointId);
        return valid() && trust?.acceptedKeyBytes != null && !trust!.changed;
      });
    }
    Future<_Plan> prepare(Iterable<String> ids) {
      final inputs = repository.read(
        (r) => [
          for (final id in ids)
            (
              source: sources[id]!,
              blocks: r is BlockRecords
                  ? (_cached(sources[id]!) == null
                        ? (r as BlockRecords).blocksFor('j:$id')
                        : <PayloadBlock>[])
                  : null,
              cached: _cached(sources[id]!),
            ),
        ],
      );
      return _prepare(inputs, dirty.contains(batch?.id) ? batch : null, at);
    }

    _Plan plan = (
      results: {},
      damaged: {},
      arrival: [],
      at: at,
      evicted: false,
    );
    if (dirty.isNotEmpty) {
      plan = await prepare(dirty);
      if (!valid()) return false;
      // Local pruning is sufficient unless a shared quota can be crossed.
      if (dirty.length < sources.length && _needsAll(sources, plan)) {
        plan = await prepare(sources.keys);
      }
    }
    if (!valid()) return false;
    var replan = false;
    final committed = await repository.write((r) {
      if (!valid()) return false;
      final live = {for (final s in _headers(r)) s.sourceId: s};
      for (final s in sources.values) {
        final actual = live[s.sourceId];
        if (actual == null ||
            actual.payload != s.payload ||
            actual.connectionRevision != s.connectionRevision ||
            actual.profileId != s.profileId ||
            actual.target != s.target ||
            actual.kind != s.kind ||
            r.profile(s.profileId)?.connectionRevision !=
                s.connectionRevision) {
          // Another source changed while the isolate was working. Rebuild
          // shared quotas once, without reissuing SSH or reusing stale blocks.
          replan = s.sourceId != batch?.id;
          return false;
        }
      }
      if (batch != null) {
        final saved = live[batch.id]!;
        if (!saved.enabled) return false;
        final profile = r.profile(saved.profileId)!;
        final endpoint = r.endpoint(profile.endpointId);
        if (endpoint?.acceptedKeyBytes == null || endpoint!.changed)
          return false;
      }
      for (final id in orphan) {
        final s = live[id];
        if (s != null && r.profile(s.profileId) == null)
          r.deleteJournalSource(id);
      }
      for (final entry in plan.results.entries) {
        final result = entry.value, source = live[entry.key]!;
        if (result.delta != null) {
          (r as BlockRecords).commitJournal(source, result.delta!);
        } else if (result.inline != null) {
          source.payload = result.inline!;
          r.putJournalSource(source);
        }
        sources[entry.key] = source;
      }
      return true;
    });
    if (!committed && replan && retry && valid())
      return _apply(batch, expected, current, retry: false);
    if (!committed) return false;
    _observeUtc(plan.at);
    if (batch != null) _orders[batch.id]?.add(plan.arrival);
    for (final id in plan.damaged) {
      _cache.remove(id);
      _status[id] = JournalStatus.storageError;
    }
    for (final entry in plan.results.entries) {
      final id = entry.key, s = sources[id]!, result = entry.value;
      _cache[id] = (
        layout: result.layout,
        header: s.payload,
        revision: s.connectionRevision,
        payload: result.payload,
        expiry: result.expiry,
        bytes: result.bytes,
      );
      _orders[id]?.retain(result.payload.entries.map((e) => e.id).toSet());
    }
    return true;
  }

  bool _needsAll(Map<String, JournalSource> sources, _Plan plan) {
    if (plan.evicted) return true;
    final counts = <String, int>{}, sizes = <String, int>{};
    var count = 0, size = 0;
    for (final s in sources.values) {
      final result = plan.results[s.sourceId], cached = _cached(s);
      final n =
          result?.payload.entries.length ?? cached?.payload.entries.length ?? 0;
      final bytes = result?.bytes ?? cached?.bytes ?? 0;
      count += n;
      size += bytes;
      final id = s.profileId;
      counts[id] = (counts[id] ?? 0) + n;
      sizes[id] = (sizes[id] ?? 0) + bytes;
      if (count > 50000 ||
          size > 32 * 1024 * 1024 ||
          counts[id]! > 10000 ||
          sizes[id]! > 8 * 1024 * 1024 ||
          (cached?.expiry != null &&
              cached!.expiry! <= plan.at &&
              result == null))
        return true;
    }
    return false;
  }

  Future<void> _prune() async {
    if (_stopped) return;
    try {
      if (!await _update()) return;
      error = null;
      _armExpiry();
    } catch (_) {
      error = JournalStatus.storageError;
    }
  }

  @override
  Future<void> stopAdmission() async {
    _stopped = true;
    _cancelTick?.call();
    _cancelTick = null;
    _cancelExpiry?.call();
    _cancelExpiry = null;
    for (final key in List.of(_jobs.keys)) {
      _invalidate(key);
    }
    for (final w in _discovery.values) {
      w.cancellation.cancel();
      w.job.cancel();
    }
  }

  @override
  Future<void> cancelPending() => stopAdmission();
  @override
  Future<void> closeSessions() => stopAdmission();
  @override
  Future<void> drain() async {
    while (_pending.isNotEmpty) {
      await Future.wait(List.of(_pending));
    }
  }

  @override
  Future<void> dispose() => _disposal ??= _dispose();
  Future<void> _dispose() async {
    await stopAdmission();
    await _subscription?.cancel();
    await drain();
    _orders.clear();
    _cache.clear();
    _status.clear();
    _epoch.clear();
    _sessions.clear();
    _due.clear();
    _resetCursor.clear();
    _services.clear();
    _serviceStates.clear();
    _serviceRevisions.clear();
    _discoveryDue.clear();
    _disposed = true;
    _clock.stop();
    _notifier.dispose();
  }
}

final class _JournalWork {
  const _JournalWork(this.sourceId, this.job, this.cancellation);
  final String sourceId;
  final JournalJob job;
  final WorkCancellation cancellation;
}

typedef JournalWindow = ({
  List<({int sequence, JournalEntry entry})> items,
  int next,
  bool partial,
});

final class _ArrivalOrder {
  final ids = <String, int>{};
  int next = 1;
  void add(Iterable<JournalEntry> rows) {
    for (final row in rows) {
      ids.putIfAbsent(row.id, () => next++);
    }
  }

  void retain(Set<String> live) {
    ids.removeWhere((key, _) => !live.contains(key));
  }

  void sync(List<JournalEntry> rows) {
    retain(rows.map((e) => e.id).toSet());
    add(rows);
  }
}

final class _JournalNotifier extends ChangeNotifier {
  void changed() => notifyListeners();
}
