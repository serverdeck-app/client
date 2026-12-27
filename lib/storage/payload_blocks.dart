import 'dart:collection';
import 'dart:convert';

import 'records.dart';

/// The parent and its blocks are always accessed in the same Isar transaction.
/// Inline JSON stays readable and is split only on the next changed write.
class PayloadBlocks {
  PayloadBlocks(this.owner, this.field, this.load, this.insert, this.remove);

  final String owner, field;
  final List<PayloadBlock> Function() load;
  final int Function(PayloadBlock) insert;
  final void Function(List<int>) remove;
  static const marker = 'blocks1:';

  String expand(String payload, {List<BlockSpan>? layout}) {
    if (!payload.startsWith(marker)) return payload;
    final header = jsonDecode(payload.substring(marker.length));
    if (header is! Map<String, dynamic> || header[field] is! List) {
      throw const FormatException('Invalid payload header');
    }
    final ids = header[field] as List;
    final limit = field == 'entries' ? 10000 : 720;
    if (ids.isEmpty || ids.length > limit)
      throw const FormatException('Invalid block count');
    final blocks = {
      for (final block in load())
        if (block.owner == owner) block.id: block.rows,
    };
    final rows = <dynamic>[];
    for (final id in ids) {
      if (id is! int) throw const FormatException('Invalid block ID');
      final data = blocks.remove(id);
      if (data == null) throw const FormatException('Missing payload block');
      final batch = jsonDecode(data);
      if (batch is! List ||
          batch.isEmpty ||
          rows.length + batch.length > limit) {
        throw const FormatException('Invalid block rows');
      }
      if (layout != null) {
        try {
          final canonical = jsonEncode(batch);
          layout.add((
            count: batch.length,
            length: canonical.length - 2,
            bytes: utf8.encode(canonical).length - 2,
          ));
        } on JsonUnsupportedObjectError {
          throw const FormatException('Invalid payload value');
        }
      }
      rows.addAll(batch);
    }
    header[field] = rows;
    try {
      return jsonEncode(header);
    } on JsonUnsupportedObjectError {
      // A corrupted JSON number such as 1e999 decodes to infinity.
      throw const FormatException('Invalid payload value');
    }
  }

  String store(String payload) {
    final header = jsonDecode(payload) as Map<String, dynamic>;
    final rows = header[field] as List;
    final previous = load();
    if (previous.any((b) => b.owner != owner))
      throw StateError('Unexpected block owner');
    return commit(prepare(field, header, rows, previous));
  }

  /// Pure block matching. Existing rows are immutable, so the owner can
  /// prepare the delta off-thread and commit it against the same header.
  static BlockDelta prepare(
    String field,
    Map<String, dynamic> header,
    List rows,
    List<PayloadBlock> previous,
  ) {
    final old = <String, List<int>>{};
    for (final block in previous) {
      (old[block.rows] ??= []).add(block.id);
    }
    final parts = <Object>[];
    final layout = <BlockSpan>[];
    for (final data in _groups(field, rows, layout)) {
      final matches = old[data];
      parts.add(
        matches != null && matches.isNotEmpty ? matches.removeLast() : data,
      );
    }
    return BlockDelta(
      {...header, field: const []},
      parts,
      old.values.expand((x) => x).toList(),
      layout,
    );
  }

  String commit(BlockDelta delta) {
    final ids = <int>[
      for (final part in delta.parts)
        if (part is int)
          part
        else
          insert(
            PayloadBlock()
              ..owner = owner
              ..rows = part as String,
          ),
    ];
    if (delta.stale.isNotEmpty) remove(delta.stale);
    final value = jsonEncode({...delta.header, field: ids});
    return ids.isEmpty ? value : '$marker$value';
  }

