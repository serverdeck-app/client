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
      final data = blocks.remove(id);
      if (data == null) throw const FormatException('Missing payload block');
      final batch = jsonDecode(data);
      if (batch is! List ||
          batch.isEmpty ||
          rows.length + batch.length > limit) {
        throw const FormatException('Invalid block rows');
      }
      layout?.add((count: batch.length, length: data.length - 2));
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

  /// Reuse complete immutable runs. Only new rows and the surviving edges
  /// of partially expired blocks need serialization.
  static BlockDelta slide<T extends Object>({
    required String field,
    required Map<String, dynamic> header,
    required List<T> previous,
    required List<T> next,
    required List<BlockSpan> layout,
    required List<int> ids,
    required Object Function(T) encode,
  }) {
    final starts = Map<T, int>.identity();
    final previousOffsets = <int>[];
    var offset = 0;
    for (var i = 0; i < layout.length; i++) {
      previousOffsets.add(offset);
      starts[previous[offset]] = i;
      offset += layout[i].count;
    }
    if (offset != previous.length || ids.length != layout.length)
      throw const FormatException('Block layout');
    final parts = <Object>[], spans = <BlockSpan>[], pending = <Object>[];
    final stale = ids.toSet();
    void flush() {
      parts.addAll(_groups(field, pending, spans));
      pending.clear();
    }

    for (var i = 0; i < next.length;) {
      final index = starts[next[i]];
      if (index != null) {
        final span = layout[index];
        // Both windows are ordered, with unique immutable rows. Check every
        // identity so expiry, eviction and insertion cannot splice a block.
        var same = i + span.count <= next.length;
        final start = previousOffsets[index];
        for (var j = 1; same && j < span.count; j++) {
          same = identical(previous[start + j], next[i + j]);
        }
        if (same) {
          flush();
          parts.add(ids[index]);
          stale.remove(ids[index]);
          spans.add(span);
          i += span.count;
          continue;
        }
      }
      pending.add(encode(next[i++]));
    }
    flush();
    return BlockDelta(
      {...header, field: const []},
      parts,
      stale.toList(),
      spans,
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
        length: batch.fold<int>(-1, (n, v) => n + 1 + v.length),
      ));
    if (batch.isNotEmpty) yield '[${batch.join(',')}]';
  }
}

typedef BlockSpan = ({int count, int length});

final class BlockDelta {
  final List<BlockSpan> layout;
  const BlockDelta(this.header, this.parts, this.stale, this.layout);
  final Map<String, dynamic> header;
  final List<Object> parts;
  final List<int> stale;
}
