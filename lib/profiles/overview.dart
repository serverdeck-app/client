part of 'profile_view.dart';

typedef _EventTarget = ({
  String profileId,
  int revision,
  ({String sourceId, String entryId}) target,
});

enum _Scope { all, online, attention }

class _OverviewState {
  _Scope scope = _Scope.all;
  DeckSort? sort;
  int minutes = 60, level = 3;
  String? server, source, chart;
  Set<EventId>? paused;
}

class _ServerRow {
  _ServerRow(
    this.profile,
    this.online,
    this.label,
    this.tone,
    this.readings,
    this.traffic,
  );
  final List<NetworkRate> traffic;
  final ProfileView profile;
  final bool online;
  final String label;
  final DeckTone tone;
  final Map<MetricKind, MetricReading> readings;
  String get id => profile.profileId;
  int get rank => switch (tone) {
    DeckTone.error => 0,
    DeckTone.warning => 1,
    _ => online ? 2 : 3,
  };
  int compare(_ServerRow other, DeckSort? sort) {
    final kind = MetricKind.values
        .where((k) => k.name == sort?.column)
        .firstOrNull;
    final int result;
    if (kind != null || sort?.column == 'rx' || sort?.column == 'tx') {
      double? value(_ServerRow row) => kind != null
          ? row.readings[kind]?.percent
          : sort?.column == 'rx'
          ? row.traffic.lastOrNull?.rx
          : row.traffic.lastOrNull?.tx;
      final a = value(this), b = value(other);
      if (a == null && b != null) return 1;
      if (b == null && a != null) return -1;
      result = a?.compareTo(b!) ?? 0;
    } else if (sort?.column == 'name') {
      result = profile.displayName.toLowerCase().compareTo(
        other.profile.displayName.toLowerCase(),
      );
    } else {
      result = rank.compareTo(other.rank);
    }
    if (result == 0) {
      final names = profile.displayName.compareTo(other.profile.displayName);
      return names == 0 ? id.compareTo(other.id) : names;
    }
    return sort?.direction == DeckSortDirection.descending ? -result : result;
  }
}

Widget _monitoringTrend({
  required bool compact,
  required List<DeckTrendSample> samples,
  required int endMs,
  required int observedMs,
  required double current,
  required double maximum,
  required Color color,
  required String caption,
  required String label,
}) {
  final chart = DeckResourceTrend(
    samples: samples,
    endMs: endMs,
    observedMs: observedMs,
    current: current,
    maximum: maximum,
    color: color,
    caption: compact ? null : caption,
    label: label,
  );
  if (!compact) return chart;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            caption,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chart,
    ],
  );
}

class _Overview extends StatefulWidget {
  const _Overview({required this.panel, required this.state});
  final _ProfileViewPanelState panel;
  final _OverviewState state;
  @override
  State<_Overview> createState() => _OverviewBody();
}

class _OverviewBody extends State<_Overview> {
  _OverviewState get prefs => widget.state;
  _ProfileViewPanelState get panel => widget.panel;
  ProfileViewPanel get config => panel.widget;
  final _feed = GlobalKey();
  Timer? _chartExpiry;

  @override
  void dispose() {
    _chartExpiry?.cancel();
    super.dispose();
  }

  _ServerRow _row(ProfileView p) {
    final monitor = config.monitoring;
    final snapshot = monitor?.snapshot(p.profileId);
    final current = snapshot?.connectionRevision == p.connectionRevision;
    final online =
        (current
                ? snapshot!.connection
                : config.controller.connections[p.profileId])
            ?.state ==
        ConnectionState.connected;
    final status = panel._rowStatus(p);
    final now = monitor?.now ?? Duration.zero;
    final readings = {
      if (current && online)
        for (final e in snapshot!.readings.entries)
          if (e.value.isFresh(now)) e.key: e.value,
    };
    final traffic = current && online
        ? monitor!.traffic(p.profileId, p.connectionRevision)
        : const <NetworkRate>[];
    var label = status.label, tone = status.tone;
    if (online && status.tone != DeckTone.warning && monitor != null) {
      if (!monitor.active) {
        label = 'Мониторинг на паузе';
        tone = DeckTone.neutral;
      } else if (panel._mobile && readings.isEmpty && traffic.isNotEmpty) {
        label = 'Частичные данные';
        tone = DeckTone.warning;
      } else if (readings.isEmpty) {
        final waiting =
            !current ||
            snapshot!.statusReason == MonitoringReason.waiting ||
            (snapshot.statusReason == null &&
                snapshot.readings.values.every(
                  (r) =>
                      r.reason == MonitoringReason.waiting ||
                      r.reason == MonitoringReason.baseline,
                ));
        final failure = current && panel._mobile
            ? snapshot!.statusReason
            : null;
        label = waiting
            ? 'Ожидаем замеры'
            : failure != null
            ? monitoringFailureTitle(failure)
            : 'Нет свежих данных';
        tone = waiting ? DeckTone.neutral : DeckTone.warning;
      } else if (status.tone == DeckTone.error) {
        label =
            'Высокая нагрузка · ${readings.entries.where((e) => e.value.isCritical(now)).map((e) => e.key.label).join(', ')}';
      }
    }
    return _ServerRow(p, online, label, tone, readings, traffic);
  }

