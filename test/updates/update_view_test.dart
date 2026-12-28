import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/runtime/owned_settings_route.dart';
import 'package:serverdeck/ui/deck_components.dart';
import 'package:serverdeck/updates/update_owner.dart';
import 'package:serverdeck/updates/update_view.dart';

const _offer = UpdateOffer(
  id: '10000000-0000-4000-8000-000000000001',
  version: '0.2.0',
  notes: 'Новые возможности и исправления',
  publishedUtc: 1700000000,
  setupSize: 123456,
  platform: 'windows-x64',
  bootstrapAbi: 1,
  storeFormat: 2,
  compatibility: 'compatible',
  compatibilityReason: 'Выпуск совместим с этой установкой.',
);

final class _Port implements UpdatePort {
  UpdateSnapshot value = const UpdateSnapshot(
    currentVersion: '0.1.0',
    state: UpdateState.available,
    mode: UpdateMode.manual,
    offer: _offer,
  );
  int downloads = 0, checks = 0, deferrals = 0, cancels = 0;
  String? confirmedVersion, confirmedId;
  int scheduleRetries = 0;
  Completer<UpdateSnapshot>? reply;
  bool noOpCancel = false;
  @override
  Future<UpdateSnapshot> snapshot() async => reply?.future ?? value;
  @override
  Future<bool> check(UpdateCheckOrigin origin) async {
    checks++;
    if (origin == UpdateCheckOrigin.restart && value.state == UpdateState.ready)
      return true;
    value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.checking,
      mode: UpdateMode.manual,
    );
    return true;
  }

  @override
  Future<bool> download(String version, String offerId) async {
    downloads++;
    confirmedVersion = version;
    confirmedId = offerId;
    value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.downloading,
      mode: UpdateMode.manual,
      offer: _offer,
    );
    return true;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    if (noOpCancel) return;
    value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.failed,
      mode: UpdateMode.manual,
      code: 'CANCELLED',
    );
  }

  @override
  Future<UpdateSnapshot> defer() async {
    deferrals++;
    value = UpdateSnapshot(
      currentVersion: '0.1.0',
      mode: UpdateMode.manual,
      preparedVersion: value.preparedVersion,
      preparedCode: value.preparedCode,
      preparedId: value.preparedId,
      preparedAuthority: value.preparedAuthority,
    );
    return value;
  }

  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) async {
    value = value.withMode(mode);
    return value;
  }

  @override
  Future<UpdateSnapshot> retrySchedule() async {
    scheduleRetries++;
    return value;
  }
}

Future<UpdateOwner> _mount(WidgetTester tester, _Port port) async {
  final owner = UpdateOwner(
    port: port,
    currentVersion: '0.1.0',
    schedule: (_, _) => () {},
  );
  await owner.start();
  await tester.pumpWidget(
    MaterialApp(
      theme: BrandTheme.light,
      home: Scaffold(body: UpdateView(owner: owner)),
    ),
  );
  return owner;
}

