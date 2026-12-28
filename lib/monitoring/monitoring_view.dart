import 'package:flutter/material.dart' hide ConnectionState;

import 'monitoring_history.dart';

import '../domain/models.dart';
import '../domain/error_presentation.dart';
import '../ui/deck_components.dart';
import 'monitoring_models.dart';
import 'monitoring_owner.dart';
import 'network_traffic.dart';

String _emptyHistoryHint(MonitoringSnapshot? snapshot) {
  final connection = snapshot?.connection;
  final state = connection?.state;
  final reason = snapshot?.statusReason;
  if (state == ConnectionState.connected && snapshot != null) {
    final obstruction =
        [reason, ...snapshot.readings.values.map((r) => r.reason)]
            .whereType<MonitoringReason>()
            .where(
              (r) =>
                  r != MonitoringReason.waiting &&
                  r != MonitoringReason.baseline,
            )
            .firstOrNull;
    if (obstruction != null) {
      final notice = _reason(obstruction, connected: true);
      return '${notice.$1}. ${notice.$3}';
    }
    return 'Пока нет измерений за последний час. Дождитесь следующего сбора метрик.';
  }
  if (state == ConnectionState.needTrust)
    return 'Для сбора метрик проверьте ключ сервера SSH.';
  if (state == ConnectionState.needPassphrase)
    return 'Для сбора метрик введите парольную фразу ключа SSH.';
  if (connection?.failureCode case final code?) {
    final error = OperationPresentation.of(OperationFailure(code));
    return '${error.message} ${error.nextStep}';
  }
  return switch (state) {
    ConnectionState.disconnected ||
    ConnectionState.failed ||
    ConnectionState.cancelled => 'Для новых измерений подключитесь к серверу.',
    _ => 'Для сбора метрик проверьте состояние подключения SSH.',
  };
}

class MonitoringHistoryPanel extends StatelessWidget {
  const MonitoringHistoryPanel({
    super.key,
    required this.owner,
    required this.profileId,
    required this.connectionRevision,
  });
  final MonitoringOwner owner;
  final String profileId;
  final int connectionRevision;

  @override
  Widget build(BuildContext context) {
    final points = owner.history(profileId, connectionRevision);
    final snapshot = owner.snapshot(profileId);
    final current = snapshot.connectionRevision == connectionRevision;
    final partial = points.any(
      (p) =>
          p.cpu == null ||
          p.memory == null ||
          p.disk == null ||
          p.rates == null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (owner.historyError(profileId, connectionRevision)) ...[
          const DeckNotice(
            title: 'История мониторинга недоступна',
            message:
                'Не удалось прочитать или сохранить историю этого сервера.',
            nextStep: 'Повторите сохранение истории. Текущие метрики продолжают обновляться.',
            tone: DeckTone.warning,
          ),
          DeckButton(
            onPressed: () => owner.retryHistory(profileId, connectionRevision),
            child: const Text('Повторить сохранение истории'),
          ),
        ] else if (points.every(
          (p) =>
              p.cpu == null &&
              p.memory == null &&
              p.disk == null &&
              p.rates == null,
        ))
          Text(_emptyHistoryHint(current ? snapshot : null)),
        DeckHistory(
          points: HistoryCodec.chart(points),
          maxPoints: HistoryCodec.maxPoints,
          periodLabel: 'Последний час',
          fullSize: true,
          formatRate: formatRate,
          windowEnd: DateTime.fromMillisecondsSinceEpoch(
            owner.historyUtcNow,
            isUtc: true,
          ),
          quality: points.isEmpty
              ? 'empty'
              : partial
              ? 'incomplete'
              : 'known',
        ),
      ],
    );
  }
}

/// C11 notice for failures to refresh the server list.
class MonitoringControls extends StatelessWidget {
  const MonitoringControls({super.key, required this.owner});
  final MonitoringOwner owner;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: owner,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (owner.error != null)
          const DeckNotice(
            title: 'Мониторинг временно недоступен',
            message: 'Не удалось обновить список серверов для мониторинга.',
            nextStep: 'Список будет проверен повторно автоматически. Проверьте доступность локальных данных.',
          ),
      ],
    ),
  );
}

/// C07 header belongs to the profiles feature; C09/C10/C11/C18/C21 project metrics.
class MonitoringServerPanel extends StatelessWidget {
  const MonitoringServerPanel({
    super.key,
    required this.owner,
    required this.profileId,
    required this.header,
  });
  final MonitoringOwner owner;
  final String profileId;
  final Widget header;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: owner,
    child: header,
    builder: (context, child) => DeckSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child!,
          MonitoringReadings(
            snapshot: owner.snapshot(profileId),
            now: owner.now,
          ),
        ],
      ),
    ),
  );
}