  void _open(_ServerRow row, _ServerSection section) =>
      unawaited(panel._selectServer(row.id, section: section));

  Widget _metric(
    _ServerRow row,
    MetricKind kind,
    List<HistoryPoint> points,
    int end,
    double maximum,
  ) {
    final reading = row.readings[kind];
    if (reading == null) return const Center(child: Text('—'));
    final colors = Theme.of(context).extension<BrandColors>()!;
    final critical = reading.percent! >= 90;
    final role = switch (kind) {
      MetricKind.cpu => 'accent',
      MetricKind.memory => 'chart2',
      MetricKind.disk => 'chart3',
    };
    final samples = <DeckTrendSample>[
      for (final (i, p) in points.indexed)
        (
          at: p.utcMs,
          breakBefore: i == 0 || points[i - 1].segment != p.segment,
          value: switch (kind) {
            MetricKind.cpu => p.cpu,
            MetricKind.memory => p.memory,
            MetricKind.disk => p.disk,
          },
        ),
    ];
    final trend = _monitoringTrend(
      compact: panel._mobile,
      samples: samples,
      endMs: end,
      current: reading.percent!,
      maximum: maximum,
      caption: '${reading.formattedPercent} %',
      observedMs: reading.displayAt!,
      color: colors[critical ? 'error' : role],
      label:
          '${kind.label} · ${reading.formattedPercent} %${critical ? ' · Высокая нагрузка' : ''}\n${row.profile.displayName} · Последние 5 минут · 0–${maximum.toInt()} %',
    );
    return panel._mobile
        ? trend
        : InkWell(
            onTap: () => _open(row, _ServerSection.monitoring),
            child: trend,
          );
  }

  Widget _traffic(_ServerRow row, bool incoming, int end) {
    final points = row.traffic;
    if (points.isEmpty && panel._mobile) return const Center(child: Text('—'));
    if (points.isEmpty)
      return Tooltip(
        message: row.online
            ? 'Нет свежих данных. Для расчёта нужны два замера сетевых счётчиков.'
            : 'Нет подключения',
        child: const Center(child: Text('—')),
      );
    double rate(NetworkRate p) => incoming ? p.rx : p.tx;
    var peak = 1.0;
    for (final point in points) {
      if (point.rx > peak) peak = point.rx;
      if (point.tx > peak) peak = point.tx;
    }
    final value = rate(points.last);
    final text = formatRate(value);
    final title = incoming ? 'Вход' : 'Выход';
    return _monitoringTrend(
      compact: panel._mobile,
      samples: [
        for (final p in points)
          (at: p.at.inMilliseconds, value: rate(p), breakBefore: p.breakBefore),
      ],
      endMs: end,
      observedMs: points.last.at.inMilliseconds,
      current: value,
      maximum: peak,
      color: Theme.of(context)
          .extension<BrandColors>()![incoming ? 'running' : 'chart2'],
      caption: '${incoming ? '↓' : '↑'} $text',
      label:
          '$title · $text · ${row.profile.displayName}\nОбщая шкала входа и выхода до ${formatRate(peak)} за 5 минут.\nСумма интерфейсов без lo. Туннели и мосты могут учитывать один поток повторно.',
    );
  }

