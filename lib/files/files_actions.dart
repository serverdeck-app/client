part of 'files_view.dart';

String _label(FileAction? kind) => switch (kind) {
  FileAction.upload => 'Загрузка на сервер',
  FileAction.download => 'Скачивание',
  FileAction.remove => 'Удаление',
  FileAction.rename => 'Переименование',
  FileAction.mkdir => 'Создание папки',
  FileAction.config || FileAction.preview => 'Просмотр',
  _ => 'Чтение папки',
};
String _stage(FilePhase? phase) => switch (phase) {
  FilePhase.pick => 'Выбор документа',
  FilePhase.confirm => 'Подтверждение',
  FilePhase.connecting => 'Открытие SFTP',
  FilePhase.read => 'Чтение',
  FilePhase.write => 'Запись',
  FilePhase.refresh => 'Обновление папки',
  FilePhase.retiring => 'Освобождение канала',
  FilePhase.closing => 'Закрытие файла',
  FilePhase.publish => 'Изменение на сервере',
  _ => 'Проверка',
};

class _Progress extends StatelessWidget {
  const _Progress(this.owner);
  final FilesOwner owner;
  @override
  Widget build(BuildContext context) {
    final size = owner.total;
    final transfer =
        owner.action == FileAction.upload ||
        owner.action == FileAction.download;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckProgress(
          label:
              '${_label(owner.action)} · ${_stage(owner.phase)}' +
              (transfer
                  ? ' · ${owner.bytes}${size == null ? '' : ' из $size'} Б'
                  : ''),
          value: transfer && size != null && size > 0
              ? owner.bytes / size
              : null,
        ),
        if (owner.documentName case final name?)
          DeckKeyValue(label: 'Документ', value: name),
        if (owner.waitingForRelease)
          const DeckNotice(
            message: 'Канал ещё освобождается. Можно отключиться через карточку сервера.',
          ),
        if (owner.phase != FilePhase.retiring)
          DeckButton(
            onPressed: owner.event(owner.cancel),
            child: const Text('Отменить'),
          ),
      ],
    );
  }
}

class _Outcome extends StatelessWidget {
  const _Outcome(this.result);
  final FileResult result;
  @override
  Widget build(BuildContext context) {
    final success = result.outcome == FileOutcome.ok;
    if (success &&
        (result.action == FileAction.list ||
            result.action == FileAction.preview ||
            result.action == FileAction.config))
      return const SizedBox.shrink();
    final entries = [
      switch (result.outcome) {
        FileOutcome.ok when result.redacted => 'Операция подтверждена. Заново откройте файлы и проверьте выбранное место.',
        FileOutcome.ok =>
          'Готово · ${_label(result.action)}' +
              (result.action == FileAction.download ||
                      result.action == FileAction.upload
                  ? ' · ${result.bytes} Б'
                  : ''),
        FileOutcome.unknown => 'Результат неизвестен. Проверьте источник и назначение, затем обновите список. Не повторяйте действие без проверки.',
        FileOutcome.cancelled when result.redacted =>
          'Операция отменена. Проверьте выбранное место перед повтором.',
        FileOutcome.cancelled => 'Отменено · ${_stage(result.phase)}',
        FileOutcome.failed when result.existingDestination =>
          'Файл уже существует и сохранён без изменений. Выберите другое имя.',
        FileOutcome.failed when result.missingSourceSize =>
          'Сервер не сообщил размер файла. Скачивание недоступно.',
        FileOutcome.failed
            when result.issue == 'UNSUPPORTED' && result.localFailure =>
          result.action == FileAction.download
              ? (result.partial || result.phase == FilePhase.pick
                    ? 'Не удалось проверить новый документ. Выберите другое место сохранения.'
                    : 'Это место сохранения не поддерживается. Выберите другую локальную папку.')
              : 'Не удалось проверить источник. Выберите другой документ.',
        FileOutcome.failed => _message(result.issue),
      },
      if (result.outcome == FileOutcome.unknown && !result.redacted)
        switch (result.issue) {
          'CANCELLED' =>
            'Ожидание отменено после отправки запроса. Этап «${_stage(result.phase)}».',
          'TIMEOUT' => 'Истекло время ожидания подтверждения.',
          'INVALID_RESPONSE' => 'Сервер прислал некорректное подтверждение.',
          'NETWORK_ERROR' => 'Связь прервалась до получения подтверждения.',
          _ => 'Подтверждение операции не получено.',
        },
      if (result.documentName case final name?) 'Документ · $name',
      if (result.refreshFailed) 'Изменение подтверждено, но папку не удалось обновить. Откройте её заново.',
      if (result.partial)
        result.temporaryPath == null
            ? 'В выбранном месте мог остаться пустой или неполный файл. Проверьте его перед повтором.'
            : 'На сервере мог остаться временный файл ${result.temporaryPath}. Проверьте его вручную.',
    ];
    return DeckNotice(
      message: entries.join('\n'),
      tone: success && !result.refreshFailed
          ? DeckTone.success
          : DeckTone.warning,
    );
  }
}

