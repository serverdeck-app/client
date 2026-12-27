part of 'journal_owner.dart';

typedef _Batch = ({
  String id,
  bool fresh,
  bool reset,
  bool isFile,
  List<(JournalReply, int)> pages,
});
typedef _Cached = ({
  Set<String> ids,
  String header,
  int revision,
  JournalPayload payload,
  int bytes,
  int? expiry,
  List<BlockSpan> layout,
});
typedef _Input = ({
  JournalSource source,
  List<PayloadBlock>? blocks,
  _Cached? cached,
});
typedef _Result = ({
  Set<String> ids,
  List<String> removed,
  bool loaded,
  JournalPayload payload,
  int bytes,
  int? expiry,
  List<BlockSpan> layout,
  BlockDelta? delta,
  String? inline,
});
typedef _Plan = ({
  Map<String, _Result> results,
  Set<String> damaged,
  List<JournalEntry> arrival,
  int at,
});

void _expireFragment(JournalPayload p, int at) {
  final fragmentAt = p.checkpoint['fragmentAt'] as int?;
  if (fragmentAt != null && fragmentAt <= at - 3600000) {
    p.checkpoint.remove('fragment');
    p.checkpoint.remove('fragmentAt');
    p.checkpoint['discard'] = true;
    p.partial = true;
  }
}

void _merge(JournalPayload p, _Batch batch, Set<String> known) {
  final (:id, :fresh, :reset, :isFile, :pages) = batch;
  final reply = pages.first.$1;

  p.partial = p.partial || pages.any((p) => p.$1.partial) || fresh || reset;
  if (isFile) {
    if (fresh) {
      final seq = p.checkpoint['sequence'];
      p.checkpoint.clear();
      if (seq != null) p.checkpoint['sequence'] = seq;
    }
    applyFileReply(p, reply, id, pages.first.$2);
  } else {
    final seen = <String>{};
    for (final (page, received) in pages) {
      for (final event in page.events) {
        if (!known.contains(event.id) && seen.add(event.id))
          p.entries.add(event.received(received));
      }
      if (page.cursor != null) p.checkpoint['cursor'] = page.cursor;
    }
    if (reply.cursor == null && reset) p.checkpoint.remove('cursor');
  }
}

// Only cold reads hydrate stored rows. Never send retained history to an
// isolate on a poll: isolate messages would copy the entire object graph.

Map<String, _Cached> _hydrate(List<_Input> inputs) {
  final result = <String, _Cached>{};
  for (final input in inputs) {
    final source = input.source, id = source.sourceId;
    try {
      final layout = <BlockSpan>[];
      final raw = PayloadBlocks(
        'j:$id',
        'entries',
        () => input.blocks ?? [],
        (_) => throw StateError('read'),
        (_) => throw StateError('read'),
      ).expand(source.payload, layout: layout);
      final parsed = JournalPayload.decode(raw);
      final rows = BlockWindow<JournalEntry>.loaded(parsed.entries, layout);
      result[id] = (
        header: source.payload,
        revision: source.connectionRevision,
        layout: layout,
        payload: JournalPayload(
          entries: rows,
          checkpoint: parsed.checkpoint,
          partial: parsed.partial,
        ),
        bytes: rows.fold<int>(0, (n, e) => n + utf8.encode(e.text).length),
        ids: rows.map((e) => e.id).toSet(),
        expiry: null,
      );
    } on FormatException {
      // Isolate damage to this source. The owner marks it after commit.
    }
  }
  return result;
}

Future<Map<String, _Cached>> _loadCold(List<_Input> cold) =>
    Isolate.run(() => _hydrate(cold), debugName: 'journal.load');
Future<_Plan> _coldPlan(List<_Input> inputs, _Batch? batch, int time) =>
    Isolate.run(
      () => _plan(inputs, batch, time, _hydrate(inputs)),
      debugName: 'journal.retention',
    );

