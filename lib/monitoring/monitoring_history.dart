import 'dart:convert';

import '../storage/payload_blocks.dart';

/// Owner-only capability. Commit guards run inside the actual storage transaction.
abstract interface class MonitoringHistoryStore {
  String? loadHistory(String profileId, int connectionRevision);
  Future<void> saveHistory(
    String profileId,
    int connectionRevision,
    String payload,
    bool Function() canCommit,
  );
}

typedef StoredHistory = ({
  String header,
  String payload,
  List<BlockSpan> layout,
});

/// Read once per profile revision. A null result of commit indicates a
/// cancelled or superseded owner. Never publish speculative block IDs.
abstract interface class PointHistoryStore {
  StoredHistory? loadPoints(String id, int revision);
  Future<String?> commitPoints(
    String id,
    int revision,
    String? expected,
    BlockDelta delta,
    bool Function() canCommit,
  );
}

typedef HistoryRates = ({double rx, double tx, bool breakBefore});

final class HistoryPoint {
  const HistoryPoint({
    required this.utcMs,
    required this.segment,
    this.cpu,
    this.memory,
    this.disk,
    this.monotonicAt,
    this.rates,
  });
  final int utcMs;
  final String segment;
  final double? cpu, memory, disk;
  final Duration? monotonicAt;
  final HistoryRates? rates;

  // The optional suffix keeps existing five-field observations unchanged.
  List<Object?> toRow() => [
    utcMs,
    segment,
    cpu,
    memory,
    disk,
    if (rates case final pair?) ...[pair.rx, pair.tx, pair.breakBefore],
  ];
  Map<String, Object?> toChart({required bool breakBefore}) => {
    'receivedAt': DateTime.fromMillisecondsSinceEpoch(
      utcMs,
      isUtc: true,
    ).toIso8601String(),
    'cpuPercent': cpu,
    'memoryUsedPercent': memory,
    'rootDiskUsedPercent': disk,
    'breakBefore': breakBefore,
    if (rates case final pair?) ...{
      'rxBytesPerSecond': pair.rx,
      'txBytesPerSecond': pair.tx,
      'networkBreakBefore': pair.breakBefore,
    },
  };
}

abstract final class HistoryCodec {
  static const maxPoints = 720, maxBytes = 192 * 1024;
  static const retention = Duration(hours: 1);

  static List<HistoryPoint> decode(String payload) {
    if (utf8.encode(payload).length > maxBytes) {
      throw const FormatException('History size');
    }
    final value = jsonDecode(payload);
    if (value is! Map ||
        value.length != 2 ||
        value['version'] != 1 ||
        value['version'] is! int ||
        value['points'] is! List) {
      throw const FormatException('History format');
    }
    return _validate(value['points'] as List);
  }

  static List<HistoryPoint> _validate(List rows) {
    if (rows.length > maxPoints) throw const FormatException('History count');
    double? percent(Object? v) {
      if (v == null) return null;
      if (v is! num || !v.isFinite || v < 0 || v > 100) {
        throw const FormatException('History percent');
      }
      return v.toDouble();
    }

    double rate(Object? v) {
      if (v is! num || !v.isFinite || v < 0)
        throw const FormatException('History rate');
      return v.toDouble();
    }

    return [
      for (final row in rows)
        if (row is List &&
            (row.length == 5 || (row.length == 8 && row[7] is bool)) &&
            row[0] is int &&
            row[0] >= 0 &&
            row[0] <= 8640000000000000 &&
            row[1] is String &&
            (row[1] as String).isNotEmpty &&
            (row[1] as String).length <= 128)
          HistoryPoint(
            utcMs: row[0] as int,
            segment: row[1] as String,
            cpu: percent(row[2]),
            memory: percent(row[3]),
            disk: percent(row[4]),
            rates: row.length == 5
                ? null
                : (
                    rx: rate(row[5]),
                    tx: rate(row[6]),
                    breakBefore: row[7] as bool,
                  ),
          )
        else
          throw const FormatException('History row'),
    ];
  }

  static ({BlockWindow<HistoryPoint> window, BlockDelta delta}) edit(
    BlockWindow<HistoryPoint> points,
    BlockWindow<HistoryPoint> previous,
    List<BlockSpan> layout,
    String? header,
  ) {
    if (points.length > maxPoints) throw const FormatException('History count');
    final result = points.change(
      field: 'points',
      header: {'version': 1},
      previous: previous,
      layout: layout,
      stored: header,
      encode: (point) {
        final row = point.toRow();
        _validate([row]);
        return row;
      },
    );
    final spans = result.delta.layout;
    final bytes =
        '{"version":1,"points":[]}'.length +
        spans.fold<int>(0, (n, b) => n + b.bytes + 1) -
        (spans.isEmpty ? 0 : 1);
    if (bytes > maxBytes) throw const FormatException('History size');
    return result;
  }

  static String encode(List<HistoryPoint> points) {
    final rows = [for (final point in points) point.toRow()];
    final payload = jsonEncode({'version': 1, 'points': rows});
    if (utf8.encode(payload).length > maxBytes)
      throw const FormatException('History size');
    _validate(rows);
    return payload;
  }

  static bool expired(HistoryPoint point, int utcMs, Duration monotonicNow) =>
      point.utcMs > utcMs ||
      utcMs - point.utcMs >= retention.inMilliseconds ||
      (point.monotonicAt != null &&
          monotonicNow - point.monotonicAt! >= retention);

  static List<HistoryPoint> prune(
    Iterable<HistoryPoint> points,
    int utcMs,
    Duration monotonicNow,
  ) {
    final unique = <(int, String), HistoryPoint>{};
    for (final point in points) {
      if (expired(point, utcMs, monotonicNow)) {
        continue;
      }
      unique[(point.utcMs, point.segment)] = point;
    }
    final rows = unique.values.toList();
    return rows.length <= maxPoints
        ? rows
        : rows.sublist(rows.length - maxPoints);
  }

  static List<Map<String, Object?>> chart(List<HistoryPoint> points) => [
    for (var i = 0; i < points.length; i++)
      points[i].toChart(
        breakBefore: i == 0 || points[i - 1].segment != points[i].segment,
      ),
  ];
}
