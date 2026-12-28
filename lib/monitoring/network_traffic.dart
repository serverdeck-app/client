/// Cumulative Linux byte counters, kept only for the current monitoring session.
typedef InterfaceBytes = ({BigInt rx, BigInt tx});
typedef NetworkCounters = Map<String, InterfaceBytes>;
typedef NetworkRate = ({Duration at, double rx, double tx, bool breakBefore});

NetworkCounters? parseNetworkCounters(List<String> lines) {
  if (lines.isEmpty || lines.length > 256) return null;
  final result = <String, InterfaceBytes>{};
  final pattern = RegExp(
    r'^([A-Za-z0-9_.@-]{1,15}) ([0-9]{1,20}) ([0-9]{1,20})$',
  );
  for (final line in lines) {
    final m = pattern.firstMatch(line);
    if (m == null) return null;
    final id = m[1]!;
    if (id == 'lo') continue;
    final rx = BigInt.parse(m[2]!), tx = BigInt.parse(m[3]!);
    if (rx.bitLength > 64 || tx.bitLength > 64 || result.containsKey(id))
      return null;
    result[id] = (rx: rx, tx: tx);
  }
  return result.isEmpty ? null : Map.unmodifiable(result);
}

class TrafficWindow {
  static const span = Duration(minutes: 5);
  static const freshness = Duration(seconds: 15);
  NetworkCounters? _previous;
  Duration? _at;
  bool _gap = true;
  final _points = <NetworkRate>[];

  void reset() {
    _previous = null;
    _at = null;
    _gap = true;
    _points.clear();
  }

  NetworkRate? sample(NetworkCounters? counters, Duration at) {
    final before = _previous, last = _at;
    _previous = counters;
    _at = at;
    final interrupted = _gap;
    _gap = true;
    _points.removeWhere((p) => at - p.at >= span);
    if (counters == null ||
        before == null ||
        last == null ||
        before.length != counters.length ||
        counters.isEmpty)
      return null;
    final elapsed = at - last;
    if (elapsed <= Duration.zero || elapsed > freshness) return null;
    var rx = BigInt.zero, tx = BigInt.zero;
    for (final e in counters.entries) {
      final old = before[e.key];
      if (old == null || e.value.rx < old.rx || e.value.tx < old.tx)
        return null;
      rx += e.value.rx - old.rx;
      tx += e.value.tx - old.tx;
    }
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    _points.add((
      at: at,
      rx: rx.toDouble() / seconds,
      tx: tx.toDouble() / seconds,
      breakBefore: interrupted,
    ));
    if (_points.length > 60) _points.removeAt(0);
    _gap = false;
    return _points.last;
  }

  bool waitingForRate(Duration now) =>
      _gap &&
      _previous?.isNotEmpty == true &&
      _at != null &&
      now >= _at! &&
      now - _at! < freshness;

  bool fresh(Duration now) =>
      !_gap &&
      _points.isNotEmpty &&
      now >= _points.last.at &&
      now - _points.last.at < freshness;
  List<NetworkRate> rates(Duration now) => fresh(now)
      ? List.unmodifiable(_points.where((p) => now - p.at < span))
      : const [];
}

String formatRate(double rate) {
  const units = ['Б/с', 'КБ/с', 'МБ/с', 'ГБ/с', 'ТБ/с'];
  var index = 0;
  while (rate >= 1000 && index < units.length - 1) {
    rate /= 1000;
    index++;
  }
  if (rate > 0 && rate < 0.1) return '<0,1 Б/с';
  final value = rate
      .toStringAsFixed(rate < 100 && rate != rate.roundToDouble() ? 1 : 0)
      .replaceAll('.', ',');
  return '$value ${units[index]}';
}