class MonitoringReadings extends StatelessWidget {
  const MonitoringReadings({
    super.key,
    required this.snapshot,
    required this.now,
    this.compact = false,
    this.detailsOnly = false,
    this.reportedFailure,
  });
  final MonitoringSnapshot snapshot;
  final Duration now;
  final bool compact, detailsOnly;
  final FailureCode? reportedFailure;
  @override
  Widget build(BuildContext context) {
    final connection = snapshot.connection;
    final critical = snapshot.hasCritical(now),
        partial = snapshot.isPartial(now);
    final connected = connection?.state == ConnectionState.connected;
    Widget noticeFor(MonitoringReason reason, {String? metric}) {
      final notice = _reason(reason, connected: connected);
      return DeckNotice(
        title: metric == null ? notice.$1 : '$metric: ${notice.$1}',
        message: notice.$2,
        nextStep: notice.$3,
        tone: notice.$4,
      );
    }

    Widget noticesPanel() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connection?.failureCode != null &&
            connection?.failureCode != reportedFailure)
          DeckNotice(
            title: 'Состояние подключения',
            message: OperationPresentation.of(
              OperationFailure(connection!.failureCode!),
            ).message,
            nextStep: OperationPresentation.of(
              OperationFailure(connection.failureCode!),
            ).nextStep,
            tone: DeckTone.error,
          )
        else if (snapshot.statusReason != null)
          noticeFor(snapshot.statusReason!)
        else
          for (final kind in MetricKind.values)
            if (snapshot.readings[kind]!.reason != null &&
                snapshot.readings[kind]!.reason != MonitoringReason.baseline &&
                snapshot.readings[kind]!.reason != MonitoringReason.waiting)
              noticeFor(snapshot.readings[kind]!.reason!, metric: kind.label),
      ],
    );
    if (detailsOnly) return noticesPanel();
    if (compact)
      return Wrap(
        spacing: 24,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (connection != null)
            DeckStatus(
              label: _connectionLabel(connection.state),
              iconOnly: true,
              icon: connected ? Icons.power_outlined : Icons.link_off,
              tone: connected ? DeckTone.available : DeckTone.neutral,
            ),
          if (critical)
            const DeckStatus(
              label: 'Порог достигнут',
              tone: DeckTone.error,
              iconOnly: true,
              icon: Icons.error_outline,
            ),
          if (partial)
            const DeckStatus(
              label: 'Частичные данные',
              tone: DeckTone.warning,
              iconOnly: true,
              icon: Icons.warning_amber_rounded,
            ),
          if (!critical && !partial)
            DeckStatus(
              iconOnly: true,
              icon: Icons.check_circle_outline,
              label: snapshot.readings.values.every((r) => r.isFresh(now))
                  ? 'Данные актуальны'
                  : snapshot.collecting
                  ? 'Собираем данные'
                  : 'Нет свежих данных',
              tone: snapshot.readings.values.every((r) => r.isFresh(now))
                  ? DeckTone.available
                  : snapshot.collecting
                  ? DeckTone.running
                  : DeckTone.neutral,
            ),
          for (final kind in MetricKind.values)
            DeckMetric(
              compact: true,
              label: switch (kind) {
                MetricKind.cpu => 'Процессор (CPU)',
                MetricKind.memory => 'Оперативная память (RAM)',
                MetricKind.disk => 'Диск /',
              },
              icon: switch (kind) {
                MetricKind.cpu => Icons.memory_outlined,
                MetricKind.memory => Icons.developer_board_outlined,
                MetricKind.disk => Icons.storage_outlined,
              },
              value: snapshot.readings[kind]!.formattedPercent,
              unit: '%',
              contextLabel:
                  snapshot.readings[kind]!.isFresh(now) &&
                      !snapshot.readings[kind]!.isCritical(now)
                  ? null
                  : _metricStatus(kind, snapshot.readings[kind]!),
              tone: snapshot.readings[kind]!.isCritical(now)
                  ? DeckTone.error
                  : DeckTone.neutral,
            ),
        ],
      );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connection != null)
          DeckStatus(
            label: _connectionLabel(connection.state),
            tone: connected ? DeckTone.available : DeckTone.neutral,
          ),
        if (critical)
          const DeckStatus(label: 'Порог достигнут', tone: DeckTone.error),
        if (partial)
          const DeckStatus(label: 'Частичные данные', tone: DeckTone.warning),
        if (!critical && !partial)
          DeckStatus(
            label: snapshot.readings.values.every((r) => r.isFresh(now))
                ? 'Данные актуальны'
                : snapshot.collecting
                ? 'Собираем данные'
                : 'Нет свежих данных',
            tone: snapshot.collecting ? DeckTone.running : DeckTone.neutral,
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final kind in MetricKind.values)
              Expanded(
                child: DeckMetric(
                  label: kind.label,
                  value: snapshot.readings[kind]!.formattedPercent,
                  unit: '%',
                  contextLabel: _metricStatus(kind, snapshot.readings[kind]!),
                  tone: snapshot.readings[kind]!.isCritical(now)
                      ? DeckTone.error
                      : snapshot.readings[kind]!.isFresh(now)
                      ? DeckTone.available
                      : DeckTone.neutral,
                ),
              ),
          ],
        ),
        noticesPanel(),
      ],
    );
  }

  String _metricStatus(MetricKind kind, MetricReading reading) {
    if (reading.isCritical(now)) return 'Порог достигнут: ${kind.label} ≥ 90%';
    if (reading.isFresh(now)) return 'Актуально';
    if (reading.percent != null) {
      return switch (reading.reason) {
        MonitoringReason.sourceUnavailable ||
        MonitoringReason.invalidResponse ||
        MonitoringReason.timeout ||
        MonitoringReason.outputLimit ||
        MonitoringReason.localCapacity ||
        MonitoringReason.channelLimit ||
        MonitoringReason.openFailed ||
        MonitoringReason.cleanupPending => 'Устарело: данные недоступны',
        _ => 'Устарело',
      };
    }
    if (reading.reason == MonitoringReason.baseline)
      return 'Ожидаем следующий замер CPU';
    return 'Нет данных';
  }
}

