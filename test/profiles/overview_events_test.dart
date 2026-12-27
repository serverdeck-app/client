import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/journals/journal_models.dart';
import 'package:serverdeck/profiles/overview_events.dart';
import 'package:serverdeck/storage/records.dart';

void main() {
  const now = 4000000;
  JournalEntry entry(
    String id,
    int age, {
    int priority = 3,
    String text = 'ERROR',
  }) => JournalEntry(
    id: id,
    receivedAt: now - age,
    text: text,
    priority: priority,
  );
  final a = JournalSource()
    ..sourceId = 'a'
    ..profileId = 'one';
  final b = JournalSource()
    ..sourceId = 'b'
    ..profileId = 'two'
    ..kind = 'file';
  test(
    'file line IDs reused after connection changes stay outside a paused feed',
    () {
      final paused = (OverviewEvents(now)..add(b, [entry('1', 3)])).ids;
      final replacement = JournalSource()
        ..sourceId = b.sourceId
        ..profileId = b.profileId
        ..kind = 'file'
        ..connectionRevision = b.connectionRevision + 1;
      final events = OverviewEvents(now)
        ..add(replacement, [entry('1', 0)], paused: paused);
      expect(events.errors, 1);
      expect(events.rows, isEmpty);
    },
  );
  test('systemd priority takes precedence and files use first level', () {
    expect(eventLevel(entry('a', 1, priority: 6), 'journal'), isNull);
    expect(
      eventLevel(entry('a', 1, priority: 0), 'journal'),
      EventLevel.emergency,
    );
    expect(eventLevel(entry('a', 1, text: 'info: no error'), 'file'), isNull);
    expect(
      eventLevel(entry('b', 1, text: '[CrIt] failure'), 'file'),
      EventLevel.critical,
    );
  });
  test('hour window counts occurrences and groups by source and level, newest first', () {
    final events = OverviewEvents(now)
      ..add(a, [
        entry('old', 3600000),
        entry('x', 3599999),
        entry('y', 3),
        entry('future', -1),
        entry('w', 0, priority: 4),
        entry('c', 1, priority: 2),
      ])
      ..add(b, [entry('z', 2)]);
    expect(events.errors, 4);
    expect(events.rows.map((r) => r.latest.id), ['c', 'z', 'y']);
    expect(events.rows.last.count, 2);
  });
  test(
    'pause and filters preserve live total and never retain removed records',
    () {
      final paused = (OverviewEvents(
        now,
      )..add(a, [entry('a', 1), entry('w', 1, priority: 4)])).ids;
      final events = OverviewEvents(now)
        ..add(
          a,
          [entry('w', 1, priority: 4), entry('new', 0)],
          paused: paused,
          level: 4,
        )
        ..add(b, [entry('b', 1)], profileId: 'one')
        ..add(a, [entry('old', 300000)], minutes: 5)
        ..add(b, [entry('c', 0)], sourceId: 'a');
      expect(events.errors, 4);
      expect(events.rows.single.latest.id, 'w');
    },
  );
}
