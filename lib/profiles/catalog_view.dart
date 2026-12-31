part of 'profile_view.dart';

const _staleCatalog =
    'Данные изменились. Закройте окно и проверьте список заново.';
const _keepGroup = 'keep';
const _allGroups = 'all';
const _ungrouped = 'ungrouped';

enum _CatalogEditor { group, tag, assignment }

extension _CatalogPanel on _ProfileViewPanelState {
  Future<void> _catalogDialog(
    CatalogSnapshot snapshot,
    WidgetBuilder builder,
  ) async {
    final c = widget.controller;
    final admission = c.updateActivity?.pendingAdmission;
    if (admission != null && !await admission) return;
    if (!mounted ||
        c != widget.controller ||
        c.pending ||
        !c.currentCatalog(snapshot))
      return;
    final release = c.updateActivity?.begin(UpdateBlocker.dialog);
    try {
      await _showOwnedDialog<void>(
        builder: builder,
        barrierDismissible: false,
        catalog: true,
      );
    } finally {
      release?.call();
    }
  }

  Future<void> _editCatalog(
    CatalogSnapshot snapshot,
    _CatalogEditor editor, {
    String? id,
    Set<String> profiles = const {},
  }) => _catalogDialog(
    snapshot,
    (_) => _CatalogForm(
      controller: widget.controller,
      snapshot: snapshot,
      editor: editor,
      id: id,
      profiles: profiles,
    ),
  );

  List<Widget> _catalogDetails(CatalogSnapshot snapshot, String profileId) {
    final catalog = snapshot.catalog;
    final member = catalog.members[profileId];
    final tags = [
      for (final tag in catalog.sortedTags)
        if (member?.tagIds.contains(tag.id) == true) tag.name,
    ];
    return [
      DeckKeyValue(label: 'Группа', value: catalog.groupPath(member?.groupId)),
      DeckKeyValue(
        label: 'Теги',
        value: tags.isEmpty ? 'Без тегов' : tags.join(', '),
      ),
      if (!catalog.isEmpty)
        DeckButton(
          onPressed: widget.controller.pending
              ? null
              : () => _editCatalog(
                  snapshot,
                  _CatalogEditor.assignment,
                  profiles: {profileId},
                ),
          child: const Text('Изменить группу и теги'),
        ),
    ];
  }