class _Confirm extends StatefulWidget {
  const _Confirm({
    required super.key,
    required this.owner,
    required this.prompt,
    required this.profile,
  });
  final FilesOwner owner;
  final FilePrompt prompt;
  final ProfileView profile;
  @override
  State<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends State<_Confirm> {
  late String name = widget.prompt.name ?? '';
  @override
  Widget build(BuildContext context) {
    final p = widget.prompt;
    final ok = p.accepts(name);
    final remove = p.action == FileAction.remove;
    final upload = p.action == FileAction.upload;
    return DeckPlanSummary.content(
      children: [
        DeckKeyValue(label: 'Сервер', value: _target(widget.profile)),
        DeckKeyValue(label: _label(p.action), value: p.path),
        if (p.source case final source?)
          DeckKeyValue(label: 'Документ', value: source),
        if (p.needsName) ...[
          DeckTextField(
            key: const ValueKey('files-name'),
            label: 'Новое имя',
            initialValue: name,
            error: ok ? null : 'Введите другое имя до 255 байт без разделителей и управляющих символов.',
            onChanged: (v) => setState(() => name = v),
          ),
          if (ok)
            DeckKeyValue(
              label: 'Назначение',
              value: childPath(
                p.action == FileAction.rename ? parentPath(p.path) : p.path,
                name,
              ),
            ),
        ],
        if (p.beforePick) ...[
          if (widget.owner.android)
            const Text(
              'Выбранный провайдер документов может передать файл в облачное хранилище.',
            ),
          if (!upload)
            Text(
              'Создайте новый файл. Отмена или сбой могут оставить неполную копию.${widget.owner.android ? ' Выбор может сразу создать пустой документ. Провайдер должен сообщить его идентификатор и нулевой размер.' : ''}',
            ),
        ],
        if (upload && widget.owner.android)
          const Text(
            'Если провайдер не сообщает размер или время изменения, содержимое может измениться незаметно.',
          ),
        if (remove)
          const DeckNotice(
            message: 'Без корзины и отмены. Удаляется только один файл или пустая папка.',
          ),
        if (!p.beforePick && !remove)
          const Text('Существующие файлы и папки не заменяются.'),
        const Text(
          'Изменения после последней проверки или с теми же признаками могут остаться незамеченными.',
        ),
        DeckActions(
          children: [
            DeckButton(
              onPressed: widget.owner.event(widget.owner.cancel),
              child: const Text('Отменить'),
            ),
            DeckButton(
              key: const ValueKey('files-confirm'),
              kind: remove ? DeckButtonKind.danger : DeckButtonKind.primary,
              onPressed: ok
                  ? widget.owner.event(() {
                      if (mounted) widget.owner.confirm(p, name: name);
                    })
                  : null,
              child: Text(
                p.beforePick
                    ? 'Выбрать документ'
                    : switch (p.action) {
                        FileAction.mkdir => 'Создать',
                        FileAction.remove => 'Удалить без корзины',
                        FileAction.rename => 'Переименовать',
                        _ => 'Загрузить на сервер',
                      },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
