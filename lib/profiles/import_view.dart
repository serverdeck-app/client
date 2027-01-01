import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../domain/error_presentation.dart';
import '../runtime/platform_ports.dart';
import '../ui/deck_components.dart';
import 'catalog_owner.dart';
import 'catalog_placement.dart';

class ImportView extends StatelessWidget {
  const ImportView({super.key, required this.controller});
  final ImportController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      if (c.closed) return const SizedBox.shrink();
      if (c.busy)
        return Column(
          children: [
            const Expanded(
              child: DeckCollectionState(
                state: DeckDataState.loading,
                message: 'Обработка партии…',
              ),
            ),
            DeckButton(onPressed: c.abort, child: const Text('Отменить')),
          ],
        );
      if (c.plan case final plan?) {
        return _ConfirmImport(key: ObjectKey(plan), controller: c, plan: plan);
      }
      return SingleChildScrollView(
        key: ValueKey(('import-preview', c.sourceGeneration)),
        child: DeckFormSection(
          title: 'Источник серверов',
          children: [
            const Text(
              'Выберите конфигурацию OpenSSH или CSV в UTF-8. До 500 серверов и 1 МиБ на файл. Пароли, ключи и доверие из источника не переносятся.',
            ),
            const SelectableText('displayName,host,port,username'),
            DeckActions(
              children: [
                for (final source in CatalogImportSource.values)
                  if (source != CatalogImportSource.putty || c.supportsPutty)
                    DeckButton(
                      onPressed: () => c.load(source),
                      child: Text(source.label),
                    ),
              ],
            ),
            if (c.message case final message?)
              DeckNotice(
                message: message,
                actions: [
                  if (c.stale)
                    DeckButton(
                      onPressed: c.refresh,
                      child: const Text('Обновить список'),
                    ),
                ],
              ),
            if (!c.stale && c.rows.isNotEmpty) ...[
              CatalogPlacement(
                catalog: c.snapshot.catalog,
                groupId: c.groupId,
                tagIds: c.tagIds,
                onGroup: (id) => c.place(id, c.tagIds),
                onTags: (tags) => c.place(c.groupId, tags),
                enabled: true,
              ),
              const Text(
                'Значения ниже заполняют только пропуски в источнике. Для отдельных строк их можно уточнить.',
              ),
              DeckTextField(
                key: const ValueKey('import-user'),
                label: 'Пользователь для пропусков',
                initialValue: c.defaultUser,
                onChanged: (v) =>
                    c.editDefaults(username: v, port: c.defaultPort ?? ''),
              ),
              DeckTextField(
                key: const ValueKey('import-port'),
                label: 'Порт для пропусков',
                initialValue: c.defaultPort,
                keyboardType: TextInputType.number,
                onChanged: (v) =>
                    c.editDefaults(username: c.defaultUser ?? '', port: v),
              ),
              Wrap(
                spacing: 12,
                children: [
                  for (final state in RowState.values)
                    DeckStatus(
                      label:
                          '${state.label} · ${c.rows.where((row) => row.state == state).length}',
                    ),
                ],
              ),
              _Candidates(controller: c),
              if (c.capacity == 0)
                const DeckNotice(message: 'Достигнут предел в 1000 профилей.')
              else ...[
                DeckSelectionBar(
                  count: c.selected.length,
                  onClear: c.clearSelection,
                  actions: [
                    DeckButton(
                      onPressed: c.selectBatch,
                      child: const Text('Выбрать партию'),
                    ),
                    Text('До ${c.capacity} за один раз'),
                  ],
                ),
                DeckButton(
                  kind: DeckButtonKind.primary,
                  onPressed: c.canConfirm
                      ? () => c.confirmation(AuthKind.password)
                      : null,
                  child: const Text('Продолжить'),
                ),
              ],
            ],
          ],
        ),
      );
    },
  );
}

class _Candidates extends StatelessWidget {
  const _Candidates({required this.controller});
  final ImportController controller;

