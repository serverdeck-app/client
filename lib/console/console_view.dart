import 'package:flutter/material.dart' hide ConnectionState;

import '../domain/error_presentation.dart';
import '../domain/models.dart';
import '../ui/deck_components.dart';
import 'console_models.dart';
import 'console_owner.dart';

class ConsoleView extends StatefulWidget {
  const ConsoleView({
    super.key,
    required this.owner,
    required this.profileId,
    required this.connectionRevision,
    required this.serverLabel,
    required this.username,
    this.workspaceHeader,
  });
  final Widget? workspaceHeader;
  final ConsoleOwner owner;
  final String profileId, serverLabel, username;
  final int connectionRevision;
  @override
  State<ConsoleView> createState() => _ConsoleViewState();
}

class _ConsoleViewState extends State<ConsoleView> {
  String? _selected, _shellId, _error;
  int _selectionEpoch = 0;
  bool _busy = false;
  final _routes = <(DialogRoute<bool>, NavigatorState)>{};
  ConsoleCaller get _caller => ConsoleCaller.ui(widget.owner.actors.ui);
  @override
  void initState() {
    super.initState();
    widget.owner.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _hide() {
    if (_selected != null) widget.owner.setVisible(_selected!, false);
  }

  void _select(String? sessionId) {
    if (_selected != sessionId) {
      _selected = sessionId;
      _selectionEpoch++;
    }
  }

  void _closeRoutes() {
    final routes = List.of(_routes);
    _routes.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final (route, navigator) in routes) {
        if (route.isActive && navigator.mounted) navigator.removeRoute(route);
      }
    });
  }

  @override
  void didUpdateWidget(ConsoleView old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner ||
        old.profileId != widget.profileId ||
        old.connectionRevision != widget.connectionRevision) {
      if (_selected != null) old.owner.setVisible(_selected!, false);
      old.owner.removeListener(_changed);
      widget.owner.addListener(_changed);
      _select(null);
      _shellId = null;
      _error = null;
      _busy = false;
      _closeRoutes();
    }
  }

  Future<bool> _confirm(
    String title,
    String message, {
    String action = 'Подтвердить',
  }) async {
    final navigator = Navigator.of(context);
    final route = DialogRoute<bool>(
      context: context,
      builder: (context) => DeckDialogLayout(
        title: title,
        child: Text(message),
        actions: [
          DeckButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          DeckButton(
            onPressed: () => Navigator.pop(context, true),
            kind: DeckButtonKind.primary,
            child: Text(action),
          ),
        ],
      ),
    );
    _routes.add((route, navigator));
    try {
      return await navigator.push(route) == true;
    } finally {
      _routes.remove((route, navigator));
    }
  }

  Future<void> _run(
    Future<OperationResult<ConsoleValue>> Function() action, {
    bool selectOpened = false,
  }) async {
    final owner = widget.owner,
        profile = widget.profileId,
        revision = widget.connectionRevision;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted ||
          owner != widget.owner ||
          profile != widget.profileId ||
          revision != widget.connectionRevision)
        return;
      setState(() {
        _error = result.error == null
            ? null
            : OperationPresentation.of(result.error!).message;
        if (result.value?.console case final ConsoleActionValue action) {
          if (action.status == 'outcomeUnknown') _error = 'Результат отправки неизвестен. Часть ввода могла попасть на сервер. Проверьте вывод перед новым действием.';
          if (action.status == 'cancelledBeforeSend')
            _error = 'Ввод отменён до отправки.';
          if (action.state != 'closed' && (_selected == null || selectOpened)) {
            _hide();
            _select(action.sessionId);
            widget.owner.selectSession(widget.profileId, action.sessionId);
          }
        }
      });
    } catch (_) {
      if (mounted && owner == widget.owner)
        setState(
          () => _error = 'Операция консоли не выполнена. Повторите действие.',
        );
    } finally {
      if (mounted && owner == widget.owner && profile == widget.profileId)
        setState(() => _busy = false);
    }
  }

  Future<void> _paste(ConsoleSessionView session, String text) async {
    final owner = widget.owner,
        profile = widget.profileId,
        revision = widget.connectionRevision,
        selection = _selectionEpoch;
    String leaseToken;
    int generation;
    try {
      final claim = await owner.claimUiInput(session.sessionId);
      leaseToken = claim.token;
      generation = claim.generation;
    } on OperationFailure catch (failure) {
      if (mounted && owner == widget.owner && profile == widget.profileId)
        setState(() => _error = OperationPresentation.of(failure).message);
      return;
    }
    if (!mounted ||
        owner != widget.owner ||
        profile != widget.profileId ||
        revision != widget.connectionRevision ||
        selection != _selectionEpoch ||
        _selected != session.sessionId)
      return;
    final multiline = text.contains('\n') || text.contains('\r');
    if (multiline) {
      final count = text.split(RegExp(r'\r\n|\r|\n')).length;
      final sessions = [
        ...owner.liveSessionsFor(profile),
        ...owner.historyFor(profile),
      ];
      final duplicateName = sessions.any(
        (item) =>
            item.sessionId != session.sessionId &&
            item.shellName == session.shellName,
      );
      final console = duplicateName
          ? '${session.shellName} · ${session.sessionId}'
          : session.shellName;
      final lines = count % 100 >= 11 && count % 100 <= 14
          ? 'строк'
          : switch (count % 10) {
              1 => 'строку',
              2 || 3 || 4 => 'строки',
              _ => 'строк',
            };
      if (!await _confirm(
        'Вставить несколько строк?',
        'Сервер: ${widget.serverLabel}. Консоль: $console. '
            'Будет отправлено строк: $count. Переводы строки могут выполнить команды.',
        action: 'Вставить $count $lines',
      ))
        return;
    }
    if (!mounted ||
        owner != widget.owner ||
        profile != widget.profileId ||
        revision != widget.connectionRevision ||
        selection != _selectionEpoch ||
        _selected != session.sessionId)
      return;
    if (owner.uiLeaseToken(session.sessionId) != leaseToken ||
        !owner
            .liveSessionsFor(profile)
            .any(
              (item) =>
                  item.sessionId == session.sessionId &&
                  item.generation == generation &&
                  item.state == 'active',
            ))
      return;
    await _run(
      () => owner.writeConsole(
        _caller,
        profile,
        session.sessionId,
        generation: generation,
        leaseToken: leaseToken,
        text: text,
        confirmedMultiline: multiline,
      ),
    );
  }

  Future<void> _close(ConsoleSessionView session) async {
    final owner = widget.owner, profile = widget.profileId;
    final revision = widget.connectionRevision;
    final leaseToken = owner.uiLeaseToken(session.sessionId);
    if (session.state == 'active' || session.state == 'opening') {
      if (!await _confirm(
        'Закрыть консоль?',
        'Удалённые процессы могут продолжить работу.',
      ))
        return;
    }
    if (!mounted ||
        owner != widget.owner ||
        profile != widget.profileId ||
        revision != widget.connectionRevision ||
        _selected != session.sessionId)
      return;
    await _run(
      () => owner.closeConsole(
        _caller,
        profile,
        session.sessionId,
        generation: session.generation,
        leaseToken: leaseToken,
        confirmed: true,
      ),
    );
  }

  Widget _pickerLabel(String label) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  Widget _sessionPicker(
    List<ConsoleSessionView> sessions, {
    required String label,
    required String keyPrefix,
  }) {
    final selection = sessions.any((s) => s.sessionId == _selected)
        ? _selected
        : null;
    return DropdownButtonFormField<String>(
      key: ValueKey('$keyPrefix-$selection'),
      initialValue: selection,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (var i = 0; i < sessions.length; i++)
          DropdownMenuItem(
            value: sessions[i].sessionId,
            child: _pickerLabel('Консоль ${i + 1} · ${sessions[i].shellName}'),
          ),
      ],
      onChanged: (value) => setState(() {
        _hide();
        _select(value);
        widget.owner.selectSession(widget.profileId, value);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.owner.liveSessionsFor(widget.profileId);
    final history = widget.owner.historyFor(widget.profileId);
    final sessions = [...live, ...history];
    if (!sessions.any((s) => s.sessionId == _selected)) {
      _hide();
      _select(widget.owner.selectedSession(widget.profileId));
    }
    ConsoleSessionView? selected;
    for (final session in sessions) {
      if (session.sessionId == _selected) selected = session;
    }
    final archived = history.any((session) => session.sessionId == _selected);
    if (selected != null && !archived) {
      widget.owner.setVisible(selected.sessionId, true);
    }
    ConsoleConfiguration? config;
    try {
      config = widget.owner.configuration();
    } catch (_) {
      _error = 'Не удалось прочитать настройки терминала.';
    }
    final ready =
        widget.owner.connections.connection(widget.profileId).state ==
        ConnectionState.connected;
    final shellId =
        config?.profile(_shellId ?? config.defaultId)?.id ?? config?.defaultId;

    final uiToken = selected?.inputOwner.kind == 'ui'
        ? widget.owner.uiLeaseToken(selected!.sessionId)
        : null;
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.workspaceHeader case final header?)
          header
        else
          DeckActions(
            children: [
              Text(
                widget.serverLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text('Пользователь: ${widget.username}'),
            ],
          ),
        if (widget.owner.capacityWarning(widget.profileId) case final warning?)
          DeckNotice(message: warning, tone: DeckTone.warning),
        if (_error != null) DeckNotice(message: _error!, tone: DeckTone.error),
        if (!ready)
          const DeckNotice(
            message: 'Подключитесь к серверу и подтвердите доверие в настройках сервера.',
          ),

        DeckActions(
          children: [
            if (live.isNotEmpty)
              SizedBox(
                width: 336,
                child: _sessionPicker(
                  live,
                  label: 'Сессия консоли',
                  keyPrefix: 'console-session',
                ),
              ),
            if (history.isNotEmpty)
              SizedBox(
                width: 304,
                child: _sessionPicker(
                  history,
                  label: 'История консолей',
                  keyPrefix: 'console-history',
                ),
              ),
            if (config != null)
              SizedBox(
                width: 288,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('console-shell-$shellId'),
                  initialValue: shellId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Оболочка новой консоли',
                  ),
                  items: [
                    for (final shell in config.all)
                      DropdownMenuItem(
                        value: shell.id,
                        child: _pickerLabel(shell.name),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _shellId = value),
                ),
              ),
            DeckButton(
              kind: DeckButtonKind.primary,
              onPressed: _busy || !ready || config == null
                  ? null
                  : () => _run(
                      () => widget.owner.openConsole(
                        _caller,
                        widget.profileId,
                        shellProfileId: shellId,
                      ),
                      selectOpened: true,
                    ),
              child: Text(live.isEmpty ? 'Открыть консоль' : 'Новая консоль'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (selected != null) ...[
          if (widget.owner.inputFailure(selected.sessionId) case final failure?)
            DeckNotice(
              message: OperationPresentation.of(failure).message,
              tone: DeckTone.error,
            ),
          if (widget.owner.inputOutcome(selected.sessionId) == 'outcomeUnknown')
            const DeckNotice(
              message: 'Результат отправки неизвестен. Проверьте вывод перед новым действием.',
              tone: DeckTone.warning,
            ),
          if (selected.reason != null)
            DeckNotice(
              message: _reason(selected.reason!),
              tone: DeckTone.warning,
            ),
          if (selected.partial)
            const DeckNotice(
              message: 'Вывод может быть неполным.',
              tone: DeckTone.warning,
            ),
          if (selected.exitCode != null)
            Text('Код выхода оболочки: ${selected.exitCode}'),

          DeckActions(
            children: [
              DeckStatus(
                label: _status(selected.state),
                tone: selected.state == 'active'
                    ? DeckTone.available
                    : DeckTone.neutral,
                pending: selected.state == 'opening',
              ),

              if (!archived) ...[
                if (selected.inputOwner.kind == 'mcp')
                  Text(
                    'Ввод: MCP · ${selected.inputOwner.name ?? selected.inputOwner.clientId}',
                  )
                else if (selected.state == 'active')
                  Text(uiToken != null ? 'Ввод у вас' : 'Ввод свободен'),
                if (uiToken == null)
                  DeckButton(
                    onPressed:
                        _busy || !['active', 'opening'].contains(selected.state)
                        ? null
                        : () => _run(
                            () => widget.owner.acquireConsole(
                              _caller,
                              widget.profileId,
                              selected!.sessionId,
                              generation: selected.generation,
                            ),
                          ),
                    child: const Text('Взять управление'),
                  ),
                if (uiToken != null)
                  DeckButton(
                    kind: DeckButtonKind.text,
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => widget.owner.releaseConsole(
                              _caller,
                              widget.profileId,
                              selected!.sessionId,
                              generation: selected.generation,
                              leaseToken: uiToken,
                            ),
                          ),
                    child: const Text('Передать управление MCP'),
                  ),
              ],
              DeckButton(
                kind: DeckButtonKind.danger,
                onPressed: _busy ? null : () => _close(selected!),
                child: Text(archived ? 'Удалить запись' : 'Закрыть консоль'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (archived)
            _ConsoleHistoryOutput(
              key: ValueKey((widget.owner, selected.sessionId)),
              owner: widget.owner,
              profileId: widget.profileId,
              sessionId: selected.sessionId,
            ),
        ] else if (ready && config != null)
          const Text('Выберите оболочку и откройте консоль для начала работы.'),
      ],
    );

    final terminal = selected == null || archived
        ? null
        : DeckTerminal(
            key: ValueKey('terminal-${selected.sessionId}'),
            terminal: widget.owner.engine(selected.sessionId)!.terminal,
            readOnly:
                selected.state != 'active' || selected.inputOwner.kind == 'mcp',
            onPaste: (text) => _paste(selected!, text),
            onResize: (columns, rows) =>
                widget.owner.resizeConsole(selected!.sessionId, columns, rows),
          );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: controls),
        if (terminal != null)
          SliverLayoutBuilder(
            builder: (context, constraints) {
              // Keep a usable terminal on short windows and scroll the workspace
              // only when the header and controls leave too little room.
              final remaining =
                  constraints.viewportMainAxisExtent -
                  constraints.precedingScrollExtent;
              return SliverToBoxAdapter(
                child: SizedBox(
                  height: remaining < 240 ? 240 : remaining,
                  child: terminal,
                ),
              );
            },
          ),
      ],
    );
  }

  static String _status(String state) => switch (state) {
    'opening' => 'Открывается',
    'active' => 'Активна',
    'ended' => 'Завершена',
    'disconnected' => 'Связь потеряна',
    'error' => 'Ошибка',
    _ => 'Консоль закрыта',
  };
  static String _reason(String reason) => switch (reason) {
    'timeout' => 'Истекло время ожидания.',
    'idleTimeout' => 'Консоль задания закрыта после простоя.',
    'CONSOLE_CLEANUP_PENDING' => 'Сервер пока не подтвердил закрытие канала.',
    'closed' => 'Консоль задания закрыта.',
    'unavailable' => 'Не удалось открыть выбранную оболочку. Проверьте путь и поддержку PTY на сервере.',
    'ptyDenied' => 'Сервер отказал в псевдотерминале (PTY).',
    'shellDenied' =>
      'Сервер отказал в запуске выбранной оболочки. Проверьте путь и права.',
    'cleanupRequired' =>
      'Достигнут предел незакрытых каналов. Дождитесь их закрытия.',
    'unsupportedServer' =>
      'Сервер прислал неподдерживаемые параметры терминального канала.',
    'networkError' => 'Не удалось открыть канал из-за ошибки SSH-соединения.',
    'OUTPUT_BUFFER_FULL' => 'Переполнена очередь вывода терминала.',
    'TERMINAL_PARSE_ERROR' => 'Не удалось обработать вывод терминала.',
    'SSH_LOCAL_CAPACITY' => 'Заняты все локальные слоты SSH-каналов.',
    'SSH_CHANNEL_LIMIT' => 'Сервер сообщил об исчерпании лимита SSH-сессий.',
    'SSH_CHANNEL_OPEN_TIMEOUT' => 'Истекло время открытия SSH-канала.',
    'SSH_CHANNEL_OPEN_FAILED' =>
      'Не удалось открыть SSH-канал. Причина неизвестна.',
    'contextChanged' =>
      'Параметры подключения или доверие изменились. История очищена.',
    'connectionLost' => 'SSH-подключение закрыто.',
    'cancelled' => 'Открытие отменено.',
    'shutdown' => 'Приложение завершает работу.',
    _ => 'Канал оболочки завершился с ошибкой.',
  };
  @override
  void dispose() {
    _hide();
    _closeRoutes();
    widget.owner.removeListener(_changed);
    super.dispose();
  }
}

class _ConsoleHistoryOutput extends StatefulWidget {
  const _ConsoleHistoryOutput({
    super.key,
    required this.owner,
    required this.profileId,
    required this.sessionId,
  });

  final ConsoleOwner owner;
  final String profileId, sessionId;

  @override
  State<_ConsoleHistoryOutput> createState() => _ConsoleHistoryOutputState();
}

class _ConsoleHistoryOutputState extends State<_ConsoleHistoryOutput> {
  final _positions = <String?>[null];

  @override
  Widget build(BuildContext context) {
    final page = widget.owner.archivedOutput(
      widget.profileId,
      widget.sessionId,
      cursor: _positions.last,
    );
    if (page == null) return const SizedBox.shrink();
    final next = page.nextCursor;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (page.truncated)
          const DeckNotice(
            message: 'Начало вывода было усечено.',
            tone: DeckTone.warning,
          ),
        DeckCode(
          key: ValueKey(_positions.last),
          label: 'Сохранённый вывод',
          text: page.rows.map((row) => row.text).join('\n'),
          maxHeight: 360,
        ),
        if (_positions.length > 1 || next != null)
          DeckActions(
            children: [
              DeckButton(
                onPressed: _positions.length == 1
                    ? null
                    : () => setState(() => _positions.removeLast()),
                child: const Text('Назад'),
              ),
              DeckButton(
                onPressed: next == null
                    ? null
                    : () => setState(() => _positions.add(next)),
                child: const Text('Дальше'),
              ),
            ],
          ),
      ],
    );
  }
}
