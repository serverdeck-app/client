import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../ui/deck_components.dart';
import '../runtime/update_activity.dart';
import 'update_owner.dart';

// Stable release numbers have three unsigned 16-bit components (contract 006).
int? _releaseOrder(String? version) {
  if (version == null) return null;
  final parts = version.split('.');
  if (parts.length != 3) return null;
  var order = 0;
  for (final part in parts) {
    final number = int.tryParse(part);
    if (number == null || number < 0 || number > 65535 || '$number' != part) {
      return null;
    }
    order = order * 65536 + number;
  }
  return order;
}

UpdateOutcome? _visibleOutcome(UpdateOutcome? outcome, int? prepared) {
  if (outcome?.state != 'failed' || prepared == null) return outcome;
  if (outcome?.code == 'RECOVERY_REQUIRED') return outcome;
  final target = _releaseOrder(outcome?.targetVersion);
  return target != null && target < prepared ? null : outcome;
}

const _explicitRetry =
    'Обычный запуск не повторит установку. Для повтора нажмите «Обновить и перезапустить».';

String _failure(String? code) => switch (code) {
  'UPDATE_NOT_CONFIGURED' => 'Источник обновлений не настроен для этой сборки.',
  'NETWORK_UNAVAILABLE' =>
    'Источник обновлений недоступен. Проверьте подключение.',
  'TIMEOUT' => 'Источник обновлений не ответил вовремя.',
  'SOURCE_UNTRUSTED' || 'INVALID_CATALOG' =>
    'Не удалось подтвердить подлинность каталога обновлений.',
  'SOURCE_EXPIRED' => 'Срок действия каталога обновлений истёк.',
  'SOURCE_CHANGED' =>
    'Состав выбранного выпуска изменился. Проверьте обновления заново.',
  'RELEASE_REVOKED' => 'Выбранный выпуск больше не доступен в каталоге.',
  'RELEASE_INCOMPATIBLE' =>
    'Новый выпуск несовместим с этой программой или форматом данных.',
  'INVALID_ARTIFACT' => 'Скачанный установщик не прошёл проверку целостности.',
  'DISK_SPACE' => 'Недостаточно свободного места для обновления.',
  'OWNER_RUNNING' => 'Для установки выйдите из ServerDeck через меню трея.',
  'BUSY' => 'Другая операция обновления ещё не завершена.',
  'SCHEDULER_UNAVAILABLE' => 'Система не подтвердила задачу автообновления.',
  'AUTO_HELPER_UNSUPPORTED' => 'Для этого выпуска доступна ручная загрузка.',
  'LEGACY_HELPER_UNSUPPORTED' => 'Установщик этого выпуска не поддерживает проверку при отзыве последней версии. Повторите проверку позже.',
  'MANUAL_PENDING' => 'Ожидает применения вручную подготовленный выпуск.',
  'OWNER_OTHER_LOGON' => 'Обновление ждёт активного сеанса пользователя.',
  'GUI_LAUNCH_FAILED' => 'Не удалось снова открыть ServerDeck.',
  'UPDATE_INTERRUPTED' => 'Установка обновления прервалась.',
  'CANCELLED' => 'Проверка или скачивание отменены.',
  'RECOVERY_REQUIRED' =>
    defaultTargetPlatform == TargetPlatform.windows
        ? 'Файлы установки требуют восстановления полным доверенным установщиком.'
        : 'Завершите ServerDeck через меню трея. Замените каталог приложения сохранённой копией. Путь указан в поле backup файла restore.json в каталоге данных ServerDeck.',
  _ => 'Не удалось прочитать или сохранить состояние обновления.',
};
String _modeLabel(UpdateMode mode) => switch (mode) {
  UpdateMode.automatic => 'Автоматически',
  UpdateMode.notify => 'Только уведомлять',
  UpdateMode.manual => 'Вручную',
};

String _installerSize(int bytes) {
  const kib = 1024, mib = kib * 1024, gib = mib * 1024;
  if (bytes >= gib) return '${(bytes / gib).toStringAsFixed(1)} ГиБ';
  if (bytes >= mib) return '${(bytes / mib).toStringAsFixed(1)} МиБ';
  if (bytes >= kib) return '${(bytes / kib).toStringAsFixed(1)} КиБ';
  return '$bytes Б';
}

DateTime? _date(int? seconds) {
  if (seconds == null || seconds > 8640000000000) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}

List<Widget> _offerSummary(UpdateOffer offer) => [
  DeckKeyValue(label: 'Новая версия', value: offer.version),
  DeckKeyValue(
    label: 'Размер установщика',
    value: _installerSize(offer.setupSize),
  ),
];