  // Time boundaries keep the middle of a sliding window stable when the
  // oldest samples expire. Bound a burst of simultaneous journal entries too.
  static Iterable<String> _groups(
    String field,
    List rows,
    List<BlockSpan> layout,
  ) sync* {
    final batch = <String>[];
    var bytes = 0;
    int? bucket;
    for (final row in rows) {
      final time = (field == 'entries' ? row['receivedAt'] : row[0]) as int;
      final next = time ~/ (field == 'entries' ? 10000 : 60000);
      final encoded = jsonEncode(row);
      final size = utf8.encode(encoded).length + 1;
      if (batch.isNotEmpty && (bucket != next || bytes + size > 32768)) {
        layout.add((
          count: batch.length,
          bytes: bytes - 1,
          length: batch.fold<int>(-1, (n, v) => n + 1 + v.length),
        ));
        yield '[${batch.join(',')}]';
        batch.clear();
        bytes = 0;
      }
      bucket = next;
      batch.add(encoded);
      bytes += size;
    }
    if (batch.isNotEmpty)
      layout.add((
        count: batch.length,
        bytes: bytes - 1,
        length: batch.fold<int>(-1, (n, v) => n + 1 + v.length),
      ));
    if (batch.isNotEmpty) yield '[${batch.join(',')}]';
  }
}

typedef BlockSpan = ({int count, int length, int bytes});

final class BlockDelta {
  final List<BlockSpan> layout;
  const BlockDelta(this.header, this.parts, this.stale, this.layout);
  final Map<String, dynamic> header;
  final List<Object> parts;
  final List<int> stale;
}

/// Immutable view over the physical runs, in the order of the parent header.
/// Trimming copies only a cut edge. Whole runs retain identity across snapshots.
final class BlockWindow<T extends Object> extends ListBase<T> {
  BlockWindow._(this._runs) {
    var end = 0;
    for (final run in _runs) {
      end += run.length;
      _ends.add(end);
    }
  }

  factory BlockWindow.empty() => BlockWindow._([]);
  factory BlockWindow.loaded(List<T> rows, List<BlockSpan> layout) {
    if (layout.isEmpty)
      return BlockWindow._(rows.isEmpty ? [] : [List<T>.unmodifiable(rows)]);
    final runs = <List<T>>[];
    var start = 0;
    for (final span in layout) {
      runs.add(rows.sublist(start, start + span.count));
      start += span.count;
    }
    if (start != rows.length) throw const FormatException('Block row count');
    return BlockWindow._(runs);
  }

