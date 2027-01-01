import 'dart:async';

import 'package:dartssh2/dartssh2.dart' show SftpFileType;
import 'package:flutter/material.dart';

import '../domain/models.dart' show ProfileView;
import '../ui/deck_components.dart';
import 'files_owner.dart';
import 'models.dart';
import 'path_rules.dart';

part 'files_actions.dart';

String _message(String? issue) => switch (issue) {
  'NOT_CONNECTED' =>
    'Подключитесь к серверу в карточке и откройте файлы заново.',
  'REVOKED' => 'Доступ отозван. Проверьте подключение и доверие к серверу.',
  'STALE' =>
    'Профиль, сеанс или карточка ПО изменились. Откройте источник заново.',
  'SHUTTING_DOWN' => 'Приложение завершает работу. Новые действия недоступны.',
  'INVALID_PATH' =>
    'Нужен абсолютный путь POSIX без пустых или относительных частей.',
  'UNSUPPORTED_TYPE' =>
    'Ссылки и специальные файлы нельзя открывать или изменять.',
  'UNSUPPORTED_TEXT' =>
    'Файл содержит двоичные данные, управляющие символы или текст вне UTF-8.',
  'LIMIT' => 'Превышено ограничение. В папке допустимо до 5 000 записей, для просмотра до 1 МиБ, для передачи до 64 МиБ.',
  'BUSY' =>
    'Канал или файл занят. Дождитесь завершения операции и повторите выбор.',
  'TIMEOUT' =>
    'Истекло время ожидания. Проверьте соединение и текущее состояние файла.',
  'NETWORK_ERROR' => 'Связь прервана. Проверьте соединение и обновите список.',
  'UNSUPPORTED' =>
    'Операция недоступна на сервере. Проверьте поддержку SFTP v3.',
  'INVALID_RESPONSE' =>
    'Получен некорректный ответ. Проверьте источник перед повтором.',
  'NOT_FOUND' => 'Путь не найден. Проверьте имя и обновите список.',
  'PERMISSION_DENIED' =>
    'Доступ запрещён. Проверьте права на выбранный объект.',
  'CONFLICT' => 'Объект изменился или имя уже занято. Обновите список и выберите другое имя или документ.',
  'NOT_EMPTY' => 'Папка не пуста. Удалять можно только пустые папки.',
  'LOCAL_IO' => 'Не удалось прочитать или сохранить документ. Проверьте место и доступ к файлу.',
  _ => 'Операция не выполнена. Обновите данные и проверьте выбранный объект.',
};
String _target(ProfileView profile) {
  final host = profile.host.contains(':') && !profile.host.startsWith('[')
      ? '[${profile.host}]'
      : profile.host;
  return '${profile.username}@$host:${profile.port}';
}

class FilesView extends StatelessWidget {
  const FilesView({
    super.key,
    required this.owner,
    required this.profile,
    required this.onBack,
    this.fromSoftware = false,
  });
  final FilesOwner owner;
  final ProfileView profile;
  final VoidCallback onBack;
  final bool fromSoftware;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: owner,
    builder: (context, _) {
      if (!owner.visible) return const SizedBox.shrink();
      final dir = owner.directory,
          preview = owner.preview,
          result = owner.result,
          prompt = owner.prompt;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeckSectionHeader(
            title: 'Файлы · ${profile.displayName}',
            description: _target(profile),
          ),
          if (prompt != null)
            _Confirm(
              key: ObjectKey(prompt),
              owner: owner,
              prompt: prompt,
              profile: profile,
            )
          else ...[
            if (result != null) _Outcome(result),
            if (owner.agentBusy)
              const DeckNotice(
                message:
                    'SFTP занят операцией агента. Дождитесь её завершения.',
              )
            else if (owner.busy && owner.attached)
              _Progress(owner)
            else if (owner.waitingForRelease)
              const DeckNotice(
                message: 'Канал ещё освобождается. Можно отключиться через карточку сервера.',
              ),
            if (preview != null) ...[
              DeckKeyValue(label: 'Путь', value: preview.path),
              const DeckNotice(
                message: 'Конфигурация может содержать секреты. Просматривайте её только в безопасном месте.',
              ),
              if (preview.bom) const Text('Метка UTF-8 BOM в начале файла'),
              if (preview.text case final text?)
                DeckCode(
                  label: text.isEmpty ? 'Файл пуст' : 'Только чтение',
                  text: text,
                  allowCopy: false,
                  maxHeight: 400,
                )
              else
                DeckNotice(
                  message: preview.reason == 'UNSUPPORTED'
                      ? 'Сервер не сообщил размер файла. Просмотр и скачивание недоступны.'
                      : _message(preview.reason),
                ),
              DeckActions(
                children: [
                  DeckButton(
                    onPressed: owner.event(onBack),
                    child: Text(
                      fromSoftware && dir == null
                          ? 'К карточке ПО'
                          : 'К списку файлов',
                    ),
                  ),
                  if (preview.canDownload)
                    DeckButton(
                      onPressed: owner.busy || owner.stale
                          ? null
                          : owner.event(() => owner.download()),
                      child: const Text('Скачать'),
                    ),
                ],
              ),
            ] else ...[
              if (fromSoftware)
                DeckButton(
                  onPressed: owner.event(onBack),
                  child: const Text('К карточке ПО'),
                ),
              if (dir != null)
                _DirectoryView(
                  key: ObjectKey(dir),
                  owner: owner,
                  directory: dir,
                )
              else if (!owner.busy) ...[
                if (owner.attached) _PathField(owner: owner),
                DeckButton(
                  onPressed: owner.event(() => owner.enter(profile)),
                  child: const Text('Открыть домашнюю папку'),
                ),
              ],
            ],
          ],
        ],
      );
    },
  );
}