List<Widget> _offerDetails(UpdateOffer offer) => [
  DeckTimestamp(label: 'Дата выпуска', value: _date(offer.publishedUtc)),
  DeckKeyValue(label: 'Платформа', value: offer.platform),
  DeckCapability(
    title: 'Совместимость выпуска',
    reason:
        '${offer.compatibilityReason.isEmpty ? 'Совместим с текущей программой и форматом данных.' : offer.compatibilityReason} ABI ${offer.bootstrapAbi}; формат данных ${offer.storeFormat}.',
    tone: DeckTone.available,
    statusLabel: 'Совместимо',
  ),
  DeckKeyValue(
    label: 'Что нового',
    value: offer.notes.isEmpty ? 'Описание выпуска отсутствует.' : offer.notes,
  ),
];

Widget _transferProgress(UpdateSnapshot snapshot) => DeckProgress(
  label: snapshot.total == null
      ? '${snapshot.bytes} байт · общий объём загрузки не сообщён'
      : '${snapshot.bytes} из ${snapshot.total} байт',
  value: snapshot.total == null || snapshot.total == 0
      ? null
      : snapshot.bytes / snapshot.total!,
);

/// One confirmation is bound to the displayed package and its current owner.
class UpdateRestartPrompt {
  DialogRoute<UpdateSnapshot>? _route;
  bool _retired = false;

  void retire() {
    _retired = true;
    final route = _route;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  Future<String?> request(
    BuildContext context,
    UpdateOwner owner,
    Future<bool> Function(String, String) callback, {
    required bool Function() isCurrent,
  }) async {
    if (_retired || _route != null || !owner.canRestart || !isCurrent())
      return null;
    const changedSelection =
        'Готовность выбранного выпуска изменилась. Если установка ещё доступна, подтвердите её заново.';
    final route = DialogRoute<UpdateSnapshot>(
      context: context,
      builder: (_) =>
          _RestartDialog(owner: owner, current: () => !_retired && isCurrent()),
    );
    _route = route;
    try {
      final selected = await Navigator.of(context).push(route);
      if (_retired || !isCurrent() || selected == null) return null;
      final version = selected.preparedVersion!,
          preparedId = selected.preparedId!;
      bool matchesSelection() =>
          owner.snapshot.preparedVersion == version &&
          owner.snapshot.preparedId == preparedId &&
          owner.snapshot.preparedAuthority == selected.preparedAuthority &&
          (selected.preparedAuthority != 'automatic' ||
              owner.snapshot.policyGeneration == selected.policyGeneration);
      if (!owner.canRestart || !matchesSelection()) return changedSelection;
      final accepted = await callback(version, preparedId);
      if (_retired || !isCurrent() || accepted) return null;
      await owner.refresh();
      if (_retired || !isCurrent()) return null;
      if (owner.error != null)
        return 'Не удалось прочитать состояние пакета после отказа в перезапуске.';
      if (!matchesSelection()) return changedSelection;
      return 'Перезапуск отклонён. Если пакет по-прежнему готов, можно повторить попытку.';
    } finally {
      _route = null;
    }
  }
}

/// Keep the same C14 open through the fresh check and any download. Once
/// displayed, the exact confirmation target never tracks subsequent changes.
class _RestartDialog extends StatefulWidget {
  const _RestartDialog({required this.owner, required this.current});
  final UpdateOwner owner;
  final bool Function() current;
  @override
  State<_RestartDialog> createState() => _RestartDialogState();
}

class _RestartDialogState extends State<_RestartDialog> {
  UpdateSnapshot? selected;
  UpdateOffer? offer;
  String? failure, requested;
  bool admitting = true;
  UpdateOwner get owner => widget.owner;

  @override
  void initState() {
    super.initState();
    owner.addListener(_changed);
    unawaited(_begin());
  }

  Future<void> _begin() async {
    if (!widget.current()) return;
    final accepted = await owner.checkForRestart();
    if (!mounted || !widget.current()) return;
    admitting = false;
    if (!accepted)
      failure = _failure(owner.error ?? owner.snapshot.code ?? 'BUSY');
    _changed();
  }