  Widget _serverName(_ServerRow r) {
    final attention = r.rank < 2;
    return InkWell(
      onTap: () => _open(r, _ServerSection.software),
      child: Row(
        children: [
          DeckStatus(
            iconOnly: true,
            label: '${r.profile.displayName} · ${r.label}',
            icon: attention
                ? Icons.warning_amber_rounded
                : r.online
                ? Icons.circle
                : Icons.circle_outlined,
            tone: r.tone,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: r.profile.displayName,
                    children: [
                      TextSpan(
                        text: '\n${r.profile.host}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (attention)
                  Text(
                    r.label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .extension<
                            BrandColors
                          >()![r.tone == DeckTone.error ? 'error' : 'warning'],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _table(List<_ServerRow> rows) {
    final monitor = config.monitoring;
    final end = monitor?.historyUtcNow ?? 0;
    final trafficEnd = monitor?.now.inMilliseconds ?? 0;
    // Reuse a single five-minute window for all three resource series.
    final cache = <String, List<HistoryPoint>>{};
    List<HistoryPoint> window(_ServerRow row) => row.readings.isEmpty
        ? const []
        : cache.putIfAbsent(
            row.id,
            () => monitor!
                .history(row.id, row.profile.connectionRevision)
                .where((p) => p.utcMs > end - 300000 && p.utcMs <= end)
                .toList(),
          );
    var high = 0.0;
    for (final r in rows) {
      final cpu = r.readings[MetricKind.cpu]?.percent;
      if (cpu == null) continue;
      if (cpu > high) high = cpu;
      for (final p in window(r)) {
        if ((p.cpu ?? 0) > high) high = p.cpu!;
      }
      if (high > 50) break;
    }
    final scale = const [
      5.0,
      10.0,
      25.0,
      50.0,
      100.0,
    ].firstWhere((ceiling) => ceiling >= high);
    final visible =
        rows
            .where(
              (r) => switch (prefs.scope) {
                _Scope.all => true,
                _Scope.online => r.online,
                _Scope.attention => r.rank < 2,
              },
            )
            .toList()
          ..sort((a, b) => a.compare(b, prefs.sort));
    return DeckCollection<_ServerRow>(
      key: const PageStorageKey('overview-servers'),
      rows: visible,
      idOf: (r) => r.id,
      fitContent: true,
      maxBodyHeight: 650,
      message: 'Нет серверов по этому фильтру',
      sort: prefs.sort,
      onSortChanged: (v) => setState(() => prefs.sort = v),
      columns: [
        DeckColumn(
          id: 'name',
          label: 'Сервер',
          sortable: true,
          minimumWidth: 172,
          value: (r) => r.profile.displayName,
          builder: (_, r) => _serverName(r),
        ),
        for (final k in MetricKind.values)
          DeckColumn(
            id: k.name,
            label: k == MetricKind.cpu ? 'CPU · 0–${scale.toInt()}%' : k.label,
            minimumWidth: k == MetricKind.cpu ? 134 : 104,
            sortable: true,
            value: (r) => r.readings[k]?.formattedPercent,
            builder: (_, r) => _metric(
              r,
              k,
              window(r),
              end,
              k == MetricKind.cpu ? scale : 100,
            ),
          ),
        if (monitor != null)
          for (final incoming in [true, false])
            DeckColumn(
              id: incoming ? 'rx' : 'tx',
              label: incoming ? 'Вход' : 'Выход',
              minimumWidth: 128,
              sortable: true,
              value: (r) => r.traffic.isEmpty
                  ? null
                  : formatRate(
                      incoming ? r.traffic.last.rx : r.traffic.last.tx,
                    ),
              builder: (_, r) => _traffic(r, incoming, trafficEnd),
            ),
        if (monitor != null || config.consoles != null)
          DeckColumn(
            id: 'actions',
            label: '',
            minimumWidth: 120,
            value: (_) => null,
            builder: (_, r) => Wrap(
              children: [
                if (monitor != null)
                  IconButton(
                    tooltip: 'Графики · ${r.profile.displayName}',
                    onPressed: () => setState(
                      () => prefs.chart = prefs.chart == r.id ? null : r.id,
                    ),
                    icon: const Icon(Icons.show_chart),
                  ),
                if (config.consoles != null &&
                    config.capabilities.supportsConsole)
                  IconButton(
                    tooltip: 'Консоль · ${r.profile.displayName}',
                    onPressed: () => _open(r, _ServerSection.console),
                    icon: const Icon(Icons.terminal),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _tile(
    String title,
    String detail,
    String value,
    Widget chart,
    VoidCallback tap, {
    bool selected = false,
  }) => Tooltip(
    message: detail,
    excludeFromSemantics: true,
    child: DeckSurface(
      selected: selected,
      onTap: tap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.labelLarge),
                Text(value, style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 48, child: chart),
        ],
      ),
    ),
  );

  Widget _choice<T>(
    Map<T, String> values,
    T selected,
    ValueChanged<T> change,
  ) => DropdownButton<T>(
    value: selected,
    isDense: true,
    underline: const SizedBox.shrink(),
    items: [
      for (final e in values.entries)
        DropdownMenuItem(
          value: e.key,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 175),
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
        ),
    ],
    onChanged: (v) {
      if (v != null) setState(() => change(v));
    },
  );

  void _showErrors() {
    setState(() {
      prefs.server = prefs.source = null;
      prefs.minutes = 60;
      prefs.level = 3;
      prefs.paused = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _feed.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
    });
  }

  void _event(EventGroup group) {
    final s = group.source;
    unawaited(
      panel._selectServer(
        s.profileId,
        section: _ServerSection.journals,
        event: (
          profileId: s.profileId,
          revision: s.connectionRevision,
          target: (sourceId: s.sourceId, entryId: group.latest.id),
        ),
      ),
    );
  }

  Widget _events(
    OverviewEvents events,
    Map<String, ProfileView> profiles,
    Map<String, String> sources,
    String coverage,
  ) {
    final groups = events.rows;
    return Column(
      key: _feed,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckSectionHeader(
          title: prefs.level == 4
              ? 'Ошибки и предупреждения'
              : 'Последние ошибки',
          description: coverage,
          trailing: IconButton(
            tooltip: prefs.paused == null
                ? 'Приостановить ленту'
                : 'Продолжить ленту',
            onPressed: () => setState(
              () => prefs.paused = prefs.paused == null ? events.ids : null,
            ),
            icon: Icon(
              prefs.paused == null
                  ? Icons.pause_circle_outline
                  : Icons.play_circle_outline,
            ),
          ),
        ),
        if (prefs.paused != null)
          const DeckStatus(label: 'Лента на паузе', tone: DeckTone.warning),
        const SizedBox(height: 12),
        Wrap(
          spacing: 18,
          runSpacing: 12,
          children: [
            _choice(
              {
                60: 'За час',
                30: 'За 30 минут',
                15: 'За 15 минут',
                5: 'За 5 минут',
              },
              prefs.minutes,
              (v) => prefs.minutes = v,
            ),
            _choice(
              {
                3: 'ERROR и выше',
                2: 'CRITICAL и выше',
                1: 'ALERT и выше',
                0: 'EMERGENCY',
                4: 'WARNING и выше',
              },
              prefs.level,
              (v) => prefs.level = v,
            ),
            _choice(
              {
                '': 'Все серверы',
                for (final p in profiles.values) p.profileId: p.displayName,
              },
              prefs.server ?? '',
              (v) {
                prefs.server = v == '' ? null : v;
                prefs.source = null;
              },
            ),
            _choice(
              {'': 'Все источники', ...sources},
              prefs.source ?? '',
              (v) => prefs.source = v == '' ? null : v,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (groups.isEmpty)
          const Text('В доступных журналах нет записей по этим условиям')
        else
          DeckCollection<EventGroup>(
            key: const PageStorageKey('overview-events'),
            rows: groups,
            idOf: (g) => '${g.source.sourceId}:${g.latest.id}',
            fitContent: true,
            maxBodyHeight: 400,
            columns: [
              DeckColumn(
                id: 'time',
                label: 'Получено',
                minimumWidth: 104,
                value: (g) =>
                    DateTime.fromMillisecondsSinceEpoch(g.latest.receivedAt)
                        .toString()
                        .substring(11, 19),
              ),
              DeckColumn(
                id: 'level',
                label: 'Уровень',
                minimumWidth: 132,
                value: (g) => g.level.name,
                builder: (_, g) => DeckStatus(
                  label: g.level.name.toUpperCase(),
                  tone: g.level == EventLevel.warning
                      ? DeckTone.warning
                      : DeckTone.error,
                ),
              ),
              DeckColumn(
                id: 'profile',
                label: 'Сервер',
                value: (g) => profiles[g.source.profileId]!.displayName,
                builder: (_, g) => InkWell(
                  onTap: () => panel._selectServer(
                    g.source.profileId,
                    section: _ServerSection.software,
                  ),
                  child: Text(profiles[g.source.profileId]!.displayName),
                ),
              ),
              DeckColumn(
                id: 'source',
                label: 'Источник',
                value: (g) => g.source.name,
                builder: (_, g) => InkWell(
                  onTap: () => _event(g),
                  child: Text(
                    g.source.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              DeckColumn(
                id: 'message',
                label: 'Сообщение',
                minimumWidth: 215,
                value: (g) => g.latest.text,
                builder: (_, g) => InkWell(
                  onTap: () => _event(g),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          g.latest.truncated
                              ? '[Усечено] ${g.latest.text}'
                              : g.latest.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (g.count > 1) Text(' ×${g.count}'),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (panel._mobile) return _mobileContent();
    final owner = config.journals;
    return owner == null
        ? _content()
        : ListenableBuilder(listenable: owner, builder: (_, _) => _content());
  }

  Widget _history(ProfileView profile, MonitoringOwner monitor) {
    final end = monitor.historyUtcNow;
    final cutoff = end - 300000;
    final points = monitor
        .history(profile.profileId, profile.connectionRevision)
        .where((p) => p.utcMs > cutoff && p.utcMs <= end)
        .toList();
    // Paused owners need not emit a notification as a point leaves this window.
    if (points.isNotEmpty) {
      final first = points.map((p) => p.utcMs).reduce((a, b) => a < b ? a : b);
      _chartExpiry = Timer(
        Duration(milliseconds: first - cutoff),
        () => setState(() {}),
      );
    }
    return DeckSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeckSectionHeader(
            title: profile.displayName,
            trailing: IconButton(
              tooltip: 'Закрыть графики',
              onPressed: () => setState(() => prefs.chart = null),
              icon: const Icon(Icons.close),
            ),
          ),
          DeckHistory(
            points: HistoryCodec.chart(points),
            periodLabel: 'Последние 5 минут',
            quality: points.isEmpty
                ? 'empty'
                : points.any(
                    (p) => p.cpu == null || p.memory == null || p.disk == null,
                  )
                ? 'incomplete'
                : 'known',
            stale: !monitor
                .snapshot(profile.profileId)
                .readings
                .values
                .any((r) => r.isFresh(monitor.now)),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    _chartExpiry?.cancel();
    final rows = config.controller.items.map(_row).toList();
    final profiles = {for (final r in rows) r.id: r.profile};
    final online = rows.where((r) => r.online).length,
        attention = rows.where((r) => r.rank < 2).length;
    final owner = config.journals;
    final events = OverviewEvents(owner?.now ?? 0);
    final inputs = owner?.overview() ?? [];
    final covered = <String>{}, partial = <String>{};
    if (!profiles.containsKey(prefs.server)) prefs.server = null;
    final sources = <String, String>{};
    for (final input in inputs) {
      final s = input.source;
      if (profiles[s.profileId]?.connectionRevision != s.connectionRevision)
        continue;
      covered.add(s.profileId);
      if (input.incomplete) partial.add(s.profileId);
      if (prefs.server == null || prefs.server == s.profileId)
        sources[s.sourceId] = s.name;
    }
    if (!sources.containsKey(prefs.source)) prefs.source = null;
    for (final input in inputs) {
      final s = input.source;
      if (profiles[s.profileId]?.connectionRevision == s.connectionRevision) {
        events.add(
          s,
          input.entries,
          minutes: prefs.minutes,
          profileId: prefs.server,
          sourceId: prefs.source,
          level: prefs.level,
          paused: prefs.paused,
        );
      }
    }
    final failed = owner == null || owner.error != null;
    final summary = events.summary(
      failed: failed,
      sourcesCovered: covered.length,
      incomplete: partial.length,
      total: rows.length,
    );
    final coverage = summary.coverage;
    final active = config.monitoring?.active == true;
    final colors = Theme.of(context).extension<BrandColors>()!;
    final total = rows.length;
    final healthy = rows.where((r) => r.online && r.rank >= 2).length;
    final rest = total - healthy - attention;
    final distribution =
        'Всего серверов: $total\nОнлайн без предупреждений: $healthy · Требуют внимания: $attention · Остальные: $rest';
    final connected = 'Онлайн: $online из $total';
    final warning = 'Требуют внимания: $attention из $total';
    final unavailable = failed || covered.isEmpty;
    final errorLabel = unavailable && events.errors == 0
        ? coverage
        : 'Ошибок за час: ${events.errors}\nПо 5 минут, от старых к новым: ${events.errorCounts.join(' · ')}\n$coverage';
    final tiles = [
      _tile(
        'Всего серверов',
        distribution,
        '$total',
        DeckShareRing(
          icon: Icons.dns_outlined,
          label: distribution,
          parts: [
            (count: healthy, color: colors['available']),
            (count: attention, color: colors['warning']),
            (count: rest, color: colors['muted']),
          ],
        ),
        () => setState(() => prefs.scope = _Scope.all),
        selected: prefs.scope == _Scope.all,
      ),
      _tile(
        'Онлайн',
        connected,
        '$online из $total',
        Icon(
          Icons.power_outlined,
          color: colors[online > 0 ? 'available' : 'muted'],
          size: 26,
        ),
        () => setState(() => prefs.scope = _Scope.online),
        selected: prefs.scope == _Scope.online,
      ),
      _tile(
        'Требуют внимания',
        warning,
        '$attention',
        Icon(
          attention > 0
              ? Icons.warning_amber_rounded
              : Icons.check_circle_outline,
          color: colors[attention > 0 ? 'warning' : 'available'],
          size: 26,
        ),
        () => setState(() => prefs.scope = _Scope.attention),
        selected: prefs.scope == _Scope.attention,
      ),
      _tile(
        'Ошибок за час',
        errorLabel,
        unavailable && events.errors == 0 ? 'Нет данных' : '${events.errors}',
        summary.emptyLabel != null
            ? DeckStatus(
                iconOnly: true,
                label: summary.emptyLabel!,
                tone: unavailable
                    ? DeckTone.unknown
                    : partial.isNotEmpty || covered.length < total
                    ? DeckTone.warning
                    : DeckTone.available,
              )
            : Column(
                children: [
                  DeckCountBars(
                    counts: events.errorCounts,
                    label: errorLabel,
                    color: colors['error'],
                  ),
                  if (failed)
                    const DeckStatus(
                      label: 'Неполные данные',
                      iconOnly: true,
                      tone: DeckTone.warning,
                    ),
                ],
              ),
        _showErrors,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckSectionHeader(
          title: 'Обзор',
          trailing: DeckStatus(
            label: active
                ? 'Мониторинг активен'
                : config.monitoring == null
                ? 'Мониторинг недоступен'
                : 'Мониторинг на паузе',
            tone: active ? DeckTone.available : DeckTone.neutral,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, box) {
            final n = box.maxWidth >= 860
                ? 4
                : box.maxWidth >= 430
                ? 2
                : 1;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final tile in tiles)
                  SizedBox(
                    width: (box.maxWidth - 10 * (n - 1)) / n,
                    child: tile,
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        DeckSectionHeader(
          title: 'Нагрузка на серверы',
          description: 'За 5 минут · RAM и диск до 100 % · Вход и выход в байтах в секунду',
          trailing: _choice(
            {
              'state': 'По состоянию',
              'name': 'По имени',
              for (final k in MetricKind.values) k.name: 'По ${k.label}',
              if (config.monitoring != null) ...{
                'rx': 'По входящему трафику',
                'tx': 'По исходящему трафику',
              },
            },
            config.monitoring == null &&
                    {'rx', 'tx'}.contains(prefs.sort?.column)
                ? 'state'
                : prefs.sort?.column ?? 'state',
            (v) => prefs.sort = DeckSort(
              v,
              v == 'name' || v == 'state'
                  ? DeckSortDirection.ascending
                  : DeckSortDirection.descending,
            ),
          ),
        ),
        _table(rows),
        if (config.monitoring != null && profiles[prefs.chart] != null)
          _history(profiles[prefs.chart]!, config.monitoring!),
        const SizedBox(height: 20),
        _events(events, profiles, sources, coverage),
      ],
    );
  }
}
