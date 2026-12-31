part of 'profile_view.dart';

/// Use the same readings, thresholds, traffic scale and chart builders as desktop.
extension _MobileOverview on _OverviewBody {
  Widget _mobileContent() {
    final c = config.controller;
    final colors = Theme.of(context).extension<BrandColors>()!;
    final rows = c.items.map(_row).toList();
    final online = rows.where((r) => r.online).length;
    final connected = rows.where((r) => r.online && r.rank >= 2);
    final attention = rows.where((r) => r.rank < 2);
    final other = rows.where((r) => !r.online && r.rank >= 2);
    final monitor = config.monitoring;
    final showRows = monitor != null && c.error == null && rows.isNotEmpty;
    void openServers() => Scaffold.of(context).openDrawer();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Открыть меню серверов',
              onPressed: openServers,
              icon: const Icon(Icons.menu),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Image.asset(
                  BrandAssets.logo(Theme.of(context).brightness),
                  height: 32,
                  semanticLabel: 'ServerDeck',
                ),
              ),
            ),
            IconButton(
              tooltip: 'Настройки приложения',
              onPressed: config.onApplicationSettings == null
                  ? null
                  : panel._applicationSettings,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        DeckSectionHeader(
          title: 'Обзор',
          trailing: DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: c.canCreate ? () => panel._edit() : null,
            child: const Text('Добавить сервер'),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: c.refresh,
            child: CustomScrollView(
              key: PageStorageKey(('mobile-overview', panel._overview)),
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (config.monitoring case final monitor?)
                        MonitoringControls(owner: monitor),
                      const SizedBox(height: 12),
                      ?config.runtimeNotice,
                      if (c.error != null) panel._error(c),
                      if (c.loading && c.items.isEmpty)
                        const DeckStatus(
                          label: 'Загружаем серверы',
                          pending: true,
                        )
                      else if (c.items.isEmpty && c.error == null)
                        const DeckNotice(
                          title: 'Серверов пока нет',
                          tone: DeckTone.neutral,
                          message: 'Добавьте SSH-профиль. Список программ можно вести без подключения.',
                        )
                      else if (c.items.isNotEmpty) ...[
                        DeckSurface(
                          child: Row(
                            children: [
                              if (c.error == null)
                                DeckShareRing(
                                  icon: Icons.dns_outlined,
                                  label:
                                      'Онлайн без предупреждений: ${connected.length}. Требуют внимания: ${attention.length}. Остальные: ${other.length}.',
                                  parts: [
                                    (
                                      count: connected.length,
                                      color: colors['available'],
                                    ),
                                    (
                                      count: attention.length,
                                      color: colors['warning'],
                                    ),
                                    (
                                      count: other.length,
                                      color: colors['muted'],
                                    ),
                                  ],
                                ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Всего серверов: ${c.items.length}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    const SizedBox(height: 8),
                                    if (c.error == null) ...[
                                      DeckStatus(
                                        label: 'Онлайн: $online',
                                        tone: online > 0
                                            ? DeckTone.available
                                            : DeckTone.neutral,
                                      ),
                                      DeckStatus(
                                        label:
                                            'Требуют внимания: ${attention.length}',
                                        tone: attention.isEmpty
                                            ? DeckTone.neutral
                                            : DeckTone.warning,
                                      ),
                                    ] else
                                      const DeckStatus(
                                        label:
                                            'Состояния могут быть устаревшими',
                                        tone: DeckTone.warning,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        DeckSectionHeader(
                          title: 'Нагрузка за 5 минут',
                          trailing: DeckButton(
                            onPressed: openServers,
                            child: const Text('Все серверы'),
                          ),
                        ),
                        if (showRows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: _columns(
                              Text(
                                'Сервер',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              [
                                for (final label in [
                                  'CPU',
                                  'RAM',
                                  'Диск',
                                  'Вход',
                                  'Выход',
                                ])
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                if (showRows)
                  SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, index) => _mobileRow(rows[index], monitor),
                  ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 24),
                    child: config.applicationStatus,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _columns(Widget server, List<Widget> values) => Row(
    children: [
      Expanded(flex: 5, child: server),
      for (final value in values)
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: value,
          ),
        ),
    ],
  );

  Widget _mobileRow(_ServerRow row, MonitoringOwner monitor) {
    final profile = row.profile;
    final end = monitor.historyUtcNow;
    final points = row.readings.isEmpty
        ? const <HistoryPoint>[]
        : monitor
              .history(row.id, profile.connectionRevision)
              .where((p) => p.utcMs > end - 300000 && p.utcMs <= end)
              .toList();
    final trafficEnd = monitor.now.inMilliseconds;
    final target = '${profile.username}@${profile.host}:${profile.port}';
    return InkWell(
      key: ValueKey(row.id),
      onTap: () => _open(row, _ServerSection.monitoring),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: _columns(
              Tooltip(
                message: '${profile.displayName} · $target · ${row.label}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      target,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              [
                for (final kind in MetricKind.values)
                  _metric(row, kind, points, end, 100),
                for (final incoming in [true, false])
                  _traffic(row, incoming, trafficEnd),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: DeckStatus(label: row.label, tone: row.tone),
          ),
          if (row.traffic.isEmpty &&
              row.online &&
              monitor.waitingForTraffic(row.id, profile.connectionRevision))
            const Text('Для скорости сети нужны два свежих замера.')
          else if (row.traffic.isEmpty && row.readings.isNotEmpty)
            const Text(
              'Скорость сети недоступна. Нет свежих сетевых счётчиков.',
            ),
        ],
      ),
    );
  }
}

class _MobileServersDrawer extends StatelessWidget {
  const _MobileServersDrawer({required this.panel});
  final _ProfileViewPanelState panel;

  @override
  Widget build(BuildContext context) {
    final c = panel.widget.controller;
    final rows = c.visibleProfiles;
    void close() {
      FocusManager.instance.primaryFocus?.unfocus();
      Scaffold.of(context).closeDrawer();
    }

    return Drawer(
      semanticLabel: 'Серверы',
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: CustomScrollView(
            key: PageStorageKey(('mobile-servers', panel._overview)),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: DeckSectionHeader(title: 'Серверы'),
                        ),
                        IconButton(
                          tooltip: 'Закрыть меню',
                          onPressed: close,
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                    DeckListItem(
                      compact: true,
                      title: 'Обзор',
                      leading: const Icon(Icons.dashboard_outlined),
                      onTap: close,
                    ),
                    const SizedBox(height: 12),
                    DeckSearch(
                      controller: panel._search,
                      label: 'Имя, хост или пользователь',
                      onChanged: c.setQuery,
                    ),
                    panel._catalogTools(c, rows.length),
                    const SizedBox(height: 12),
                    DeckButton(
                      onPressed: !c.canCreate
                          ? null
                          : () {
                              close();
                              unawaited(panel._edit());
                            },
                      child: const Text('Добавить сервер'),
                    ),
                    if (panel.widget.onApplicationSettings != null)
                      DeckButton(
                        onPressed: () {
                          close();
                          unawaited(panel._applicationSettings());
                        },
                        child: const Text('Настройки приложения'),
                      ),
                    const SizedBox(height: 12),
                    if (c.error != null) panel._error(c),
                    if (c.loading && c.items.isEmpty)
                      const DeckStatus(
                        label: 'Загружаем серверы',
                        pending: true,
                      )
                    else if (c.error == null &&
                        c.catalogError == null &&
                        c.items.isEmpty)
                      const Text('Серверов пока нет')
                    else if (c.catalogError == null &&
                        c.items.isNotEmpty &&
                        rows.isEmpty)
                      const Text('Серверы не найдены'),
                  ],
                ),
              ),
              SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (_, i) =>
                    panel._server(rows[i], c, beforeSelect: close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
