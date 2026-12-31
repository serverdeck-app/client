import 'package:flutter/material.dart';

import '../ui/deck_components.dart';
import 'catalog.dart';

/// One explicit placement for new profiles. Existing profiles are organized
/// separately, without resubmitting credentials or changing the SSH endpoint.
class CatalogPlacement extends StatelessWidget {
  const CatalogPlacement({
    super.key,
    required this.catalog,
    required this.groupId,
    required this.tagIds,
    required this.onGroup,
    required this.onTags,
    required this.enabled,
  });
  final ServerCatalog catalog;
  final String? groupId;
  final Set<String> tagIds;
  final ValueChanged<String?> onGroup;
  final ValueChanged<Set<String>> onTags;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (catalog.groups.isNotEmpty)
        DropdownButtonFormField<String>(
          key: const ValueKey('placement-group'),
          initialValue: groupId ?? '',
          decoration: const InputDecoration(labelText: 'Группа серверов'),
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('Без группы')),
            for (final group in catalog.sortedGroups)
              DropdownMenuItem(
                value: group.id,
                child: Text(catalog.groupPath(group.id)),
              ),
          ],
          onChanged: !enabled
              ? null
              : (value) => onGroup(value == '' ? null : value),
        ),
      if (catalog.tags.isNotEmpty) ...[
        Text('Теги · ${tagIds.length} из ${ServerCatalog.maxMemberTags}'),
        Wrap(
          spacing: 8,
          children: [
            for (final tag in catalog.sortedTags)
              FilterChip(
                key: ValueKey('placement-tag-${tag.id}'),
                label: Text(tag.name),
                selected: tagIds.contains(tag.id),
                onSelected:
                    !enabled ||
                        !tagIds.contains(tag.id) &&
                            tagIds.length >= ServerCatalog.maxMemberTags
                    ? null
                    : (select) => onTags(
                        select
                            ? {...tagIds, tag.id}
                            : tagIds.difference({tag.id}),
                      ),
              ),
          ],
        ),
      ],
    ],
  );
}

class CatalogSources extends StatelessWidget {
  const CatalogSources({
    super.key,
    required this.catalog,
    required this.defaults,
    this.manualPort = false,
    this.manualUser = false,
  });
  final ServerCatalog catalog;
  final CatalogDefaults defaults;
  final bool manualPort, manualUser;

  String _source(CatalogSource source, String? group, bool manual) => manual
      ? 'Введено вручную'
      : switch (source) {
          CatalogSource.manual => 'Введено вручную',
          CatalogSource.imported => 'Из источника',
          CatalogSource.group => catalog.groupPath(group),
          CatalogSource.fallback => 'Стандартный порт SSH',
          CatalogSource.missing => 'Нужно указать',
        };
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DeckKeyValue(
        label: 'Порт · источник',
        value: _source(defaults.portSource, defaults.portGroupId, manualPort),
      ),
      DeckKeyValue(
        label: 'Пользователь · источник',
        value: _source(
          defaults.usernameSource,
          defaults.usernameGroupId,
          manualUser,
        ),
      ),
    ],
  );
}