String _connectionLabel(ConnectionState state) => switch (state) {
  ConnectionState.disconnected => 'Не подключён',
  ConnectionState.connecting => 'Подключаемся',
  ConnectionState.needTrust => 'Ожидает подтверждения ключа',
  ConnectionState.needPassphrase => 'Ожидает passphrase',
  ConnectionState.authenticating => 'Проверяем учётные данные',
  ConnectionState.connected => 'Подключён',
  ConnectionState.cancelled => 'Подключение отменено',
  ConnectionState.failed => 'Ошибка подключения',
};
String monitoringFailureTitle(MonitoringReason reason) =>
    _reason(reason, connected: true).$1;

(String, String, String, DeckTone) _reason(
  MonitoringReason reason, {
  required bool connected,
}) => switch (reason) {
  MonitoringReason.waiting => (
    'Ожидаем подключения',
    'Данные появятся после успешного SSH-подключения.',
    'При необходимости выберите сервер и подтвердите ключ или введите passphrase.',
    DeckTone.neutral,
  ),
  MonitoringReason.baseline => (
    'Ожидаем CPU',
    'Для CPU нужны два последовательных замера.',
    'Следующий замер выполняется автоматически.',
    DeckTone.neutral,
  ),
  MonitoringReason.unsupportedOs => (
    'Мониторинг недоступен для этой ОС',
    'Базовый мониторинг поддерживает Linux.',
    'Подключите Linux-сервер. После изменения среды переподключитесь.',
    DeckTone.warning,
  ),
  MonitoringReason.sourceUnavailable => (
    'Данные мониторинга недоступны',
    'Не удалось получить один или несколько показателей.',
    connected
        ? 'Проверьте права и доступность sh, uname, df и /proc на сервере. Сбор повторится автоматически.'
        : 'Выберите сервер и нажмите «Подключиться». Затем проверьте права и доступность Linux-счётчиков.',
    DeckTone.warning,
  ),
  MonitoringReason.invalidResponse => (
    'Данные мониторинга недоступны',
    'Сервер вернул непригодные данные.',
    'Проверьте Linux-счётчики и доступность df -Pk /. Следующий сбор выполняется автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.timeout => (
    'Замер не завершён',
    'Сервер не ответил на сбор за отведённое время.',
    'Проверьте доступность сервера. Следующий сбор выполняется автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.outputLimit => (
    'Замер отклонён',
    'Ответ сервера превысил допустимый объём.',
    'Проверьте окружение SSH и вывод Linux-счётчиков. Следующий сбор выполняется автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.localCapacity => (
    'Нет свободного SSH-канала',
    'Заняты все локальные слоты этого подключения.',
    'Закройте ненужные консоли или дождитесь завершения работы. Сбор повторится автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.channelLimit => (
    'Достигнут лимит SSH-сессий',
    'Сервер сообщил, что не может открыть ещё одну сессию.',
    'Освободите ненужные сессии. Сбор повторится автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.openFailed => (
    'SSH-канал не открыт',
    'Сервер отклонил запрос на открытие канала.',
    'Проверьте журнал SSH-сервера. Сбор повторится автоматически.',
    DeckTone.warning,
  ),
  MonitoringReason.cleanupPending => (
    'Предыдущий сбор ещё закрывается',
    'Новый канал не создаётся до завершения предыдущего.',
    'Дождитесь ответа сервера. Если ожидание не заканчивается, выберите сервер и переподключитесь.',
    DeckTone.warning,
  ),
  MonitoringReason.disconnected => (
    'Нет подключения',
    'Текущие нагрузки неизвестны.',
    'После обрыва SSH выполняются автоповторы с ограниченной задержкой. Состояние и ручное подключение доступны в настройках сервера.',
    DeckTone.neutral,
  ),
  MonitoringReason.paused => (
    'Мониторинг приостановлен',
    'Последние значения не являются текущими.',
    'Вернитесь на экран «Серверы», чтобы возобновить сбор.',
    DeckTone.neutral,
  ),
  MonitoringReason.stopped => (
    'Мониторинг остановлен',
    'Автоматический сбор сейчас не выполняется.',
    'Сбор возобновится при следующем запуске приложения.',
    DeckTone.neutral,
  ),
};
