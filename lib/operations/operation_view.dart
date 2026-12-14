import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/actor.dart';
import '../domain/models.dart';
import '../ui/deck_components.dart';
import 'operation_owner.dart';

typedef RevokeOperationGrant = Future<void> Function(
  String clientId,
  int version,
);

class OperationView extends StatefulWidget {
  const OperationView({
    super.key,
    required this.owner,
    required this.actor,
    required this.profileId,
    required this.serverLabel,
    required this.onReconcile,
    required this.onRevoke,
  });
  final OperationOwner owner;
  final UiActor actor;
  final String profileId, serverLabel;
  final VoidCallback onReconcile;
  final RevokeOperationGrant onRevoke;
  @override
  State<OperationView> createState() => _OperationViewState();
}

String _kind(LocalOperation r) => switch (r.kind) {
  'exec' => 'Команда SSH',
  'restart' => 'Перезапуск службы',
  'write' => 'Запись файла',
  _ => 'Операция',
};
String _status(LocalOperation r) => r.cancelling
    ? 'Запрошена остановка'
    : switch (r.state) {
        'queued' => 'В очереди',
        'running' => 'Выполняется',
        'completed' => 'Выполнено',
        'failed' => 'Ошибка',
        'cancelled' => 'Отменено',
        _ => 'Результат неизвестен',
      };
bool _active(LocalOperation r) => r.state == 'queued' || r.state == 'running';
String _time(int utc) =>
    DateTime.fromMillisecondsSinceEpoch(utc, isUtc: true).toIso8601String();

class _OperationViewState extends State<OperationView> {
  String? _selected, _error;
  int _page = 0, _generation = 0;
  bool _busy = false;
  Timer? _timer;
  LocalOperation? _rendered;
  bool _hasOutput = false;
  DialogRoute<bool>? _prompt;

  void _reset() {
    _generation++;
    _rendered = null;
    _selected = null;
    _error = null;
    _busy = false;
    _page = 0;
    _timer?.cancel();
    final route = _prompt;
    _prompt = null;
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
  }

