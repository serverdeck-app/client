import '../journals/journal_models.dart';
import '../storage/records.dart';

enum EventLevel { emergency, alert, critical, error, warning }

// Keep classifications weakly attached to the owner's immutable rows.
final _classified = Expando<int>();
final _marker = RegExp(
  r'\b(emerg(?:ency)?|alert|crit(?:ical)?|fatal|err(?:or)?|warn(?:ing)?|info|debug|trace|notice)\b',
  caseSensitive: false,
);
EventLevel? eventLevel(JournalEntry e, String kind) {
  if (kind == 'journal') {
    final p = e.priority;
    return p == null || p < 0 || p > 4 ? null : EventLevel.values[p];
  }
  final index = _classified[e] ??= switch (_marker
      .firstMatch(e.text)
      ?.group(0)
      ?.toLowerCase()) {
    'emerg' || 'emergency' => 0,
    'alert' => 1,
    'crit' || 'critical' || 'fatal' => 2,
    'error' || 'err' => 3,
    'warning' || 'warn' => 4,
    _ => -1,
  };
  return index < 0 ? null : EventLevel.values[index];
}

class EventGroup {
  EventGroup(this.source, this.level, this.latest);
  final JournalSource source;
  final EventLevel level;
  JournalEntry latest;
  int count = 1;
}

typedef EventId = (String, int, String);

class OverviewEvents {
  OverviewEvents(this.now);
  final int now;
  int errors = 0;
  final errorCounts = List<int>.filled(12, 0);

  /// An owner failure does not invalidate already available cached entries.
  ({String? emptyLabel, String coverage}) summary({
    required bool failed,
    required int sourcesCovered,
    required int incomplete,
    required int total,
  }) {
    final coverage = failed
        ? errors > 0
              ? 'Журналы доступны частично. Показаны сохранённые записи. Время получения местное.'
              : 'Журналы недоступны'
        : sourcesCovered == 0
        ? 'Источники не настроены. Добавьте их в разделе «Журналы» сервера.'
        : 'Серверов с источниками: $sourcesCovered из $total · Неполные данные или сбор недоступен: $incomplete · Время получения местное';
    final emptyLabel = errors > 0
        ? null
        : failed || sourcesCovered == 0
        ? 'Нет данных'
        : incomplete > 0 || sourcesCovered < total
        ? 'Нет в выборке'
        : 'Нет ошибок';
    return (emptyLabel: emptyLabel, coverage: coverage);
  }

  final ids = <EventId>{};
  final _groups = <(String, EventLevel, String), EventGroup>{};

  void add(
    JournalSource source,
    List<JournalEntry> entries, {
    int minutes = 60,
    String? profileId,
    String? sourceId,
    int level = 3,
    Set<EventId>? paused,
  }) {
    for (final e in entries) {
      final age = now - e.receivedAt;
      if (age < 0 || age >= 3600000) continue;
      final severity = eventLevel(e, source.kind);
      if (severity == null) continue;
      if (severity != EventLevel.warning) {
        errors++;
        errorCounts[11 - age ~/ 300000]++;
      }
      final id = (source.sourceId, source.connectionRevision, e.id);
      ids.add(id);
      if ((paused != null && !paused.contains(id)) ||
          age >= minutes * 60000 ||
          (profileId != null && profileId != source.profileId) ||
          (sourceId != null && sourceId != source.sourceId) ||
          severity.index > level)
        continue;
      final key = (source.sourceId, severity, e.text);
      final previous = _groups[key];
      if (previous == null) {
        _groups[key] = EventGroup(source, severity, e);
      } else {
        previous.count++;
        if (compareJournalEntries(e, previous.latest) < 0) previous.latest = e;
      }
    }
  }

  List<EventGroup> get rows =>
      _groups.values.toList()
        ..sort((a, b) => compareJournalEntries(a.latest, b.latest));
}