  Widget _catalogTools(ProfileController c, int count) {
    if (c.catalogOperations == null) return const SizedBox.shrink();
    final snapshot = c.catalogSnapshot;
    if (snapshot == null) {
      if (c.catalogError == null || c.error != null)
        return const SizedBox.shrink();
      return DeckCollectionState(
        state: DeckDataState.error,
        message: c.catalogError!.code == FailureCode.conflict
            ? 'Список серверов изменился. Обновите каталог.'
            : 'Не удалось прочитать группы и теги. Изменения каталога недоступны.',
        onRetry: c.refresh,
      );
    }
    final catalog = snapshot.catalog;
    final group = c.filterGroupId == null && !c.ungrouped
        ? 'Все'
        : catalog.groupPath(c.filterGroupId);
    final labels = [
      group,
      for (final t in catalog.sortedTags)
        if (c.filterTagIds.contains(t.id)) t.name,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckActions(
          children: [
            IconButton(
              tooltip: 'Фильтры каталога',
              icon: const Icon(Icons.filter_list),
              onPressed: c.pending
                  ? null
                  : () => _catalogDialog(
                      snapshot,
                      (_) => _CatalogFilter(controller: c, snapshot: snapshot),
                    ),
            ),
            IconButton(
              tooltip: 'Группы и теги',
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: c.pending ? null : () => _manageCatalog(c, snapshot),
            ),
            IconButton(
              tooltip: c.selecting ? 'Завершить выбор' : 'Выбрать серверы',
              icon: Icon(c.selecting ? Icons.close : Icons.checklist),
              onPressed: c.pending || catalog.isEmpty || count == 0
                  ? null
                  : () => c.clearSelection(start: !c.selecting),
            ),
          ],
        ),
        Text(labels.join(' · ')),
        Text('Показано $count из ${c.items.length}'),
        if (c.filtered)
          DeckButton(
            kind: DeckButtonKind.text,
            onPressed: c.resetFilters,
            child: const Text('Сбросить фильтры'),
          ),
        if (c.catalogNotice case final message?)
          DeckNotice(
            message: message,
            actions: [
              DeckButton(
                onPressed: c.clearSelection,
                child: const Text('Понятно'),
              ),
            ],
          ),
        if (c.selecting)
          DeckSelectionBar(
            count: c.bulkIds.length,
            onClear: c.pending ? null : c.clearSelection,
            actions: [
              DeckButton(
                onPressed: c.pending ? null : c.selectAllVisible,
                child: const Text('Выбрать все'),
              ),
              DeckButton(
                onPressed: c.pending || c.bulkIds.isEmpty
                    ? null
                    : () => _editCatalog(
                        snapshot,
                        _CatalogEditor.assignment,
                        profiles: c.bulkIds,
                      ),
                child: const Text('Назначить'),
              ),
            ],
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _manageCatalog(ProfileController c, CatalogSnapshot opening) =>
      _catalogDialog(
        opening,
        (context) => ListenableBuilder(
          listenable: c,
          builder: (_, _) {
            final current = c.catalogSnapshot;
            if (current == null || !current.sameAccount(opening)) {
              return DeckDialogLayout(
                title: 'Группы и теги',
                child: const DeckNotice(message: _staleCatalog),
                actions: [_cancel(context, 'Закрыть')],
              );
            }
            final catalog = current.catalog;
            final counts = <String, int>{}, tagCounts = <String, int>{};
            for (final m in catalog.members.values) {
              for (final group in catalog.path(m.groupId)) {
                counts.update(group.id, (n) => n + 1, ifAbsent: () => 1);
              }
              for (final tag in m.tagIds) {
                tagCounts.update(tag, (n) => n + 1, ifAbsent: () => 1);
              }
            }
            void edit(_CatalogEditor editor, [String? id]) {
              unawaited(_editCatalog(current, editor, id: id));
            }

            return DeckDialogLayout(
              title: 'Группы и теги',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeckActions(
                    children: [
                      DeckButton(
                        onPressed: c.pending
                            ? null
                            : () => edit(_CatalogEditor.group),
                        child: const Text('Новая группа'),
                      ),
                      DeckButton(
                        onPressed: c.pending
                            ? null
                            : () => edit(_CatalogEditor.tag),
                        child: const Text('Новый тег'),
                      ),
                    ],
                  ),
                  const DeckSectionHeader(title: 'Группы'),
                  if (catalog.groups.isEmpty) const Text('Групп пока нет'),
                  for (final g in catalog.sortedGroups)
                    DeckListItem(
                      title: catalog.groupPath(g.id),
                      compact: true,
                      description: 'Серверов в ветви: ${counts[g.id] ?? 0}',
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: c.pending
                          ? null
                          : () => edit(_CatalogEditor.group, g.id),
                    ),
                  const DeckSectionHeader(title: 'Теги'),
                  if (catalog.tags.isEmpty) const Text('Тегов пока нет'),
                  for (final t in catalog.sortedTags)
                    DeckListItem(
                      title: t.name,
                      compact: true,
                      description: 'Серверов: ${tagCounts[t.id] ?? 0}',
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: c.pending
                          ? null
                          : () => edit(_CatalogEditor.tag, t.id),
                    ),
                ],
              ),
              actions: [_cancel(context, 'Закрыть')],
            );
          },
        ),
      );
}

Widget _cancel(BuildContext context, [String label = 'Отмена']) =>
    DeckButton(onPressed: () => Navigator.pop(context), child: Text(label));

class _CatalogFilter extends StatefulWidget {
  const _CatalogFilter({required this.controller, required this.snapshot});
  final ProfileController controller;
  final CatalogSnapshot snapshot;

