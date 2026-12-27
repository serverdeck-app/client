part of 'journal_owner.dart';

typedef _Batch = ({
  String id,
  bool fresh,
  bool reset,
  bool isFile,
  List<(JournalReply, int)> pages,
});
typedef _Cached = ({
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
  bool evicted,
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

List<JournalEntry> _merge(JournalPayload p, _Batch batch) {
  final (:id, :fresh, :reset, :isFile, :pages) = batch;
  final reply = pages.first.$1;
  final arrival = <JournalEntry>[];
  final before = p.entries.length;
  p.partial = p.partial || pages.any((p) => p.$1.partial) || fresh || reset;
  if (isFile) {
    if (fresh) {
      final seq = p.checkpoint['sequence'];
      p.checkpoint.clear();
      if (seq != null) p.checkpoint['sequence'] = seq;
    }
    applyFileReply(p, reply, id, pages.first.$2);
  } else {
    final known = p.entries.map((e) => e.id).toSet();
    for (final (page, received) in pages) {
      for (final event in page.events) {
        if (known.add(event.id)) p.entries.add(event.received(received));
      }
      if (page.cursor != null) p.checkpoint['cursor'] = page.cursor;
    }
    if (reply.cursor == null && reset) p.checkpoint.remove('cursor');
  }
  arrival.addAll(p.entries.skip(before));

  return arrival;
}

// Only detached journal data crosses the isolate boundary.
Future<_Plan> _prepare(List<_Input> inputs, _Batch? batch, int time) =>
    inputs.first.blocks == null
    ? Future.sync(() => _plan(inputs, batch, time))
    : Isolate.run(
        () => _plan(inputs, batch, time),
        debugName: 'journal.retention',
      );

_Plan _plan(List<_Input> inputs, _Batch? batch, int time) {
  final values = <String, (JournalSource, JournalPayload)>{};
  final damaged = <String>{};
  final original = <String, String>{};
  final layouts = <String, List<BlockSpan>>{};
  var at = time;
  final arrival = <JournalEntry>[];
  for (final input in inputs) {
    final source = input.source, id = source.sourceId;
    try {
      final cached = input.cached?.payload;
      final JournalPayload p;
      if (cached == null) {
        final layout = <BlockSpan>[];
        final raw = PayloadBlocks(
          'j:$id',
          'entries',
          () => input.blocks ?? [],
          (_) => throw StateError('read'),
          (_) => throw StateError('read'),
        ).expand(source.payload, layout: layout);
        p = JournalPayload.decode(raw);
        if (input.blocks != null) {
          original[id] = raw;
          layouts[id] = layout;
        }
      } else {
        p = JournalPayload(
          checkpoint: Map.of(cached.checkpoint),
          entries: List.of(cached.entries),
          partial: cached.partial,
        );
      }
      final fragment = p.checkpoint['fragmentAt'] as int?;
      if (fragment != null && fragment > at) at = fragment;
      for (final e in p.entries) {
        if (e.receivedAt > at) at = e.receivedAt;
      }
      values[id] = (source, p);
    } on FormatException {
      damaged.add(id);
    }
  }
  if (batch != null) {
    final p = values[batch.id]?.$2;
    if (p == null) throw const FormatException('JOURNAL_STORAGE');
    _expireFragment(p, at);
    arrival.addAll(_merge(p, batch));
  }
  final all = <_PruneEntry>[];
  for (final item in values.values) {
    _expireFragment(item.$2, at);
    final retained = retainedJournalEntries(item.$2.entries, at);
    item.$2.entries
      ..clear()
      ..addAll(retained);
    for (final event in item.$2.entries) {
      all.add(
        _PruneEntry(item.$1, item.$2, event, utf8.encode(event.text).length),
      );
    }
  }
  all.sort((a, b) {
    final c = a.event.receivedAt.compareTo(b.event.receivedAt);
    return c != 0 ? c : a.event.id.compareTo(b.event.id);
  });
  final counts = <String, int>{}, sizes = <String, int>{};
  for (final e in all) {
    counts.update(e.source.profileId, (n) => n + 1, ifAbsent: () => 1);
    sizes.update(
      e.source.profileId,
      (n) => n + e.bytes,
      ifAbsent: () => e.bytes,
    );
  }
  final remaining = <_PruneEntry>[];
  final evicted = <JournalEntry>{};
  for (final e in all) {
    final id = e.source.profileId;
    if (counts[id]! > 10000 || sizes[id]! > 8 * 1024 * 1024) {
      evicted.add(e.event);
      e.payload.partial = true;
      counts[id] = counts[id]! - 1;
      sizes[id] = sizes[id]! - e.bytes;
    } else {
      remaining.add(e);
    }
  }
  var total = remaining.fold<int>(0, (n, e) => n + e.bytes),
      count = remaining.length;
  for (final e in remaining) {
    if (count <= 50000 && total <= 32 * 1024 * 1024) break;
    evicted.add(e.event);
    e.payload.partial = true;
    count--;
    total -= e.bytes;
  }

  final results = <String, _Result>{};
  for (final input in inputs) {
    final id = input.source.sourceId, p = values[id]?.$2;
    if (p == null) continue;
    if (evicted.isNotEmpty) p.entries.removeWhere(evicted.contains);
    int? expiry;
    void consider(int receipt) {
      final next = receipt + 3600000;
      if (expiry == null || next < expiry!) expiry = next;
    }

    if (p.entries.length > journalTailLines)
      consider(p.entries.last.receivedAt);
    final fragment = p.checkpoint['fragmentAt'] as int?;
    if (fragment != null) consider(fragment);
    final blocks = input.blocks;
    BlockDelta? delta;
    String? inline;
    List<BlockSpan> layout = const [];
    if (blocks == null) {
      final encoded = p.encode();
      if (encoded != input.source.payload) inline = encoded;
    } else if ((input.cached == null || input.cached!.layout.isEmpty) &&
        p.encode() == (original[id] ?? input.source.payload)) {
      // Preserve inline storage and exact block boundaries across restarts.
      layout = layouts[id] ?? const [];
    } else {
      final header = {
        'version': 1,
        'checkpoint': p.checkpoint,
        'entries': const [],
        'partial': p.partial,
      };
      final old = input.cached;
      final candidate = old == null || old.layout.isEmpty
          ? PayloadBlocks.prepare('entries', header, [
              for (final e in p.entries) e.toJson(),
            ], blocks)
          : PayloadBlocks.slide<JournalEntry>(
              field: 'entries',
              header: header,
              previous: old.payload.entries,
              next: p.entries,
              layout: old.layout,
              ids: old.layout.isEmpty
                  ? []
                  : ((jsonDecode(
                              old.header.substring(PayloadBlocks.marker.length),
                            )['entries'])
                            as List)
                        .cast<int>(),
              encode: (e) => e.toJson(),
            );
      layout = candidate.layout;
      final length =
          jsonEncode(header).length +
          layout.fold<int>(0, (n, b) => n + b.length + 1) -
          (layout.isEmpty ? 0 : 1);
      if (length > JournalPayload.maxEncodedLength)
        throw const FormatException('JOURNAL_STORAGE');
      if (candidate.stale.isNotEmpty ||
          candidate.parts.any((e) => e is String) ||
          (candidate.parts.isEmpty ? '' : PayloadBlocks.marker) +
                  jsonEncode({...header, 'entries': candidate.parts}) !=
              input.source.payload)
        delta = candidate;
    }
    results[id] = (
      payload: p,
      bytes: p.entries.fold<int>(0, (n, e) => n + utf8.encode(e.text).length),
      expiry: expiry,
      layout: layout,
      delta: delta,
      inline: inline,
    );
  }
  return (
    results: results,
    damaged: damaged,
    arrival: arrival,
    at: at,
    evicted: evicted.isNotEmpty,
  );
}

final class _PruneEntry {
  const _PruneEntry(this.source, this.payload, this.event, this.bytes);
  final JournalSource source;
  final JournalPayload payload;
  final JournalEntry event;
  final int bytes;
}