class _PathField extends StatefulWidget {
  const _PathField({required this.owner, this.initial = ''});
  final FilesOwner owner;
  final String initial;
  @override
  State<_PathField> createState() => _PathFieldState();
}

class _PathFieldState extends State<_PathField> {
  late final input = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owner = widget.owner, source = owner.origin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckTextField(
          label: 'Абсолютный путь',
          controller: input,
          enabled: !owner.busy,
          onFieldSubmitted: owner.busy
              ? null
              : (path) {
                  if (mounted && owner.accepts(source))
                    unawaited(owner.list(path));
                },
        ),
        DeckActions(
          children: [
            DeckButton(
              onPressed: owner.busy
                  ? null
                  : owner.event(() {
                      if (mounted) unawaited(owner.list(input.text));
                    }),
              child: const Text('Перейти'),
            ),
          ],
        ),
      ],
    );
  }
}

class _DirectoryView extends StatefulWidget {
  const _DirectoryView({
    super.key,
    required this.owner,
    required this.directory,
  });
  final FilesOwner owner;
  final FileDirectory directory;
  @override
  State<_DirectoryView> createState() => _DirectoryViewState();
}

class _DirectoryViewState extends State<_DirectoryView> {
  int page = 0;
  static const pageSize = 25;

  @override
  Widget build(BuildContext context) {
    final owner = widget.owner, dir = widget.directory;
    final source = owner.origin;
    final canAct = !owner.stale && !owner.busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckPathTree(
          path: [dir.path],
          nodes: const [],
          expandedIds: const {},
          onExpansionChanged: (_) {},
        ),
        if (owner.stale)
          const DeckCollectionState(
            state: DeckDataState.stale,
            message: 'Список устарел. Перед действиями обновите папку.',
          ),
        _PathField(owner: owner, initial: dir.path),
        DeckActions(
          children: [
            DeckButton(
              onPressed: !canAct || dir.path == '/'
                  ? null
                  : owner.event(() => owner.list(parentPath(dir.path))),
              child: const Text('На уровень вверх'),
            ),
            DeckButton(
              onPressed: owner.busy
                  ? null
                  : owner.event(() => owner.list(dir.path)),
              child: const Text('Обновить'),
            ),
            DeckButton(
              onPressed: canAct ? owner.event(() => owner.upload()) : null,
              child: const Text('Загрузить'),
            ),
            DeckButton(
              onPressed: canAct ? owner.event(() => owner.mkdir()) : null,
              child: const Text('Создать папку'),
            ),
          ],
        ),
        if (dir.entries.isEmpty)
          const DeckCollectionState(
            state: DeckDataState.empty,
            message: 'Папка пуста',
          ),
        if (dir.entries.length > pageSize)
          DeckPagination(
            page: page,
            total: dir.entries.length,
            pageSize: pageSize,
            hasMore: (page + 1) * pageSize < dir.entries.length,
            onPageChanged: (v) {
              if (mounted && owner.accepts(source)) setState(() => page = v);
            },
            enabled: !owner.busy,
          ),
        for (final entry in dir.entries.skip(page * pageSize).take(pageSize))
          _entry(entry, canAct && entry.available),
      ],
    );
  }

  Widget _entry(FileEntry entry, bool enabled) {
    final owner = widget.owner, a = entry.attrs;
    final source = owner.origin;
    final type = switch (entry.type) {
      SftpFileType.directory => 'Папка',
      SftpFileType.regularFile => 'Файл',
      SftpFileType.symbolicLink => 'Ссылка · недоступно',
      SftpFileType.unknown => 'Тип неизвестен',
      _ => 'Специальный файл · недоступно',
    };
    final details = [
      type,
      if (a.size case final size?) '$size Б' else 'Размер неизвестен',
      if (a.mode case final mode?)
        (mode.value & 0xfff).toRadixString(8).padLeft(4, '0')
      else
        'Права неизвестны',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckListItem(
          key: ObjectKey(entry),
          compact: true,
          title:
              entry.name ??
              'Запись №${entry.unavailableIndex} · недопустимое имя или путь',
          description: details.join(' · '),
          leading: Icon(
            a.isDirectory
                ? Icons.folder_outlined
                : Icons.insert_drive_file_outlined,
          ),
          onTap: enabled ? owner.event(() => owner.open(entry)) : null,
          trailing: enabled && entry.type != SftpFileType.unknown
              ? PopupMenuButton<String>(
                  tooltip: 'Действия с ${entry.name}',
                  onSelected: (v) {
                    if (!mounted ||
                        !owner.accepts(source) ||
                        owner.busy ||
                        owner.stale)
                      return;
                    switch (v) {
                      case 'download':
                        unawaited(owner.download(entry));
                      case 'rename':
                        unawaited(owner.rename(entry));
                      case 'remove':
                        unawaited(owner.remove(entry));
                    }
                  },
                  itemBuilder: (_) => [
                    if (a.isFile)
                      const PopupMenuItem(
                        value: 'download',
                        child: Text('Скачать'),
                      ),
                    const PopupMenuItem(
                      value: 'rename',
                      child: Text('Переименовать'),
                    ),
                    const PopupMenuItem(
                      value: 'remove',
                      child: Text('Удалить'),
                    ),
                  ],
                )
              : null,
        ),
        DeckTimestamp(
          label: 'Изменено',
          value: a.modifyTime == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(
                  a.modifyTime! * 1000,
                  isUtc: true,
                ),
        ),
      ],
    );
  }
}