  final List<List<T>> _runs;
  final _ends = <int>[];
  @override
  int get length => _ends.isEmpty ? 0 : _ends.last;
  @override
  set length(int value) => throw UnsupportedError('Immutable window');
  @override
  void operator []=(int index, T value) =>
      throw UnsupportedError('Immutable window');
  @override
  Iterator<T> get iterator => _runs.expand((run) => run).iterator;
  @override
  T operator [](int index) {
    RangeError.checkValidIndex(index, this);
    var lo = 0, hi = _runs.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (index < _ends[mid]) {
        hi = mid;
      } else {
        lo = mid + 1;
      }
    }
    return _runs[lo][index - (lo == 0 ? 0 : _ends[lo - 1])];
  }

  BlockWindow<T> keep(int start, int end, {List<T>? prepend, List<T>? append}) {
    RangeError.checkValidRange(start, end, length);
    if (start == 0 && end == length && prepend == null && append == null)
      return this;
    final runs = <List<T>>[];
    if (prepend != null && prepend.isNotEmpty)
      runs.add(List<T>.unmodifiable(prepend));
    for (var i = 0; i < _runs.length; i++) {
      final base = i == 0 ? 0 : _ends[i - 1];
      if (base >= end) break;
      if (_ends[i] <= start) continue;
      final run = _runs[i];
      runs.add(
        base >= start && _ends[i] <= end
            ? run
            : run.sublist(
                start > base ? start - base : 0,
                end < _ends[i] ? end - base : run.length,
              ),
      );
    }
    if (append != null && append.isNotEmpty)
      runs.add(List<T>.unmodifiable(append));
    return BlockWindow._(runs);
  }

  /// Newest-first journal arrivals normally precede all stored blocks.
  /// If timestamps tie, merge only runs intersecting the incoming keys.
  BlockWindow<T> insertSorted(List<T> added, Comparator<T> compare) {
    if (added.isEmpty) return this;
    if (isEmpty || compare(added.last, first) < 0)
      return keep(0, length, prepend: added);
    final out = <List<T>>[];
    var i = 0;
    for (final run in _runs) {
      final start = i;
      while (i < added.length && compare(added[i], run.first) < 0) {
        i++;
      }
      if (i != start) out.add(added.sublist(start, i));
      if (i == added.length || compare(added[i], run.last) > 0) {
        out.add(run);
        continue;
      }
      final merged = <T>[];
      for (final row in run) {
        while (i < added.length && compare(added[i], row) < 0) {
          merged.add(added[i++]);
        }
        merged.add(row);
      }
      out.add(merged);
    }
    if (i < added.length) out.add(added.sublist(i));
    return BlockWindow._(out);
  }

  /// Startup validation and exceptional, non-chronological legacy input.
  /// Preserve full runs even when a gap must be removed from the middle.
  BlockWindow<T> select(List<T> retained) {
    final starts = Map<T, List<T>>.identity();
    for (final run in _runs) {
      starts[run.first] = run;
    }
    final output = <List<T>>[];
    for (var i = 0; i < retained.length;) {
      final run = starts[retained[i]];
      if (run != null && i + run.length <= retained.length) {
        var matches = true;
        for (var j = 1; j < run.length; j++) {
          if (!identical(run[j], retained[i + j])) {
            matches = false;
            break;
          }
        }
        if (matches) {
          output.add(run);
          i += run.length;
          continue;
        }
      }
      output.add([retained[i++]]);
    }
    return BlockWindow._(output);
  }

  /// Input for off-thread serialization of large batches. Exclude every
  /// previously stored run before sending anything to the worker.
  List<List<T>> changedRuns(BlockWindow<T> previous, List<BlockSpan> layout) {
    final stored = Set<List<T>>.identity();
    if (layout.isNotEmpty) stored.addAll(previous._runs);
    return [
      for (final run in _runs)
        if (!stored.contains(run)) UnmodifiableListView(run),
    ];
  }

  /// Prepare the new header by walking block descriptors, never retained rows.
  /// Inline predecessors have no IDs and split once on the first real write.
  ({BlockWindow<T> window, BlockDelta delta}) change({
    required String field,
    required Map<String, dynamic> header,
    required BlockWindow<T> previous,
    required List<BlockSpan> layout,
    required String? stored,
    required Object Function(T) encode,
    List<BlockDelta>? prepared,
  }) {
    final ids = stored != null && stored.startsWith(PayloadBlocks.marker)
        ? (jsonDecode(stored.substring(PayloadBlocks.marker.length))[field]
                  as List)
              .cast<int>()
        : const <int>[];
    if (ids.length != layout.length ||
        (ids.isNotEmpty && ids.length != previous._runs.length)) {
      throw const FormatException('Block layout');
    }
    final lookup = Map<List<T>, int>.identity();
    for (var i = 0; i < ids.length; i++) {
      lookup[previous._runs[i]] = i;
    }
    var changedIndex = 0;
    final stale = ids.toSet();
    final parts = <Object>[], spans = <BlockSpan>[], runs = <List<T>>[];
    for (final run in _runs) {
      final index = lookup[run];
      if (index != null) {
        parts.add(ids[index]);
        stale.remove(ids[index]);
        spans.add(layout[index]);
        runs.add(run);
      } else {
        final pending = prepared != null
            ? prepared[changedIndex++]
            : PayloadBlocks.prepare(field, header, [
                for (final row in run) encode(row),
              ], []);
        spans.addAll(pending.layout);
        parts.addAll(pending.parts);
        if (pending.layout.length == 1) {
          runs.add(run);
        } else {
          runs.addAll(BlockWindow<T>.loaded(run, pending.layout)._runs);
        }
      }
    }
    return (
      window: BlockWindow<T>._(runs),
      delta: BlockDelta(
        {...header, field: const []},
        parts,
        stale.toList(),
        spans,
      ),
    );
  }
}