  @override
  void didUpdateWidget(OperationView old) {
    super.didUpdateWidget(old);
    if (widget.profileId != old.profileId ||
        widget.actor != old.actor ||
        widget.owner != old.owner)
      _reset();
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  void _select(String? id) {
    _timer?.cancel();
    setState(() {
      _selected = id;
      _rendered = null;
      _error = null;
    });
    if (id != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _selected != id) return;
        try {
          final current = widget.owner.localSummary(
            widget.actor,
            widget.profileId,
            id,
          );
          if (!_active(current) &&
              _rendered == current &&
              _hasOutput == widget.owner.outputs.available(id))
            return;
        } catch (_) {
          timer.cancel();
        }
        setState(() {});
      });
    }
  }

  Future<void> _confirm(LocalOperation row, {required bool revoke}) async {
    if (_busy || _selected != row.id) return;
    final generation = _generation;
    final target = widget.serverLabel;
    final navigator = Navigator.of(context);
    final route = _prompt = DialogRoute<bool>(
      context: context,
      builder: (context) => DeckDialogLayout(
        title: revoke ? 'Отозвать доступ MCP?' : 'Остановить операцию?',
        target: Text('${row.clientName} · ${row.clientId} · v${row.version}'),
        child: Text(
          revoke
              ? 'Клиент потеряет доступ ко всем серверам. ServerDeck запросит остановку его активных операций. Действия на сервере могут продолжиться.'
              : '$target · ${_kind(row)} · ${row.id}\nОстановка не отменяет уже внесённые изменения. Проверьте итоговое состояние.',
        ),
        actions: [
          DeckButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          DeckButton(
            kind: DeckButtonKind.danger,
            onPressed: () => Navigator.pop(context, true),
            child: Text(revoke ? 'Подтвердить отзыв' : 'Подтвердить остановку'),
          ),
        ],
      ),
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final confirmed = await navigator.push(route);
      if (!mounted ||
          generation != _generation ||
          confirmed != true ||
          _selected != row.id)
        return;
      if (revoke) {
        await widget.onRevoke(row.clientId, row.version);
      } else {
        await widget.owner.cancel(widget.actor, row.id);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        _error = error is OperationFailure && error.code == FailureCode.conflict
            ? 'Разрешение изменилось. Проверьте текущего владельца в настройках MCP.'
            : revoke
            ? 'Проверьте состояние разрешения в настройках MCP.'
            : 'Остановка не подтверждена. Проверьте состояние операции.';
      }
    } finally {
      if (mounted && generation == _generation)
        setState(() {
          _busy = false;
          _prompt = null;
        });
    }
  }

  Widget _list() {
    final page = widget.owner.localHistory(
      widget.actor,
      widget.profileId,
      _page,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckSectionHeader(
          title: 'История операций',
          description: widget.serverLabel,
        ),
        if (page.items.isEmpty)
          const DeckNotice(
            title: 'Операций пока нет',
            message: 'Здесь появятся команды MCP для этого сервера.',
          ),
        for (final item in page.items)
          DeckListItem(
            key: ValueKey(item.id),
            title: '${_kind(item)} · ${item.clientName}',
            description:
                '${_time(item.createdAt)} · ${item.durationMs} мс${item.previousTarget ? ' · Прежняя цель' : ''}',
            trailing: DeckStatus(label: _status(item)),
            error: item.state == 'failed',
            onTap: () => _select(item.id),
          ),
        if (page.total > 25)
          DeckPagination(
            page: page.page,
            total: page.total,
            hasMore: (page.page + 1) * 25 < page.total,
            onPageChanged: (v) => setState(() => _page = v),
          ),
      ],
    );
  }

  Widget _details(String id) {
    final details = widget.owner.localDetails(
      widget.actor,
      widget.profileId,
      id,
    );
    final row = details.item, output = details.output;
    _rendered = row;
    _hasOutput = output != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckSectionHeader(title: _kind(row), description: widget.serverLabel),
        if (row.previousTarget)
          const DeckNotice(
            title: 'Прежняя цель',
            message: 'Адрес, пользователь или ключ сервера изменились. Эти данные относятся к прошлому подключению.',
            tone: DeckTone.warning,
          ),
        if (_active(row))
          DeckProgress(label: _status(row))
        else
          DeckStatus(
            label: _status(row),
            tone: switch (row.state) {
              'completed' => DeckTone.success,
              'failed' => DeckTone.error,
              'unknown' => DeckTone.warning,
              _ => DeckTone.neutral,
            },
          ),
        DeckActions(
          children: [
            if (_active(row) && !row.cancelling)
              DeckButton(
                onPressed: _busy ? null : () => _confirm(row, revoke: false),
                child: const Text('Остановить'),
              ),
            if (row.canRevoke)
              DeckButton(
                onPressed: _busy ? null : () => _confirm(row, revoke: true),
                child: const Text('Отозвать доступ'),
              ),
            if (row.state == 'unknown' && !row.previousTarget)
              DeckButton(
                onPressed: _busy
                    ? null
                    : () {
                        _select(null);
                        widget.onReconcile();
                      },
                child: const Text('Сверить'),
              ),
          ],
        ),
        if (_error != null) DeckNotice(message: _error!, tone: DeckTone.error),
        if (row.state == 'unknown')
          const DeckNotice(
            title: 'Завершение не подтверждено',
            message: 'Перед повторным запуском проверьте состояние сервера и историю операций.',
            tone: DeckTone.warning,
          ),
        DeckKeyValue(
          label: 'Владелец',
          value: '${row.clientName} · ${row.clientId} · v${row.version}',
        ),
        DeckKeyValue(label: 'Операция', value: id),
        DeckTimestamp(
          label: 'Регистрация',
          value: DateTime.fromMillisecondsSinceEpoch(
            row.createdAt,
            isUtc: true,
          ),
        ),
        DeckKeyValue(label: 'Длительность', value: '${row.durationMs} мс'),
        if (row.exitCode != null)
          DeckKeyValue(label: 'Код завершения', value: '${row.exitCode}'),
        if (row.reason != null)
          DeckKeyValue(label: 'Причина', value: row.reason!),
        if (details.command != null)
          DeckCode(
            label: 'Выполняемая команда',
            text: details.command,
            allowCopy: false,
          ),
        if (row.truncated || output?.truncated == true)
          const DeckNotice(
            message: 'Часть вывода потеряна.',
            tone: DeckTone.warning,
          ),
        if (output == null)
          const DeckStatus(
            label: 'Вывод недоступен',
            tone: DeckTone.unavailable,
          )
        else ...[
          if (output.stdout.isEmpty && output.stderr.isEmpty)
            const DeckStatus(label: 'Нет вывода'),
          if (output.stdout.isNotEmpty)
            DeckLogMessage(source: 'stdout', message: output.stdout),
          if (output.stderr.isNotEmpty)
            DeckLogMessage(source: 'stderr', message: output.stderr),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.owner.revision,
    builder: (context, _) {
      final id = _selected;
      Widget body;
      try {
        body = id == null ? _list() : _details(id);
      } catch (_) {
        body = const DeckNotice(
          title: 'Операции недоступны',
          message: 'Проверьте доступность хранилища и срок хранения записи.',
          tone: DeckTone.warning,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (id != null)
            DeckButton(
              onPressed: _busy ? null : () => _select(null),
              child: const Text('К истории операций'),
            ),
          body,
        ],
      );
    },
  );
}
