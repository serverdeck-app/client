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

  String expand(String payload) {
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
    final old = <String, List<int>>{};
    for (final block in load()) {
      if (block.owner != owner) throw StateError('Unexpected block owner');
      (old[block.rows] ??= []).add(block.id);
    }
    final ids = <int>[];
    for (final data in _groups(rows)) {
      final matches = old[data];
      ids.add(
        matches != null && matches.isNotEmpty
            ? matches.removeLast()
            : insert(
                PayloadBlock()
                  ..owner = owner
                  ..rows = data,
              ),
      );
    }
    final stale = old.values.expand((ids) => ids).toList();
    if (stale.isNotEmpty) remove(stale);
    if (ids.isEmpty) return payload;
    header[field] = ids;
    return '$marker${jsonEncode(header)}';
  }

  // Time boundaries keep the middle of a sliding window stable when the
  // oldest samples expire. Bound a burst of simultaneous journal entries too.
  Iterable<String> _groups(List rows) sync* {
    final batch = <String>[];
    var bytes = 0;
    int? bucket;
    for (final row in rows) {
      final time = (field == 'entries' ? row['receivedAt'] : row[0]) as int;
      final next = time ~/ (field == 'entries' ? 10000 : 60000);
      final encoded = jsonEncode(row);
      final size = utf8.encode(encoded).length + 1;
      if (batch.isNotEmpty && (bucket != next || bytes + size > 32768)) {
        yield '[${batch.join(',')}]';
        batch.clear();
        bytes = 0;
      }
      bucket = next;
      batch.add(encoded);
      bytes += size;
    }
    if (batch.isNotEmpty) yield '[${batch.join(',')}]';
  }
}
