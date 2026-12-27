part of 'deck_history.dart';

/// C21. Shares of a common total in clockwise order, starting at noon.
class DeckShareRing extends StatelessWidget {
  const DeckShareRing({
    super.key,
    required this.parts,
    required this.icon,
    required this.label,
  });
  final List<({int count, Color color})> parts;
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    image: true,
    child: SizedBox.square(
      dimension: 48,
      child: CustomPaint(
        painter: _RingPainter(
          parts,
          Theme.of(context).extension<BrandColors>()!['border'],
        ),
        child: Center(child: Icon(icon, size: 20)),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.parts, this.track);
  final List<({int count, Color color})> parts;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0, (sum, p) => sum + math.max(0, p.count));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = track;
    final bounds = (Offset.zero & size).deflate(3);
    if (bounds.isEmpty) return;
    canvas.drawOval(bounds, paint);
    if (total == 0) return;
    var start = -math.pi / 2;
    for (final part in parts) {
      if (part.count <= 0) continue;
      final sweep = 2 * math.pi * part.count / total;
      canvas.drawArc(bounds, start, sweep, false, paint..color = part.color);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.parts != parts || old.track != track;
}

/// C22. Each bar represents one complete interval. Zero has no filled bar.
class DeckCountBars extends StatelessWidget {
  const DeckCountBars({
    super.key,
    required this.counts,
    required this.label,
    required this.color,
  });
  final List<int> counts;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final peak = counts.fold(1, math.max);
    final track = Theme.of(context).extension<BrandColors>()!['border'];
    return Semantics(
      image: true,
      label: label,
      child: SizedBox(
        height: 48,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final n in counts)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: track.withValues(alpha: .42),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: FractionallySizedBox(
                      alignment: Alignment.bottomCenter,
                      heightFactor: math.max(0, n) / peak,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef DeckTrendSample = ({int at, double? value, bool breakBefore});

/// Segments in source order. A singleton is rendered as an isolated dot.
Iterable<List<DeckTrendSample>> deckTrendSegments(
  List<DeckTrendSample> samples,
  int endMs,
) sync* {
  var run = <DeckTrendSample>[];
  for (final sample in samples) {
    final age = endMs - sample.at;
    final valid = _validValue(sample.value) != null && age >= 0 && age < 300000;
    if (run.isNotEmpty) {
      final delta = sample.at - run.last.at;
      if (!valid || sample.breakBefore || delta <= 0 || delta > 15000) {
        yield run;
        run = [];
      }
    }
    if (valid) run.add(sample);
  }
  if (run.isNotEmpty) yield run;
}

/// C22. A fixed five-minute window, independent of the number of samples.
class DeckResourceTrend extends StatelessWidget {
  const DeckResourceTrend({
    super.key,
    required this.samples,
    required this.endMs,
    required this.observedMs,
    required this.current,
    required this.label,
    required this.color,
  });
  final List<DeckTrendSample> samples;
  final int endMs, observedMs;
  final double current;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final grid = Theme.of(context).extension<BrandColors>()!['border'];
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        image: true,
        label: label,
        child: CustomPaint(
          size: const Size(double.infinity, 42),
          painter: _TrendPainter(
            samples,
            endMs,
            observedMs,
            current,
            color,
            grid,
          ),
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(
    this.samples,
    this.endMs,
    this.observedMs,
    this.current,
    this.color,
    this.grid,
  );
  final List<DeckTrendSample> samples;
  final int endMs, observedMs;
  final double current;
  final Color color, grid;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 8 || size.height <= 15) return;
    final plot = Rect.fromLTRB(3, 3, size.width - 3, size.height - 11);
    final gridPaint = Paint()..color = grid;
    for (final y in [plot.top, plot.center.dy, plot.bottom]) {
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
    }
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fill = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: .36), color.withValues(alpha: .04)],
      ).createShader(plot);
    final dot = Paint()..color = color;
    Offset position(DeckTrendSample sample) => Offset(
      plot.right - plot.width * (endMs - sample.at) / 300000,
      plot.bottom - plot.height * sample.value! / 100,
    );
    for (final run in deckTrendSegments(samples, endMs)) {
      final first = position(run.first);
      if (run.length == 1) {
        canvas.drawCircle(first, 2, dot);
        continue;
      }
      final line = Path()..moveTo(first.dx, first.dy);
      for (final sample in run.skip(1)) {
        final point = position(sample);
        line.lineTo(point.dx, point.dy);
      }
      final area = Path.from(line)
        ..lineTo(position(run.last).dx, plot.bottom)
        ..lineTo(first.dx, plot.bottom)
        ..close();
      canvas.drawPath(area, fill);
      canvas.drawPath(line, stroke);
    }
    // The marker and lower gauge use the live observation, never a restored point.
    final value = _validValue(current);
    final age = endMs - observedMs;
    if (value != null && age >= 0 && age < 300000) {
      canvas.drawCircle(
        Offset(
          plot.right - plot.width * age / 300000,
          plot.bottom - plot.height * value / 100,
        ),
        2.8,
        dot,
      );
    }
    final start = Offset(plot.left, size.height - 3);
    canvas.drawLine(
      start,
      Offset(plot.right, start.dy),
      gridPaint
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    if (value != null && value > 0) {
      canvas.drawLine(
        start,
        Offset(plot.left + plot.width * value / 100, start.dy),
        stroke..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.samples != samples ||
      old.endMs != endMs ||
      old.observedMs != observedMs ||
      old.current != current ||
      old.color != color ||
      old.grid != grid;
}
