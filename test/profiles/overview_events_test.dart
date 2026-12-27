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
    'owner failure preserves cached bars and distinguishes missing sources',
    () {
      final events = OverviewEvents(now);
      expect(
        events
            .summary(failed: true, sourcesCovered: 0, incomplete: 0, total: 2)
            .emptyLabel,
        'Нет данных',
      );
      expect(
        events
            .summary(failed: false, sourcesCovered: 0, incomplete: 0, total: 2)
            .emptyLabel,
        'Нет данных',
      );
      events.add(a, [entry('cached', 0)]);
      final summary = events.summary(
        failed: true,
        sourcesCovered: 1,
        incomplete: 1,
        total: 2,
      );
      expect(summary.emptyLabel, isNull);
      expect(summary.coverage, contains('частично'));
      expect(events.errorCounts.last, 1);
      expect(events.rows.single.latest.id, 'cached');
    },
  );
  test('error bars count raw errors by reception before filtering', () {
    final events = OverviewEvents(now)
      ..add(
        a,
        [
          entry('a', 3599999),
          entry('b', 300000),
          entry('c', 299999),
          entry('d', 0),
          entry('e', 0, priority: 4),
          entry('f', 3600000),
        ],
        profileId: 'hidden',
        paused: {},
      );
    expect(events.errorCounts, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2]);
    expect(events.errors, 4);
    expect(events.rows, isEmpty);
  });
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