Future<void> _tap(WidgetTester tester, String text) async {
  final target = find.text(text);
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets(
    'a newer prepared version does not hide a required bundle recovery',
    (tester) async {
      final port = _Port()
        ..value = const UpdateSnapshot(
          currentVersion: '0.1.0',
          mode: UpdateMode.manual,
          state: UpdateState.ready,
          offer: _offer,
          preparedAuthority: 'manual',
          preparedVersion: '0.2.0',
          preparedId: '20000000-0000-4000-8000-000000000001',
          lastOutcome: UpdateOutcome(
            'failed',
            '0.1.0',
            'RECOVERY_REQUIRED',
            100,
          ),
        );
      final owner = await _mount(tester, port);
      expect(find.text('Обновление не установлено'), findsOneWidget);
      expect(find.textContaining('restore.json'), findsOneWidget);
      await owner.dispose();
    },
  );

  testWidgets(
    'Unix failed manual application requires an explicit retry even after refresh',
    (tester) async {
      const id = '20000000-0000-4000-8000-000000000001';
      UpdateSnapshot attempted(UpdateState state) => UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.manual,
        state: state,
        offer: state == UpdateState.ready ? _offer : null,
        preparedVersion: '0.2.0',
        preparedId: id,
        preparedAuthority: 'manual',
        startupAttempted: true,
      );
      final port = _Port()..value = attempted(UpdateState.failed);
      final owner = UpdateOwner(
        port: port,
        currentVersion: '0.1.0',
        schedule: (_, _) => () {},
      );
      await owner.start();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.light,
          home: Scaffold(
            body: UpdateView(owner: owner, onRestart: (_, _) async => true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Обычный запуск не повторит установку'),
        findsOneWidget,
      );
      expect(find.text('Обновить и перезапустить'), findsOneWidget);
      port.value = attempted(UpdateState.ready);
      await owner.refresh();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Обычный запуск не повторит установку'),
        findsOneWidget,
      );
      await _tap(tester, 'Обновить и перезапустить');
      expect(find.text('Обновить до 0.2.0 и перезапустить?'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await owner.dispose();
    },
  );

  testWidgets('a newer prepared package supersedes failures, not diagnostics', (
    tester,
  ) async {
    const failed = UpdateOutcome('failed', '0.3.30', 'NETWORK_UNAVAILABLE', 1);
    const oldCheck = UpdateOutcome(
      'failed',
      '0.3.30',
      'TIMEOUT',
      1,
      stage: 'handoff',
    );
    const offer = UpdateOffer(
      id: '10000000-0000-4000-8000-000000000002',
      version: '0.3.31',
      notes: '',
      publishedUtc: 1700000000,
      setupSize: 123456,
      platform: 'windows-x64',
      bootstrapAbi: 1,
      storeFormat: 2,
      compatibility: 'compatible',
      compatibilityReason: '',
    );
    UpdateSnapshot snapshot(
      UpdateState state, {
      String? prepared,
      UpdateOutcome? check = oldCheck,
    }) => UpdateSnapshot(
      currentVersion: '0.3.29',
      mode: UpdateMode.automatic,
      policyGeneration: 1,
      state: state,
      offer: offer,
      preparedVersion: prepared,
      preparedId: prepared == null
          ? null
          : '20000000-0000-4000-8000-000000000001',
      preparedAuthority: prepared == null ? null : 'automatic',
      lastOutcome: failed,
      lastCheckOutcome: check,
    );
    final port = _Port()..value = snapshot(UpdateState.available);
    final owner = await _mount(tester, port);
    addTearDown(owner.dispose);
    Future<void> show(UpdateSnapshot value) async {
      port.value = value;
      await owner.refresh();
      await tester.pump();
    }

    final warning = find.text('Обновление не установлено');
    expect(warning, findsOneWidget);
    await show(snapshot(UpdateState.verifying, prepared: '0.3.30'));
    expect(warning, findsOneWidget);
    await show(snapshot(UpdateState.ready, prepared: '0.3.31'));
    expect(find.text('Обновление готово'), findsOneWidget);
    expect(warning, findsNothing);
    expect(find.text('Установка обновления не началась'), findsNothing);
    expect(owner.snapshot.lastOutcome, same(failed));
    expect(owner.snapshot.lastCheckOutcome, same(oldCheck));
    await show(
      snapshot(
        UpdateState.checking,
        prepared: '0.3.31',
        check: const UpdateOutcome(
          'failed',
          '0.3.31',
          'NETWORK_UNAVAILABLE',
          2,
          stage: 'check',
        ),
      ),
    );
    expect(warning, findsNothing);
    expect(find.text('Последняя проверка не завершилась'), findsOneWidget);
  });

  testWidgets('only a strictly older known failed target is hidden', (
    tester,
  ) async {
    final port = _Port();
    final owner = await _mount(tester, port);
    addTearDown(owner.dispose);
    for (final (target, visible) in <(String?, bool)>[
      ('0.1.9', false),
      ('0.1.10', true),
      ('0.1.11', true),
      ('0.2.0', true),
      (null, true),
      ('bad', true),
    ]) {
      port.value = UpdateSnapshot(
        currentVersion: '0.1.0',
        preparedVersion: '0.1.10',
        preparedAuthority: 'manual',
        preparedId: '20000000-0000-4000-8000-000000000001',
        lastOutcome: UpdateOutcome('failed', target, 'TIMEOUT', 1),
      );
      await owner.refresh();
      await tester.pump();
      expect(
        find.text('Обновление не установлено'),
        visible ? findsOneWidget : findsNothing,
        reason: target,
      );
    }
  });

  testWidgets(
    'failed status read after late cancel never displays a false cancelled message',
    (tester) async {
      final port = _Port();
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        state: UpdateState.verifying,
        mode: UpdateMode.manual,
        offer: _offer,
      );
      final owner = await _mount(tester, port);
      port.noOpCancel = true;
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        state: UpdateState.ready,
        mode: UpdateMode.manual,
        offer: _offer,
      );
      final reply = Completer<UpdateSnapshot>();
      port.reply = reply;
      await _tap(tester, 'Отменить');
      expect(find.text('Проверка или скачивание отменены.'), findsNothing);
      reply.completeError(const FormatException('synthetic read failure'));
      await owner.drain();
      await tester.pump();
      expect(find.text('Проверка или скачивание отменены.'), findsNothing);
      port.reply = null;
      await owner.refresh();
      await tester.pump();
      expect(find.text('Обновление готово'), findsOneWidget);
      await owner.dispose();
    },
  );
  testWidgets('new offer retains the separately prepared version and reason', (
    tester,
  ) async {
    final port = _Port();
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.available,
      mode: UpdateMode.manual,
      offer: _offer,
      preparedVersion: '0.1.1',
      preparedCode: 'RELEASE_REVOKED',
    );
    final owner = await _mount(tester, port);
    expect(find.text('Ранее подготовлено 0.1.1'), findsOneWidget);
    expect(
      find.textContaining('больше не доступен в каталоге'),
      findsOneWidget,
    );
    expect(find.text('0.2.0'), findsOneWidget);
    expect(find.text('Позже'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(port.deferrals, 0);
    expect(owner.snapshot.preparedVersion, '0.1.1');
    expect(port.downloads, 0);
    await owner.dispose();
  });
  testWidgets('global owned settings retirement closes nested update consent', (
    tester,
  ) async {
    final port = _Port()
      ..value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.manual,
        state: UpdateState.ready,
        offer: _offer,
        preparedVersion: '0.2.0',
        preparedId: '20000000-0000-4000-8000-000000000001',
        preparedAuthority: 'manual',
      );
    final owner = UpdateOwner(
      port: port,
      currentVersion: '0.1.0',
      schedule: (_, _) => () {},
    );
    await owner.start();
    final route = OwnedSettingsRoute();
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                route.show(
                  context,
                  child: UpdateView(
                    owner: owner,
                    onRestart: (_, _) async => true,
                  ),
                  onChanged: () {},
                ),
              ),
              child: const Text('Открыть настройки'),
            ),
          ),
        ),
      ),
    );
    await _tap(tester, 'Открыть настройки');
    await _tap(tester, 'Обновить и перезапустить');
    expect(find.text('Обновить до 0.2.0 и перезапустить?'), findsOneWidget);
    await owner.stopAdmission();
    route.retire();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Обновить до 0.2.0 и перезапустить?'), findsNothing);
    expect(port.downloads, 0);
    await owner.dispose();
  });
  testWidgets(
    'cancel remains actionable while accepted command refresh is delayed',
    (tester) async {
      for (final download in [false, true]) {
        final port = _Port();
        final owner = await _mount(tester, port);
        final delayed = Completer<UpdateSnapshot>();
        port.reply = delayed;
        if (download) {
          await _tap(tester, 'Скачать обновление');
        } else {
          await _tap(tester, 'Проверить сейчас');
        }
        final late = port.value;
        port.reply = null;
        await _tap(tester, 'Отменить');
        expect(port.cancels, 1);
        delayed.complete(late);
        await owner.drain();
        expect(owner.snapshot.state, UpdateState.failed);
        await tester.pumpWidget(const SizedBox.shrink());
        await owner.dispose();
      }
    },
  );
  testWidgets(
    'shows signed release data and downloads its exact offer in one action',
    (tester) async {
      final port = _Port();
      final owner = await _mount(tester, port);
      expect(find.text('0.1.0'), findsOneWidget);
      expect(find.text('0.2.0'), findsOneWidget);
      expect(find.text('120.6 КиБ'), findsOneWidget);
      expect(find.text('windows-x64'), findsOneWidget);
      expect(find.text('2023-11-14T22:13:20.000Z · UTC'), findsOneWidget);
      expect(find.textContaining('ABI 1; формат данных 2.'), findsOneWidget);
      expect(find.text(_offer.notes), findsOneWidget);
      expect(port.downloads, 0);
      expect(
        find.textContaining('установится при следующем запуске'),
        findsOneWidget,
      );
      await _tap(tester, 'Скачать обновление');
      expect(port.downloads, 1);
      expect(port.confirmedVersion, _offer.version);
      expect(port.confirmedId, _offer.id);
      await owner.dispose();
    },
  );

  testWidgets('manual check does not download or enable automatic checks', (
    tester,
  ) async {
    final port = _Port();
    final owner = await _mount(tester, port);
    expect(find.text('Позже'), findsNothing);
    expect(port.deferrals, 0);
    expect(port.downloads, 0);
    await _tap(tester, 'Проверить сейчас');
    expect(port.checks, 1);
    expect(owner.snapshot.mode, UpdateMode.manual);
    expect(port.downloads, 0);
    await owner.dispose();
  });

  testWidgets('downloads the refreshed same-version offer ID', (tester) async {
    final port = _Port();
    final owner = await _mount(tester, port);
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.available,
      mode: UpdateMode.manual,
      offer: UpdateOffer(
        id: '10000000-0000-4000-8000-000000000002',
        version: '0.2.0',
        notes: 'Другой выпуск',
        publishedUtc: 1700000100,
        setupSize: 654321,
        platform: 'windows-x64',
        bootstrapAbi: 1,
        storeFormat: 2,
        compatibility: 'compatible',
        compatibilityReason: 'Совместимо',
      ),
    );
    await owner.refresh();
    await tester.pump();
    expect(find.text('639.0 КиБ'), findsOneWidget);
    await _tap(tester, 'Скачать обновление');
    expect(port.downloads, 1);
    expect(port.confirmedId, '10000000-0000-4000-8000-000000000002');
    await owner.dispose();
  });

  testWidgets(
    'revoked automatic readiness yields one explicit download for the same release',
    (tester) async {
      final port = _Port()
        ..value = const UpdateSnapshot(
          currentVersion: '0.1.0',
          mode: UpdateMode.automatic,
          state: UpdateState.ready,
          policyGeneration: 1,
          preparedVersion: '0.2.0',
          preparedId: '10000000-0000-4000-8000-000000000003',
          preparedAuthority: 'automatic',
        );
      final owner = await _mount(tester, port);
      expect(
        find.text('Выпуск готов к автоматическому применению.'),
        findsOneWidget,
      );
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.manual,
        policyGeneration: 1,
      );
      await owner.refresh();
      await tester.pump();
      expect(
        find.text('Выпуск готов к автоматическому применению.'),
        findsNothing,
      );
      expect(find.text('Скачать обновление'), findsNothing);
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.manual,
        state: UpdateState.available,
        policyGeneration: 1,
        offer: _offer,
      );
      await owner.refresh();
      await tester.pump();
      expect(
        find.textContaining(
          'После скачивания и проверки обновление установится при следующем запуске',
        ),
        findsOneWidget,
      );
      await _tap(tester, 'Скачать обновление');
      expect(port.downloads, 1);
      expect(port.confirmedVersion, '0.2.0');
      expect(port.confirmedId, _offer.id);
      await owner.dispose();
    },
  );

  testWidgets('unknown download length stays distinct from signed setup size', (
    tester,
  ) async {
    final port = _Port();
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.downloading,
      mode: UpdateMode.manual,
      offer: _offer,
      bytes: 4096,
    );
    final owner = await _mount(tester, port);
    expect(find.text('120.6 КиБ'), findsOneWidget);
    expect(
      find.text('4096 байт · общий объём загрузки не сообщён'),
      findsOneWidget,
    );
    await _tap(tester, 'Отменить');
    expect(port.cancels, 1);
    await owner.dispose();
  });

  testWidgets('ready instructs tray exit and has no restart action', (
    tester,
  ) async {
    final port = _Port();
    port.value = const UpdateSnapshot(
      currentVersion: '0.1.0',
      state: UpdateState.ready,
      mode: UpdateMode.manual,
      offer: _offer,
    );
    final owner = await _mount(tester, port);
    expect(find.text('Обновление готово'), findsOneWidget);
    expect(
      find.textContaining('выйдите из ServerDeck через меню трея'),
      findsOneWidget,
    );
    expect(find.text('Перезапустить'), findsNothing);
    expect(port.downloads, 0);
    await owner.dispose();
  });

  testWidgets(
    'selects automatic mode and retries unavailable Windows scheduling',
    (tester) async {
      final port = _Port();
      final owner = await _mount(tester, port);
      final selector = find.byType(DropdownButton<UpdateMode>);
      await tester.ensureVisible(selector);
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Автоматически').last);
      await tester.pumpAndSettle();
      expect(owner.snapshot.mode, UpdateMode.automatic);
      expect(port.downloads, 0);
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.automatic,
        policyGeneration: 1,
        schedulerCode: 'SCHEDULER_UNAVAILABLE',
        lastAttempt: 1700000000,
        lastSuccess: 1699999900,
        lastOutcome: UpdateOutcome('installed', '0.1.0', null, 100000),
      );
      await owner.refresh();
      await tester.pump();
      expect(find.text('Фоновое расписание недоступно'), findsOneWidget);
      expect(find.text('Обновление установлено'), findsOneWidget);
      expect(find.text('Версия 0.1.0.'), findsNothing);
      expect(find.text('14.11.2023  22:13:20 UTC'), findsOneWidget);
      expect(find.text('14.11.2023  22:11:40 UTC'), findsOneWidget);
      expect(find.text('Проверить сейчас'), findsOneWidget);
      await _tap(tester, 'Повторить настройку расписания');
      expect(port.scheduleRetries, 1);
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.manual,
        policyGeneration: 1,
        schedulerCode: 'SCHEDULER_UNAVAILABLE',
      );
      await owner.refresh();
      await tester.pump();
      expect(
        find.text('Не удалось удалить задачу автообновления'),
        findsOneWidget,
      );
      await _tap(tester, 'Повторить удаление задачи');
      expect(port.scheduleRetries, 2);
      expect(owner.snapshot.mode, UpdateMode.manual);
      await owner.dispose();
    },
  );

  testWidgets('legacy fallback explains why download is unavailable', (
    tester,
  ) async {
    final port = _Port()
      ..value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        mode: UpdateMode.automatic,
        state: UpdateState.available,
        offer: _offer,
        code: 'LEGACY_HELPER_UNSUPPORTED',
      );
    final owner = await _mount(tester, port);
    expect(
      find.textContaining('не поддерживает проверку при отзыве'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<DeckButton>(
            find.widgetWithText(DeckButton, 'Скачать обновление'),
          )
          .onPressed,
      isNull,
    );
    expect(port.downloads, 0);
    await owner.dispose();
  });
  testWidgets(
    'failure and unconfigured source are distinguishable from current',
    (tester) async {
      final port = _Port();
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        state: UpdateState.failed,
        mode: UpdateMode.manual,
        code: 'UPDATE_NOT_CONFIGURED',
      );
      final owner = await _mount(tester, port);
      expect(
        find.text('Источник обновлений не настроен для этой сборки.'),
        findsOneWidget,
      );
      expect(find.text('Установлена актуальная версия'), findsNothing);
      port.value = const UpdateSnapshot(
        currentVersion: '0.1.0',
        state: UpdateState.failed,
        mode: UpdateMode.manual,
        code: 'NETWORK_UNAVAILABLE',
      );
      await owner.refresh();
      await tester.pump();
      expect(
        find.text('Источник обновлений недоступен. Проверьте подключение.'),
        findsOneWidget,
      );
      expect(find.text('Установлена актуальная версия'), findsNothing);
      await owner.dispose();
    },
  );
}
