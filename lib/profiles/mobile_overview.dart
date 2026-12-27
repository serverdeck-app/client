part of 'profile_view.dart';

/// Android has connection and trust observations, but no desktop collector.
class _MobileOverview extends StatelessWidget {
  const _MobileOverview({required this.panel});
  final _ProfileViewPanelState panel;

  @override
  Widget build(BuildContext context) {
    final config = panel.widget, c = config.controller;
    final colors = Theme.of(context).extension<BrandColors>()!;
    final attention = <ProfileView>[],
        connected = <ProfileView>[],
        other = <ProfileView>[];
    var online = 0;
    for (final profile in c.items) {
      final status = panel._rowStatus(profile);
      final active =
          c.connections[profile.profileId]?.state == ConnectionState.connected;
      if (active) online++;
      if (status.tone == DeckTone.warning || status.tone == DeckTone.error) {
        attention.add(profile);
      } else if (active) {
        connected.add(profile);
      } else {
        other.add(profile);
      }
    }
    final quick = attention.followedBy(connected).followedBy(other).take(5);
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
        Expanded(
          child: RefreshIndicator(
            onRefresh: c.refresh,
            child: ListView(
              key: PageStorageKey(('mobile-overview', panel._overview)),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(top: 12, bottom: 24),
              children: [
                const DeckSectionHeader(title: 'Обзор'),
                const SizedBox(height: 12),
                ?config.runtimeNotice,
                if (c.error != null) panel._error(c),
                if (c.loading && c.items.isEmpty)
                  const DeckStatus(label: 'Загружаем серверы', pending: true)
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
                              (count: other.length, color: colors['muted']),
                            ],
                          ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Всего серверов: ${c.items.length}',
                                style: Theme.of(context).textTheme.titleMedium,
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
                                  label: 'Состояния могут быть устаревшими',
                                  tone: DeckTone.warning,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  DeckSectionHeader(
                    title: 'Быстрый доступ',
                    trailing: DeckButton(
                      onPressed: openServers,
                      child: const Text('Все серверы'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final p in quick) panel._server(p, c),
                ],
                const SizedBox(height: 12),
                DeckButton(
                  kind: DeckButtonKind.primary,
                  onPressed: c.pending ? null : () => panel._edit(),
                  child: const Text('Добавить сервер'),
                ),
                if (config.applicationStatus != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: config.applicationStatus,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MobileServersDrawer extends StatelessWidget {
  const _MobileServersDrawer({required this.panel});
  final _ProfileViewPanelState panel;

  @override
  Widget build(BuildContext context) {
    final c = panel.widget.controller;
    final query = panel._query.toLowerCase();
    final rows = c.items
        .where(
          (p) => '${p.displayName} ${p.host} ${p.username}'
              .toLowerCase()
              .contains(query),
        )
        .toList();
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
                      onChanged: panel._changeQuery,
                    ),
                    const SizedBox(height: 12),
                    DeckButton(
                      onPressed: c.pending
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
                    else if (c.error == null && c.items.isEmpty)
                      const Text('Серверов пока нет')
                    else if (c.items.isNotEmpty && rows.isEmpty)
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