  @override
  State<_CatalogFilter> createState() => _CatalogFilterState();
}

class _CatalogFilterState extends State<_CatalogFilter> {
  ServerCatalog get catalog => widget.snapshot.catalog;
  late String _group =
      widget.controller.filterGroupId ??
      (widget.controller.ungrouped ? _ungrouped : _allGroups);
  late final _tags = {...widget.controller.filterTagIds};
  late Set<String> _expanded = {
    for (final g in catalog.path(widget.controller.filterGroupId)) g.id,
  };

  List<DeckPathNode> _nodes(String? parentId) => [
    for (final g in catalog.sortedGroups)
      if (g.parentId == parentId)
        DeckPathNode(id: g.id, label: g.name, children: _nodes(g.id)),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (_, _) {
      final current = widget.controller.currentCatalog(widget.snapshot);
      final groupId = catalog.groups.containsKey(_group) ? _group : null;
      return DeckDialogLayout(
        title: 'Фильтры каталога',
        child: !current
            ? const DeckNotice(message: _staleCatalog)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DeckPathTree(
                    path: [
                      _group == _allGroups ? 'Все' : catalog.groupPath(groupId),
                    ],
                    nodes: [
                      const DeckPathNode(id: _allGroups, label: 'Все'),
                      const DeckPathNode(id: _ungrouped, label: 'Без группы'),
                      ..._nodes(null),
                    ],
                    selectedId: _group,
                    expandedIds: _expanded,
                    onExpansionChanged: (ids) =>
                        setState(() => _expanded = ids),
                    onSelected: (id) => setState(() => _group = id),
                  ),
                  if (catalog.tags.isNotEmpty) ...[
                    const DeckSectionHeader(title: 'Все выбранные теги'),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final t in catalog.sortedTags)
                          FilterChip(
                            selected: _tags.contains(t.id),
                            label: Text(t.name),
                            onSelected: (value) => setState(() {
                              if (value) {
                                _tags.add(t.id);
                              } else {
                                _tags.remove(t.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
        actions: [
          _cancel(context),
          DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: !current
                ? null
                : () {
                    widget.controller.setFilters(
                      groupId: groupId,
                      ungrouped: _group == _ungrouped,
                      tagIds: _tags,
                    );
                    Navigator.pop(context);
                  },
            child: const Text('Применить'),
          ),
        ],
      );
    },
  );
}

class _CatalogForm extends StatefulWidget {
  const _CatalogForm({
    required this.controller,
    required this.snapshot,
    required this.editor,
    required this.id,
    required this.profiles,
  });
  final ProfileController controller;
  final CatalogSnapshot snapshot;
  final _CatalogEditor editor;
  final String? id;
  final Set<String> profiles;

  @override
  State<_CatalogForm> createState() => _CatalogFormState();
}

class _CatalogFormState extends State<_CatalogForm> {
  ServerCatalog get _catalog => widget.snapshot.catalog;
  bool get _group => widget.editor == _CatalogEditor.group;
  bool get _assignment => widget.editor == _CatalogEditor.assignment;
  CatalogGroup? get _existing => _catalog.groups[widget.id];
  late String _name = _group
      ? _existing?.name ?? ''
      : _catalog.tags[widget.id]?.name ?? '';
  late String _username = _existing?.username ?? '';
  late String _port = _existing?.port?.toString() ?? '';
  late String _parent = _assignment
      ? _keepGroup
      : _existing?.parentId ?? _ungrouped;
  late final _excluded = !_group || widget.id == null
      ? <String>{}
      : _catalog.subtree(widget.id!);
  final _add = <String>{}, _remove = <String>{};
  bool _deleting = false, _saving = false;
  String? _error;
  CatalogRequest? _request;

  String get _title => switch (widget.editor) {
    _CatalogEditor.group =>
      widget.id == null ? 'Новая группа' : 'Изменить группу',
    _CatalogEditor.tag => widget.id == null ? 'Новый тег' : 'Изменить тег',
    _CatalogEditor.assignment => 'Группа и теги',
  };

  CatalogChange _change() {
    final id = widget.id;
    if (_deleting) {
      return _group
          ? RemoveGroup(id!, confirmed: true)
          : RemoveTag(id!, confirmed: true);
    }
    final groupId = _catalog.groups.containsKey(_parent) ? _parent : null;
    if (_assignment) {
      return AssignProfiles(
        profileIds: widget.profiles,
        replaceGroup: _parent != _keepGroup,
        groupId: groupId,
        add: _add,
        remove: _remove,
      );
    }
    if (!_group) return SaveTag(id: id, name: _name);
    final port = _port.isEmpty ? null : int.tryParse(_port, radix: 10);
    if (_port.isNotEmpty &&
        (port == null ||
            port < 1 ||
            port > 65535 ||
            !RegExp(r'^[0-9]+$').hasMatch(_port))) {
      throw const OperationFailure(
        FailureCode.invalidArgument,
        field: OperationField.port,
      );
    }
    return SaveGroup(
      id: id,
      name: _name,
      parentId: groupId,
      username: _username.isEmpty ? null : _username,
      port: port,
    );
  }

  String _reason(OperationFailure failure) => switch (failure.code) {
    FailureCode.invalidArgument when failure.field == OperationField.port =>
      'Укажите порт от 1 до 65535 или оставьте поле пустым.',
    FailureCode.invalidArgument when failure.field == OperationField.username =>
      'Укажите до 255 символов без пробелов или оставьте пользователя пустым.',
    FailureCode.invalidArgument =>
      _group
          ? 'Проверьте название группы. Имена «Все» и «Без группы» зарезервированы.'
          : 'Проверьте название тега.',
    FailureCode.conflict =>
      'Такое имя уже занято или список изменился. Проверьте данные.',
    FailureCode.resourceExhausted =>
      _assignment
          ? 'У сервера может быть до 16 тегов. Проверьте также размер каталога.'
          : 'Достигнут предел каталога. Допустимо до 128 групп, 4 уровней и 256 тегов.',
    FailureCode.storageUnavailable => 'Не удалось подтвердить сохранение. Закройте окно и проверьте данные перед повтором.',
    FailureCode.shuttingDown => 'Приложение завершает работу.',
    FailureCode.authRequired ||
    FailureCode.accessRevoked => 'Доступ к каталогу закрыт.',
    _ => OperationPresentation.of(failure).message,
  };

  Future<void> _save() async {
    if (_saving || !widget.controller.currentCatalog(widget.snapshot)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    OperationFailure? failure;
    try {
      final change = _change();
      final request = _request = widget.snapshot.request();
      failure = await widget.controller.changeCatalog(request, change);
    } on OperationFailure catch (e) {
      failure = e;
    } finally {
      _request = null;
    }
    if (!mounted) return;
    if (failure == null) {
      if (ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = false;
      _error = _reason(failure!);
    });
  }

  Widget _groupField() => DropdownButtonFormField<String>(
    initialValue: _parent,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: _assignment ? 'Группа' : 'Родительская группа',
    ),
    items: [
      if (_assignment)
        const DropdownMenuItem(
          value: _keepGroup,
          child: Text('Оставить группу'),
        ),
      DropdownMenuItem(
        value: _ungrouped,
        child: Text(_assignment ? 'Без группы' : 'Без родителя'),
      ),
      for (final g in _catalog.sortedGroups)
        if (!_excluded.contains(g.id))
          DropdownMenuItem(value: g.id, child: Text(_catalog.groupPath(g.id))),
    ],
    onChanged: _saving ? null : (value) => setState(() => _parent = value!),
  );

  Widget _fields() => DeckFormSection(
    title: _group ? 'Параметры группы' : 'Параметры тега',
    children: [
      DeckTextField(
        label: 'Название',
        helper: _group ? 'До 64 символов без /' : 'До 32 символов без /',
        initialValue: _name,
        enabled: !_saving,
        onChanged: (value) => _name = value,
      ),
      if (_group) ...[
        _groupField(),
        const Text(
          'Подсказки для новых серверов. Пустое поле наследуется от родителя.',
        ),
        DeckTextField(
          label: 'Пользователь SSH',
          initialValue: _username,
          enabled: !_saving,
          onChanged: (value) => _username = value,
        ),
        DeckTextField(
          label: 'Порт SSH',
          initialValue: _port,
          keyboardType: TextInputType.number,
          enabled: !_saving,
          onChanged: (value) => _port = value,
        ),
        if (_excluded.length > 1)
          const DeckNotice(
            message: 'Чтобы удалить эту группу, сначала переместите дочерние группы.',
          ),
      ],
    ],
  );

  Widget _assignmentFields() => DeckFormSection(
    title: 'Выбрано серверов: ${widget.profiles.length}',
    description: 'Сохранённые реквизиты SSH не изменятся.',
    children: [
      if (_catalog.groups.isNotEmpty) _groupField(),
      if (_catalog.tags.isNotEmpty) ...[
        const Text(
          'Остальные теги сохранятся. У каждого сервера может быть до 16 тегов.',
        ),
        _tagChanges('Добавить теги', _add),
        _tagChanges('Снять теги', _remove),
      ],
    ],
  );

  Widget _tagChanges(String label, Set<String> selected) => DeckFormSection(
    title: label,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final tag in _catalog.sortedTags)
            FilterChip(
              label: Text(tag.name),
              selected: selected.contains(tag.id),
              onSelected: _saving
                  ? null
                  : (enabled) => setState(() {
                      _add.remove(tag.id);
                      _remove.remove(tag.id);
                      if (enabled) selected.add(tag.id);
                    }),
            ),
        ],
      ),
    ],
  );