  Future<void> _edit(BuildContext context, ImportRow row) async {
    final c = controller, source = row.source;
    final editable = source.username == null || source.port == null;
    final catalog = c.snapshot.catalog;
    final initial = c.overrideFor(row.index);
    var user = initial.username, port = initial.port;
    final apply = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => DeckDialogLayout(
        title: '№${row.index} · ${source.displayName}',
        child: DeckFormSection(
          title: row.address,
          children: [
            CatalogSources(catalog: catalog, defaults: row.defaults),
            if (source.username == null)
              DeckTextField(
                label: 'Пользователь',
                initialValue: user,
                onChanged: (v) => user = v,
              ),
            if (source.port == null)
              DeckTextField(
                label: 'Порт',
                initialValue: port,
                onChanged: (v) => port = v,
                keyboardType: TextInputType.number,
              ),
            if (editable)
              const Text(
                'Оставьте поле пустым, чтобы использовать предложенное значение.',
              ),
          ],
        ),
        actions: [
          DeckButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(editable ? 'Отмена' : 'Закрыть'),
          ),
          if (editable)
            DeckButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Применить'),
            ),
        ],
      ),
    );
    if (apply == true &&
        context.mounted &&
        !c.closed &&
        !c.stale &&
        c.rows.any((r) => identical(r.source, source))) {
      c.editRow(row.index, username: user, port: port);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final selected = c.selected;
    return DeckCollection<ImportRow>(
      rows: c.rows,
      idOf: (row) => row.index.toString(),
      selection: DeckSelection.multiple,
      canSelect: (row) =>
          row.state == RowState.ready &&
          (selected.contains(row.index) || selected.length < c.capacity),
      selectedIds: {for (final i in selected) i.toString()},
      onSelectionChanged: (ids) {
        final next = ids.map(int.parse).toSet();
        final added = next.difference(selected),
            removed = selected.difference(next);
        if (added.length > 1) {
          c.selectBatch();
        } else if (added.isNotEmpty) {
          c.select(added.single, true);
        } else if (removed.length > 1) {
          c.clearSelection();
        } else if (removed.isNotEmpty) {
          c.select(removed.single, false);
        }
      },
      columns: [
        DeckColumn(
          id: 'host',
          label: 'Сервер',
          value: (r) => '№${r.index} · ${r.source.displayName}',
        ),
        DeckColumn(
          id: 'target',
          label: 'Подключение',
          value: (r) => r.address,
          minimumWidth: 190,
        ),
        DeckColumn(
          id: 'state',
          label: 'Результат',
          value: (r) => [
            r.state.label,
            if (r.reason != null) r.reason!,
            for (final w in r.source.warnings) w.message,
          ].join('\n'),
          minimumWidth: 200,
        ),
      ],
      actions: (row) => [
        if (row.source.errors.isEmpty)
          DeckButton(
            onPressed: () => _edit(context, row),
            child: Text(
              row.source.username == null || row.source.port == null
                  ? 'Уточнить'
                  : 'Источники полей',
            ),
          ),
      ],
    );
  }
}

class _ConfirmImport extends StatefulWidget {
  const _ConfirmImport({
    super.key,
    required this.controller,
    required this.plan,
  });
  final ImportController controller;
  final ImportPlan plan;
  @override
  State<_ConfirmImport> createState() => _ConfirmImportState();
}

class _ConfirmImportState extends State<_ConfirmImport> {
  final _secret = TextEditingController();
  Uint8List? _key;
  bool _picking = false;
  bool get _valid => mounted && identical(widget.controller.plan, widget.plan);
  String get _keyHint => OperationPresentation.of(
    const OperationFailure(FailureCode.unsupportedKey),
  ).nextStep;
  void _forget() {
    _secret.clear();
    _key?.fillRange(0, _key!.length, 0);
    _key = null;
  }

  @override
  void dispose() {
    _forget();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    _forget();
    setState(() => _picking = true);
    try {
      final bytes = await widget.controller.pickKey(widget.plan);
      if (!_valid) {
        bytes?.fillRange(0, bytes.length, 0);
        return;
      }
      if (bytes == null) {
        widget.controller.abort();
        return;
      }
      _key = bytes;
    } catch (_) {
      if (_valid)
        widget.controller.rejectInput(
          'Не удалось прочитать файл ключа. $_keyHint',
          code: FailureCode.unsupportedKey,
        );
    } finally {
      if (_valid) setState(() => _picking = false);
    }
  }