  @override
  void dispose() {
    owner.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted || !widget.current() || admitting || selected != null) return;
    final s = owner.snapshot;
    setState(() {
      if (failure != null) return;
      if (owner.error != null) {
        failure = _failure(owner.error);
        return;
      }
      offer = null;
      if (s.active) return;
      if (s.state == UpdateState.ready &&
          owner.canRestart &&
          (requested == null || s.preparedVersion == requested)) {
        selected = s;
        return;
      }
      final latest = s.offer;
      if (requested == null &&
          s.state == UpdateState.available &&
          latest != null &&
          s.code != 'LEGACY_HELPER_UNSUPPORTED' &&
          (_releaseOrder(latest.version) ?? -1) >
              (_releaseOrder(s.preparedVersion) ?? -1)) {
        offer = latest;
        return;
      }
      failure = _failure(s.code ?? s.preparedCode ?? 'SOURCE_CHANGED');
    });
  }

  Future<void> _download(UpdateOffer target) async {
    if (admitting || !widget.current() || owner.snapshot.offer?.id != target.id)
      return;
    setState(() {
      admitting = true;
      requested = target.version;
      offer = null;
    });
    await owner.download(target);
    if (!mounted || !widget.current()) return;
    admitting = false;
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final package = selected, target = offer, error = failure;
    final s = owner.snapshot;
    return DeckDialogLayout(
      title: package != null
          ? 'Обновить до ${package.preparedVersion} и перезапустить?'
          : error != null
          ? 'Обновление не подготовлено'
          : target != null
          ? 'Доступна версия ${target.version}'
          : s.state == UpdateState.verifying
          ? 'Проверяем установщик'
          : s.state == UpdateState.downloading || requested != null
          ? 'Скачиваем установщик'
          : 'Проверяем обновления',
      child: package != null
          ? const Text(
              'Данные будут сохранены, SSH-подключения и MCP закроются. После перезапуска мониторинг начнёт новые подключения.',
            )
          : error != null
          ? Text(error)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (target != null) ...[
                  ..._offerSummary(target),
                  ..._offerDetails(target),
                  const Text(
                    'Проверенное обновление установится при следующем запуске.',
                  ),
                ] else ...[
                  if (s.state == UpdateState.downloading) _transferProgress(s),
                  const Text(
                    'SSH и MCP продолжают работать. Закрытие окна отменит перезапуск. Начатая подготовка продолжится.',
                  ),
                ],
              ],
            ),
      actions: [
        DeckButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            error != null
                ? 'Закрыть'
                : (package != null || target != null)
                ? 'Отмена'
                : 'Отменить перезапуск',
          ),
        ),
        if (package != null)
          DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: () => Navigator.pop(context, package),
            child: const Text('Обновить и перезапустить'),
          )
        else if (error == null && target != null)
          DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: () => _download(target),
            child: Text('Скачать ${target.version}'),
          ),
      ],
    );
  }
}

/// Global settings content. The runtime owns its route and every nested prompt;
/// this widget only presents state and requests explicit consent through C14.
class UpdateView extends StatefulWidget {
  const UpdateView({
    super.key,
    required this.owner,
    this.onRestart,
    this.automaticUpdateWait,
  });
  final UpdateOwner owner;
  final Future<bool> Function(String version, String preparedId)? onRestart;
  final ValueListenable<UpdateBlocker?>? automaticUpdateWait;
  @override
  State<UpdateView> createState() => _UpdateViewState();
}

class _UpdateViewState extends State<UpdateView> {
  bool _pending = false;
  String? _restartError;
  final _prompt = UpdateRestartPrompt();

  @override
  void dispose() {
    _prompt.retire();
    super.dispose();
  }

  Future<void> _restart() => _run(() async {
    final owner = widget.owner, callback = widget.onRestart;
    if (callback == null) return;
    bool current() =>
        mounted &&
        identical(owner, widget.owner) &&
        callback == widget.onRestart;
    final error = await _prompt.request(
      context,
      owner,
      callback,
      isCurrent: current,
    );
    if (current()) setState(() => _restartError = error);
  });