  Widget _confirmation() {
    final count = _catalog.members.values
        .where(
          (m) => _group ? m.groupId == widget.id : m.tagIds.contains(widget.id),
        )
        .length;
    final target = _group
        ? _catalog.groupPath(widget.id)
        : _catalog.tags[widget.id]!.name;
    return DeckNotice(
      title: 'Удалить «$target»?',
      message: _group
          ? 'Серверов в группе: $count. Они останутся без группы и сохранят свои теги.'
          : 'Серверов с этим тегом: $count. Остальные теги и группы сохранятся.',
      nextStep: 'Серверы и подключения сохранятся.',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (_, _) {
      final current = widget.controller.currentCatalog(widget.snapshot);
      final blocked = _saving || widget.controller.pending;
      return PopScope(
        canPop: !_saving,
        child: DeckDialogLayout(
          title: _deleting
              ? (_group ? 'Удаление группы' : 'Удаление тега')
              : _title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!current && !_saving)
                const DeckNotice(message: _staleCatalog)
              else if (_deleting)
                _confirmation()
              else if (_assignment)
                _assignmentFields()
              else
                _fields(),
              if (_error case final message?)
                DeckNotice(message: message, tone: DeckTone.error),
            ],
          ),
          actions: [
            if (!_saving) _cancel(context),
            if (current &&
                !_deleting &&
                widget.id != null &&
                _excluded.length <= 1)
              DeckButton(
                kind: DeckButtonKind.danger,
                onPressed: blocked
                    ? null
                    : () => setState(() {
                        _deleting = true;
                        _error = null;
                      }),
                child: const Text('Удалить'),
              ),
            if (current)
              DeckButton(
                kind: _deleting
                    ? DeckButtonKind.danger
                    : DeckButtonKind.primary,
                pending: _saving,
                onPressed: blocked ? null : _save,
                child: Text(_deleting ? 'Подтвердить удаление' : 'Сохранить'),
              ),
          ],
        ),
      );
    },
  );

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }
}