Future<_Plan> _prepare(List<_Input> inputs, _Batch? batch, int time) async {
  final cold = inputs.where((i) => i.cached == null).toList();
  if (inputs.first.blocks == null)
    return _plan(inputs, batch, time, _hydrate(cold));
  if (cold.length == inputs.length) return _coldPlan(inputs, batch, time);
  final seeds = cold.isEmpty ? <String, _Cached>{} : await _loadCold(cold);
  return _plan(inputs, batch, time, seeds);
}

// Keep large file bursts and serialization off the window thread. These
// top-level closures only capture the new data and file checkpoint.
Future<JournalPayload> _readFileBatch(JournalPayload update, _Batch batch) =>
    Isolate.run(() {
      _merge(update, batch, const {});
      return update;
    }, debugName: 'journal.file');

Future<List<BlockDelta>> _encodeRuns(List<List<JournalEntry>> runs) =>
    Isolate.run(
      () => [
        for (final run in runs)
          PayloadBlocks.prepare('entries', {}, [
            for (final row in run) row.toJson(),
          ], []),
      ],
      debugName: 'journal.encode',
    );

/// Detached edits. Committed rows and the deduplication index stay untouched
/// until the transaction has published every affected source and checkpoint.
final class _Edit {
  _Edit(this.input, this.base, this.loaded)
    : rows = base.payload.entries as BlockWindow<JournalEntry>,
      bytes = base.bytes,
      update = JournalPayload(
        checkpoint: Map.of(base.payload.checkpoint),
        partial: base.payload.partial,
      ) {
    if (loaded && rows.isNotEmpty) {
      JournalEntry? previous;
      for (final entry in rows) {
        if (previous != null && compareJournalEntries(previous, entry) > 0) {
          rows = BlockWindow.loaded(
            rows.toList()..sort(compareJournalEntries),
            [],
          );
          break;
        }
        previous = entry;
      }
    }
  }
  final _Input input;
  final _Cached base;
  final bool loaded;
  JournalPayload update;
  BlockWindow<JournalEntry> rows;
  int bytes;
  int dropped = 0;
  final removed = <String>[];
  int get count => rows.length - dropped;
  JournalEntry get oldest => rows[count - 1];
  String get id => input.source.sourceId;
  String get profile => input.source.profileId;

  void drop({required bool quota}) {
    final event = oldest;
    bytes -= utf8.encode(event.text).length;
    removed.add(event.id);
    dropped++;
    if (quota) update.partial = true;
  }

  Future<List<JournalEntry>> add(_Batch batch) async {
    if (batch.isFile &&
        input.blocks != null &&
        batch.pages.first.$1.body.length >= 4096) {
      update = await _readFileBatch(update, batch);
    } else {
      _merge(update, batch, base.ids);
    }
    final arrival = update.entries;
    if (arrival.isEmpty) return arrival;
    for (final e in arrival) {
      bytes += utf8.encode(e.text).length;
    }
    final sorted = arrival.toList()..sort(compareJournalEntries);
    rows = rows.insertSorted(sorted, compareJournalEntries);
    return arrival;
  }