  Future<void> _run(Future<void> Function() action) async {
    if (_pending) return;
    setState(() => _pending = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _pending = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.owner,
    builder: (context, _) {
      final owner = widget.owner,
          snapshot = owner.snapshot,
          offer = snapshot.offer,
          prepared = _releaseOrder(snapshot.preparedVersion),
          application = _visibleOutcome(snapshot.lastOutcome, prepared),
          checkOutcome = _visibleOutcome(snapshot.lastCheckOutcome, prepared);
      final installed =
          application?.state == 'installed' &&
          application?.targetVersion == snapshot.currentVersion &&
          application?.code == null;
      return SingleChildScrollView(
        child: DeckFormSection(
          title: 'Обновления',
          children: [
            DeckSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 24,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DeckKeyValue(
                        label: 'Текущая версия',
                        value: snapshot.currentVersion,
                        valueStyle: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (installed)
                        const DeckStatus(
                          label: 'Обновление установлено',
                          tone: DeckTone.success,
                        ),
                      if (!installed || snapshot.state != UpdateState.idle)
                        DeckStatus(
                          label: switch (snapshot.state) {
                            UpdateState.idle => 'Ожидание проверки',
                            UpdateState.checking => 'Проверяем обновления',
                            UpdateState.current =>
                              'Установлена актуальная версия',
                            UpdateState.available => 'Доступно обновление',
                            UpdateState.downloading => 'Скачиваем установщик',
                            UpdateState.verifying => 'Проверяем установщик',
                            UpdateState.ready => 'Обновление готово',
                            UpdateState.failed =>
                              'Не удалось завершить проверку или скачивание',
                          },
                          tone: snapshot.active
                              ? DeckTone.running
                              : snapshot.state == UpdateState.failed
                              ? DeckTone.warning
                              : DeckTone.neutral,
                        ),
                      if (offer != null) ..._offerSummary(offer),
                      if (widget.onRestart != null && owner.canRestart)
                        DeckButton(
                          kind: DeckButtonKind.primary,
                          onPressed: _pending ? null : _restart,
                          child: const Text('Обновить и перезапустить'),
                        ),
                      if (snapshot.state == UpdateState.available)
                        DeckButton(
                          kind: DeckButtonKind.primary,
                          onPressed:
                              _pending ||
                                  owner.error != null ||
                                  offer == null ||
                                  snapshot.code == 'LEGACY_HELPER_UNSUPPORTED'
                              ? null
                              : () => unawaited(owner.download(offer)),
                          child: const Text('Скачать обновление'),
                        ),
                      if (snapshot.active)
                        DeckButton(
                          onPressed: _pending
                              ? null
                              : () => unawaited(owner.cancel()),
                          child: const Text('Отменить'),
                        ),
                      if (owner.error != null)
                        DeckButton(
                          onPressed: _pending
                              ? null
                              : () => unawaited(owner.refresh()),
                          child: const Text('Повторить чтение состояния'),
                        ),
                      DeckButton(
                        kind:
                            snapshot.state == UpdateState.available ||
                                owner.canRestart
                            ? DeckButtonKind.secondary
                            : DeckButtonKind.primary,
                        onPressed: _pending || snapshot.active
                            ? null
                            : () => unawaited(owner.check()),
                        child: const Text('Проверить сейчас'),
                      ),
                    ],
                  ),
                  if (snapshot.state == UpdateState.available ||
                      snapshot.state == UpdateState.downloading)
                    const SizedBox(height: 8),
                  if (snapshot.state == UpdateState.available)
                    const Text(
                      'После скачивания и проверки обновление установится при следующем запуске. Профили, настройки и учётные данные сохранятся.',
                    ),
                  if (snapshot.state == UpdateState.downloading)
                    _transferProgress(snapshot),
                  const Divider(height: 24),
                  Wrap(
                    spacing: 32,
                    runSpacing: 8,
                    children: [
                      DeckKeyValue(
                        label: 'Последняя попытка',
                        value: _checkTime(snapshot.lastAttempt),
                      ),
                      DeckKeyValue(
                        label: 'Последняя успешная проверка',
                        value: _checkTime(snapshot.lastSuccess),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Режим обновлений'),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<UpdateMode>(
                  isDense: true,
                  isExpanded: true,
                  value: snapshot.mode,
                  items: [
                    for (final mode in UpdateMode.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(_modeLabel(mode)),
                      ),
                  ],
                  onChanged: _pending
                      ? null
                      : (value) {
                          if (value != null)
                            unawaited(_run(() => owner.setMode(value)));
                        },
                ),
              ),
            ),
            Text(switch (snapshot.mode) {
              UpdateMode.automatic => 'ServerDeck проверяет выпуски раз в минуту и автоматически скачивает и устанавливает обновления, когда приложение свободно.',
              UpdateMode.notify => 'ServerDeck проверяет выпуски раз в минуту. Скачивание запускается вручную.',
              UpdateMode.manual => 'Проверка и скачивание запускаются вручную.',
            }),
            if (snapshot.schedulerCode != null) ...[
              DeckNotice(
                title: snapshot.mode == UpdateMode.automatic
                    ? 'Фоновое расписание недоступно'
                    : 'Не удалось удалить задачу автообновления',
                message: snapshot.mode == UpdateMode.automatic
                    ? _failure(snapshot.schedulerCode)
                    : 'Автообновление выключено. Система ещё не подтвердила удаление задачи.',
                tone: DeckTone.warning,
              ),
              DeckButton(
                onPressed: _pending
                    ? null
                    : () => unawaited(_run(owner.retrySchedule)),
                child: Text(
                  snapshot.mode == UpdateMode.automatic
                      ? 'Повторить настройку расписания'
                      : 'Повторить удаление задачи',
                ),
              ),
            ],
            if (application case final outcome? when !installed)
              DeckNotice(
                title: switch (outcome.state) {
                  'installed' => 'Обновление установлено',
                  'applying' => 'Применяется обновление',
                  'waiting' => 'Установка ожидает',
                  _ => 'Обновление не установлено',
                },
                message: [
                  if (outcome.targetVersion != null)
                    'Версия ${outcome.targetVersion}.',
                  if (outcome.code != null) _failure(outcome.code),
                ].join(' '),
                tone: outcome.state == 'failed'
                    ? DeckTone.warning
                    : DeckTone.neutral,
              ),
            if (checkOutcome case final check?
                when check.code != null &&
                    check.code != snapshot.code &&
                    check.code != application?.code)
              DeckNotice(
                title: check.stage == 'handoff'
                    ? 'Установка обновления не началась'
                    : check.state == 'waiting'
                    ? 'Проверка ждёт продолжения'
                    : 'Последняя проверка не завершилась',
                message: check.stage == 'handoff' && check.code == 'CANCELLED'
                    ? 'Разрешение на автоматическое обновление изменилось.'
                    : _failure(check.code),
                tone: DeckTone.warning,
              ),
            if (owner.error != null || snapshot.code != null)
              DeckNotice(
                title: 'Обновление не завершено',
                message: _failure(owner.error ?? snapshot.code),
                nextStep: 'Рабочая установка и пользовательские данные сохраняются. Повторите проверку, когда будете готовы.',
                tone: DeckTone.warning,
              ),
            if (snapshot.preparedVersion != null &&
                (snapshot.state != UpdateState.ready ||
                    snapshot.preparedVersion != offer?.version ||
                    snapshot.preparedCode != null))
              DeckNotice(
                title: 'Ранее подготовлено ${snapshot.preparedVersion}',
                message:
                    snapshot.startupAttempted &&
                        snapshot.preparedAuthority == 'manual' &&
                        snapshot.preparedCode == null
                    ? _explicitRetry
                    : snapshot.preparedCode == null
                    ? 'Комплект сохранён для следующего запуска и будет повторно проверен перед применением. '
                          'Подготовка другого выпуска заменит его только после успешного скачивания и проверки.'
                    : '${_failure(snapshot.preparedCode)} Сохранённые файлы остаются на диске. Другой выпуск требует отдельного подтверждения.',
                tone: snapshot.preparedCode == null
                    ? DeckTone.neutral
                    : DeckTone.warning,
              ),
            if (offer != null) ..._offerDetails(offer),
            if (_restartError != null)
              DeckNotice(
                title: 'Обновление не начато',
                message: _restartError!,
                tone: DeckTone.warning,
              ),
            if (snapshot.state == UpdateState.ready)
              DeckNotice(
                title: 'Установщик проверен',
                message: snapshot.preparedAuthority == 'automatic'
                    ? 'Выпуск готов к автоматическому применению.'
                    : snapshot.startupAttempted
                    ? _explicitRetry
                    : widget.onRestart == null
                    ? 'Когда будете готовы, выйдите из ServerDeck через меню трея, затем снова запустите программу. Обновление применится до открытия данных.'
                    : 'Можно обновить и перезапустить приложение сейчас или продолжить работу и запустить его позже. Обновление применится до открытия данных.',
                nextStep: 'Текущие SSH-подключения продолжают работать до вашего выхода.',
                tone: DeckTone.success,
              ),
            if (owner.canRestart &&
                snapshot.preparedAuthority == 'automatic' &&
                widget.automaticUpdateWait != null)
              ValueListenableBuilder<UpdateBlocker?>(
                valueListenable: widget.automaticUpdateWait!,
                builder: (context, blocker, _) => blocker == null
                    ? const SizedBox.shrink()
                    : Text(blocker.message),
              ),
          ],
        ),
      );
    },
  );
  String _checkTime(int? seconds) {
    final date = _date(seconds);
    if (date == null) return 'Нет данных';
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}.${two(date.month)}.${date.year}  '
        '${two(date.hour)}:${two(date.minute)}:${two(date.second)} UTC';
  }
}