  Future<void> _commit() async {
    if (!_valid || _picking) return;
    try {
      final AuthenticationInput input;
      if (widget.plan.method == AuthKind.password) {
        input = PasswordInput(_secret.text);
      } else {
        if (_key == null)
          throw const OperationFailure(FailureCode.invalidArgument);
        input = PrivateKeyInput(
          _key!,
          passphrase: _secret.text.isEmpty ? null : _secret.text,
        );
      }
      _forget();
      await widget.controller.commit(input);
    } on OperationFailure {
      _forget();
      if (_valid)
        widget.controller.rejectInput(
          widget.plan.method == AuthKind.password
              ? 'Проверьте пароль и повторите ввод.'
              : _keyHint,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller,
        plan = widget.plan,
        catalog = c.snapshot.catalog;
    return SingleChildScrollView(
      child: DeckPlanSummary.content(
        children: [
          DeckKeyValue(label: 'Группа', value: catalog.groupPath(plan.groupId)),
          DeckKeyValue(
            label: 'Теги',
            value: plan.tagIds.isEmpty
                ? 'Без тегов'
                : plan.tagIds.map((id) => catalog.tags[id]!.name).join(', '),
          ),
          for (final row in plan.rows) ...[
            DeckKeyValue(
              label: '№${row.index} · ${row.source.displayName}',
              value: row.address,
            ),
            CatalogSources(catalog: catalog, defaults: row.defaults),
            for (final warning in row.source.warnings)
              DeckNotice(message: warning.message),
          ],
          DeckNotice(
            message: c.creating
                ? 'Пароль или ключ сохранится в профиле. При включённой синхронизации реквизиты войдут в зашифрованный набор. Разрешённые агенты получат доступ к профилю. Исключения SSH выключены. Автоподключение возможно до первого ручного входа.'
                : 'Один пароль или ключ сохранится отдельно для каждого выбранного сервера. При включённой синхронизации реквизиты войдут в зашифрованный набор. Уже разрешённые агенты получат доступ ко всем этим профилям. Исключения SSH выключены. Автоподключение начнётся только после ручного входа.',
            tone: DeckTone.warning,
          ),
          DropdownButtonFormField<AuthKind>(
            initialValue: plan.method,
            decoration: const InputDecoration(labelText: 'Способ входа'),
            items: const [
              DropdownMenuItem(value: AuthKind.password, child: Text('Пароль')),
              DropdownMenuItem(
                value: AuthKind.privateKey,
                child: Text('Приватный ключ SSH'),
              ),
            ],
            onChanged: _picking
                ? null
                : (method) {
                    if (method != null && method != plan.method) {
                      _forget();
                      c.confirmation(method);
                    }
                  },
          ),
          if (plan.method == AuthKind.password)
            DeckTextField(
              key: const ValueKey('import-password'),
              label: 'Пароль',
              secret: true,
              controller: _secret,
            )
          else ...[
            Text(_keyHint),
            DeckButton(
              onPressed: _picking ? null : _pick,
              child: Text(
                _key == null ? 'Выбрать файл ключа' : 'Ключ выбран — заменить',
              ),
            ),
            DeckTextField(
              label: 'Парольная фраза зашифрованного ключа',
              secret: true,
              controller: _secret,
              enabled: !_picking,
              helper: 'Только для проверки ключа. Фраза не сохраняется.',
            ),
          ],
          DeckActions(
            children: [
              if (!c.agentRequest)
                DeckButton(
                  onPressed: c.abort,
                  child: const Text('Изменить выбор'),
                ),
              DeckButton(
                kind: DeckButtonKind.primary,
                onPressed: _picking ? null : _commit,
                child: Text(c.creating ? 'Добавить сервер' : 'Импортировать'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