  Future<_Result> finish() async {
    rows = rows.keep(0, count);
    JournalPayload payload() => JournalPayload(
      checkpoint: update.checkpoint,
      partial: update.partial,
      entries: rows,
    );
    var layout = base.layout;
    BlockDelta? delta;
    String? inline;
    if (input.blocks == null) {
      // In-memory repositories only support the logical JSON contract.
      final encoded = payload().encode();
      if (encoded != base.header) inline = encoded;
    } else if (!identical(rows, base.payload.entries) ||
        update.partial != base.payload.partial ||
        !mapEquals(update.checkpoint, base.payload.checkpoint)) {
      final header = {
        'version': 1,
        'checkpoint': update.checkpoint,
        'entries': const [],
        'partial': update.partial,
      };
      final previous = base.payload.entries as BlockWindow<JournalEntry>;
      List<BlockDelta>? prepared;
      if (update.entries.length > 64 ||
          (layout.isEmpty && previous.length > 64)) {
        final changes = rows.changedRuns(previous, layout);
        if (changes.isNotEmpty) prepared = await _encodeRuns(changes);
      }
      final edit = rows.change(
        prepared: prepared,
        field: 'entries',
        header: header,
        previous: previous,
        layout: layout,
        stored: base.header,
        encode: (e) => e.toJson(),
      );
      rows = edit.window;
      layout = edit.delta.layout;
      final length =
          jsonEncode(header).length +
          layout.fold<int>(0, (n, b) => n + b.length + 1) -
          (layout.isEmpty ? 0 : 1);
      if (length > JournalPayload.maxEncodedLength)
        throw const FormatException('JOURNAL_STORAGE');
      delta = edit.delta;
    }
    int? expiry = rows.length > journalTailLines
        ? rows.last.receivedAt + 3600000
        : null;
    final fragment = update.checkpoint['fragmentAt'] as int?;
    if (fragment != null && (expiry == null || fragment + 3600000 < expiry))
      expiry = fragment + 3600000;
    return (
      payload: payload(),
      bytes: bytes,
      expiry: expiry,
      layout: layout,
      delta: delta,
      inline: inline,
      ids: base.ids,
      removed: removed,
      loaded: loaded,
    );
  }
}

// Each source is already newest-first. Only the oldest candidate from each
// source participates in eviction, even when a shared quota is saturated.
void _enforceLimits(List<_Edit> edits, int maxRows, int maxBytes) {
  var count = 0, bytes = 0;
  for (final e in edits) {
    count += e.count;
    bytes += e.bytes;
  }
  if (count <= maxRows && bytes <= maxBytes) return;
  final queue = SplayTreeSet<_Edit>((a, b) {
    final byTime = compareJournalEntries(b.oldest, a.oldest);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  })..addAll(edits.where((e) => e.count > 0));
  while (count > maxRows || bytes > maxBytes) {
    final source = queue.first;
    queue.remove(source);
    final before = source.bytes;
    source.drop(quota: true);
    count--;
    bytes -= before - source.bytes;
    if (source.count > 0) queue.add(source);
  }
}

Future<_Plan> _plan(
  List<_Input> inputs,
  _Batch? batch,
  int time,
  Map<String, _Cached> seeds,
) async {
  final edits = <_Edit>[], damaged = <String>{};
  var at = time;
  for (final input in inputs) {
    final id = input.source.sourceId;
    final base = input.cached ?? seeds[id];
    if (base == null) {
      damaged.add(id);
      continue;
    }
    final edit = _Edit(input, base, input.cached == null);
    if (edit.count > 0 && edit.rows.first.receivedAt > at)
      at = edit.rows.first.receivedAt;
    final fragment = edit.update.checkpoint['fragmentAt'] as int?;
    if (fragment != null && fragment > at) at = fragment;
    edits.add(edit);
  }
  if (batch != null && damaged.contains(batch.id))
    throw const FormatException('JOURNAL_STORAGE');
  final byProfile = <String, List<_Edit>>{};
  var arrival = <JournalEntry>[];
  for (final e in edits) {
    _expireFragment(e.update, at);
    if (batch != null && batch.id == e.id) {
      arrival = await e.add(batch);
      _expireFragment(e.update, at);
    }
    while (e.count > journalTailLines && e.oldest.receivedAt <= at - 3600000) {
      e.drop(quota: false);
    }
    (byProfile[e.profile] ??= []).add(e);
  }
  for (final group in byProfile.values) {
    _enforceLimits(group, 10000, 8 * 1024 * 1024);
  }
  _enforceLimits(edits, 50000, 32 * 1024 * 1024);
  return (
    results: {
      for (final e in edits)
        if (e.loaded ||
            e.id == batch?.id ||
            e.dropped > 0 ||
            e.base.expiry != null && e.base.expiry! <= at)
          e.id: await e.finish(),
    },
    damaged: damaged,
    arrival: arrival,
    at: at,
  );
}
