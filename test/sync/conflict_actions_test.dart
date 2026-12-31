import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/sync/account_view.dart';
import 'package:serverdeck/sync/sync_cycle.dart';
import 'package:serverdeck/sync/sync_merge.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/sync_catalog.dart';
import '../fixtures/sync_merge.dart';
import '../fixtures/sync_ui.dart';

Finder key(String value) => find.byKey(ValueKey(value));
Future<void> show(WidgetTester tester, CycleActionsFake owner) =>
    tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(child: SyncStatusView(owner: owner)),
        ),
      ),
    );
Future<void> tap(WidgetTester tester, Finder finder) async {
  final controls = find.descendant(
    of: finder,
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );
  final target = controls.evaluate().isEmpty ? finder : controls.first;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, SyncMergeChoice choice) async {
  tester
      .widget<DropdownButtonFormField<SyncMergeChoice>>(
        find.byType(DropdownButtonFormField<SyncMergeChoice>),
      )
      .onChanged!(choice);
  await tester.pumpAndSettle();
}

Future<void> finish(WidgetTester tester, CycleActionsFake owner) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await owner.dispose();
}

void main() {
  const upgrade =
      'Обновите ServerDeck на остальных устройствах. Старые версии не смогут синхронизировать этот набор';
  testWidgets(
    'lost v2 base with an unpublished tag shows pending changes and last success',
    (tester) async {
      final h = MergeHarness();
      await h.setup();
      addTearDown(h.controller.dispose);
      h.root.domain.state.syncState
        ..baseRevision = 1
        ..catalogVaultId = h.root.fence.identity.vaultId;
      final preview = await h.controller.propose(
        local: h.local([], catalog: syncCatalog(tag: 'private-tag')),
        remote: h.remote([], revision: 2, catalog: syncCatalog()),
      );
      expect(preview.baseUnavailable, isTrue);
      expect(preview.upgradesCatalog(SyncMergeChoice.automatic), isFalse);
      final owner = CycleActionsFake(
        SyncCycleView(
          SyncCyclePhase.consent,
          preview: preview,
          pendingChanges: 1,
          lastSuccessUtc: DateTime(2026, 11, 12, 10).millisecondsSinceEpoch,
        ),
      );
      await show(tester, owner);
      expect(find.text('Локальные правки без подтверждения'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(
        find.text('Будет известен после подготовки изменений'),
        findsOneWidget,
      );
      expect(find.text('12.11.2026 10:00'), findsOneWidget);
      expect(find.textContaining('удалённые записи'), findsOneWidget);
      expect(find.textContaining(upgrade), findsNothing);
      expect(find.textContaining('private-tag'), findsNothing);
      expect(key('sync-merge-consent'), findsNothing);
      await tap(tester, key('sync-merge-confirm'));
      expect(owner.confirmations, [(preview, SyncMergeChoice.automatic)]);
      await finish(tester, owner);
    },
  );

  for (final (upgrading, frozen) in [
    (true, false),
    (true, true),
    (false, true),
  ]) {
    testWidgets(
      'one-step consent keeps pending status and last success (upgrade: $upgrading, frozen: $frozen)',
      (tester) async {
        final h = MergeHarness();
        await h.setup();
        addTearDown(h.controller.dispose);
        final base = h.remote([]);
        h.root.domain.state.syncState
          ..baseRevision = 1
          ..pendingUploadRetiring = frozen;
        final preview = await h.controller.propose(
          local: h.local(
            [],
            catalog: syncCatalog(tag: upgrading ? 'private-tag' : null),
          ),
          remote: base,
          base: base,
        );
        final owner = CycleActionsFake(
          SyncCycleView(
            SyncCyclePhase.consent,
            preview: preview,
            pendingChanges: 3,
            pendingBytes: frozen ? 2048 : null,
            lastSuccessUtc: DateTime(2026, 11, 12, 10).millisecondsSinceEpoch,
          ),
        );
        await show(tester, owner);
        expect(find.text('Локальные правки без подтверждения'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(
          find.text(
            frozen ? '2.0 КиБ' : 'Будет известен после подготовки изменений',
          ),
          findsOneWidget,
        );
        expect(find.text('12.11.2026 10:00'), findsOneWidget);
        expect(
          find.textContaining(upgrade),
          upgrading ? findsOneWidget : findsNothing,
        );
        expect(find.textContaining('private-tag'), findsNothing);
        expect(key('sync-merge-consent'), findsNothing);
        expect(
          find.byType(DropdownButtonFormField<SyncMergeChoice>),
          findsNothing,
        );
        await tap(tester, key('sync-merge-confirm'));
        expect(owner.confirmations, [(preview, SyncMergeChoice.automatic)]);
        await finish(tester, owner);
      },
    );
  }

  testWidgets(
    'one-step catalog consent shows impact and lost base warning without values',
    (tester) async {
      final h = MergeHarness();
      await h.setup();
      addTearDown(h.controller.dispose);
      h.root.domain.state.syncState.baseRevision = 1;
      final preview = await h.controller.propose(
        local: h.local(
          [],
          catalog: syncCatalog(group: 'private-group', tag: 'private-tag'),
        ),
        remote: h.remote([], revision: 2),
      );
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: preview),
      );
      await show(tester, owner);
      expect(find.textContaining(upgrade), findsOneWidget);
      expect(find.textContaining('удалённые записи'), findsOneWidget);
      expect(find.textContaining('Группы: добавить 1'), findsOneWidget);
      expect(find.textContaining('Теги: добавить 1'), findsOneWidget);
      expect(find.textContaining('private-'), findsNothing);
      expect(key('sync-merge-consent'), findsNothing);
      await tap(tester, key('sync-merge-confirm'));
      expect(owner.confirmations, [(preview, SyncMergeChoice.automatic)]);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'whole-set choice recalculates upgrade warning and membership losses',
    (tester) async {
      final h = MergeHarness();
      await h.setup();
      addTearDown(h.controller.dispose);
      final preview = await h.controller.propose(
        local: h.local([
          mergeProfile(10, name: 'local'),
        ], catalog: syncCatalog(group: 'private-group', profile: mergeId(10))),
        remote: h.remote([mergeProfile(10, name: 'cloud')]),
      );
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.conflict, preview: preview),
      );
      await show(tester, owner);
      await choose(tester, SyncMergeChoice.local);
      expect(find.textContaining(upgrade), findsOneWidget);
      expect(find.textContaining('Назначения: добавить 1'), findsOneWidget);
      await tap(tester, key('sync-merge-consent'));
      await choose(tester, SyncMergeChoice.server);
      expect(find.textContaining(upgrade), findsNothing);
      expect(
        find.textContaining('Назначения: добавить 0, изменить 0, удалить 1'),
        findsOneWidget,
      );
      expect(find.textContaining('private-'), findsNothing);
      expect(
        tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
        isNull,
      );
      await finish(tester, owner);
    },
  );

  testWidgets(
    'empty cloud shows encrypted upload only and stale button cannot consent to a new snapshot',
    (tester) async {
      final preview = await uiPreview(emptyCloud: true);
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: preview),
      );
      await show(tester, owner);
      expect(find.text('Первая синхронизация'), findsOneWidget);
      expect(find.textContaining('в зашифрованном виде'), findsOneWidget);
      expect(
        find.text('Локальные данные останутся без изменений.'),
        findsOneWidget,
      );
      expect(find.byType(DeckPlanSummary), findsNothing);
      expect(
        find.byType(DropdownButtonFormField<SyncMergeChoice>),
        findsNothing,
      );
      expect(key('sync-merge-consent'), findsNothing);
      final old = tester
          .widget<DeckButton>(key('sync-merge-confirm'))
          .onPressed!;
      final next = await uiPreview(emptyCloud: true);
      owner.emit(SyncCycleView(SyncCyclePhase.consent, preview: next));
      await tester.pumpAndSettle();
      old();
      expect(owner.confirmations, isEmpty);
      await tap(tester, key('sync-merge-confirm'));
      expect(owner.confirmations, [(next, SyncMergeChoice.automatic)]);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'offline projection shows pending size count last success and safe retry reason',
    (tester) async {
      final owner = CycleActionsFake(
        SyncCycleView(
          SyncCyclePhase.offlinePending,
          pendingChanges: 3,
          pendingBytes: 2048,
          lastSuccessUtc: DateTime.utc(2026, 11, 12, 10).millisecondsSinceEpoch,
          retryAfterSeconds: 15,
          errorCode: 'NETWORK_ERROR',
        ),
      );
      await show(tester, owner);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('2.0 КиБ'), findsOneWidget);
      expect(find.textContaining('12.11.2026'), findsOneWidget);
      expect(find.textContaining('15 с.'), findsOneWidget);
      expect(
        find.textContaining('ожидающие изменения сохранены'),
        findsOneWidget,
      );
      await tap(tester, key('sync-retry'));
      expect(owner.retries, 1);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'first composition displays safe counts and uses a single explicit action',
    (tester) async {
      final preview = await uiPreview();
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: preview),
      );
      await show(tester, owner);
      expect(find.text('На этом устройстве'), findsOneWidget);
      expect(find.text('В сервисе'), findsOneWidget);
      expect(find.text('Изменения в сервисе'), findsOneWidget);
      expect(find.text('Изменения на устройстве'), findsOneWidget);
      expect(preview.automaticOnService!.added.profiles, 1);
      expect(preview.automaticChanges!.added.cards, 1);
      expect(find.textContaining('private-local-name'), findsNothing);
      expect(find.textContaining('private-remote-name'), findsNothing);
      expect(find.textContaining('credential-private-sentinel'), findsNothing);
      expect(key('sync-merge-consent'), findsNothing);
      expect(
        find.byType(DropdownButtonFormField<SyncMergeChoice>),
        findsNothing,
      );
      await tap(tester, key('sync-merge-confirm'));
      expect(owner.confirmations, [(preview, SyncMergeChoice.automatic)]);
      expect(
        find.text('Данные подтверждены устройством и сервисом.'),
        findsOneWidget,
      );
      await finish(tester, owner);
    },
  );

  testWidgets(
    'conflict requires whole-set selection, resets consent on choice and warns about replacement',
    (tester) async {
      final preview = await uiPreview(conflicts: 1);
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.conflict, preview: preview),
      );
      await show(tester, owner);
      expect(
        tester.widget<CheckboxListTile>(key('sync-merge-consent')).onChanged,
        isNull,
      );
      expect(
        tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
        isNull,
      );
      expect(find.textContaining('Разные версии одной записи'), findsOneWidget);
      await choose(tester, SyncMergeChoice.local);
      expect(find.text('Изменения в сервисе'), findsOneWidget);
      expect(
        find.textContaining('Серверы: добавить 0, изменить 1, удалить 0'),
        findsOneWidget,
      );
      expect(find.text('Изменения на устройстве'), findsNothing);
      expect(
        find.textContaining('Набор сервиса будет заменён локальным целиком'),
        findsOneWidget,
      );
      await tap(tester, key('sync-merge-consent'));
      await choose(tester, SyncMergeChoice.server);
      expect(find.text('Изменения в сервисе'), findsNothing);
      expect(find.text('Изменения на устройстве'), findsOneWidget);
      expect(
        find.textContaining('Серверы: добавить 0, изменить 1, удалить 0'),
        findsOneWidget,
      );
      expect(
        tester.widget<CheckboxListTile>(key('sync-merge-consent')).value,
        isFalse,
      );
      expect(
        tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
        isNull,
      );
      expect(
        find.textContaining('Локальный набор будет заменён набором сервиса'),
        findsOneWidget,
      );
      await tap(tester, key('sync-merge-consent'));
      await tap(tester, key('sync-merge-confirm'));
      expect(owner.confirmations, [(preview, SyncMergeChoice.server)]);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'new preview resets checkbox and choice; old acceptance never authorizes it',
    (tester) async {
      final first = await uiPreview(conflicts: 1),
          next = await uiPreview(conflicts: 1);
      final owner = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: first),
      );
      await show(tester, owner);
      await choose(tester, SyncMergeChoice.local);
      await tap(tester, key('sync-merge-consent'));
      owner.emit(SyncCycleView(SyncCyclePhase.conflict, preview: next));
      await tester.pumpAndSettle();
      expect(
        tester.widget<CheckboxListTile>(key('sync-merge-consent')).value,
        isFalse,
      );
      expect(
        tester.widget<CheckboxListTile>(key('sync-merge-consent')).onChanged,
        isNull,
      );
      expect(
        tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
        isNull,
      );
      expect(owner.confirmations, isEmpty);
      await finish(tester, owner);
    },
  );

  testWidgets('stale confirm requires refresh and does not expose exceptions', (
    tester,
  ) async {
    final preview = await uiPreview();
    final owner = CycleActionsFake(
      SyncCycleView(SyncCyclePhase.consent, preview: preview),
    );
    owner.onConfirm = () async =>
        throw const OperationFailure(FailureCode.conflict);
    await show(tester, owner);
    await tap(tester, key('sync-merge-confirm'));
    expect(find.textContaining('Данные изменились'), findsOneWidget);
    expect(
      tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
      isNull,
    );
    expect(key('sync-merge-consent'), findsNothing);
    await tap(tester, key('sync-retry'));
    expect(owner.retries, 1);
    expect(owner.confirmations.length, 1);
    await finish(tester, owner);
  });

  testWidgets('cancel keeps both versions and never sends confirmation', (
    tester,
  ) async {
    final owner = CycleActionsFake(
      SyncCycleView(SyncCyclePhase.consent, preview: await uiPreview()),
    );
    await show(tester, owner);
    await tap(tester, key('sync-merge-cancel'));
    expect(owner.cancels, 1);
    expect(owner.confirmations, isEmpty);
    expect(find.text('Выбор отменён. Обе версии сохранены.'), findsOneWidget);
    expect(find.byKey(const ValueKey('sync-merge-confirm')), findsNothing);
    await finish(tester, owner);
  });

  testWidgets(
    'missing base and legacy metadata limitation are explicit without key bytes',
    (tester) async {
      final owner = CycleActionsFake(
        SyncCycleView(
          SyncCyclePhase.consent,
          preview: await uiPreview(legacy: true, missingBase: true),
        ),
      );
      await show(tester, owner);
      expect(
        find.textContaining('Исходная общая версия недоступна'),
        findsOneWidget,
      );
      expect(
        find.textContaining('проверена только открытая метаинформация'),
        findsOneWidget,
      );
      expect(find.textContaining('credential-private-sentinel'), findsNothing);
      expect(find.textContaining('SD1-'), findsNothing);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'conflict reasons are paged as metadata and show more has its own callback',
    (tester) async {
      final owner = CycleActionsFake(
        SyncCycleView(
          SyncCyclePhase.conflict,
          preview: await uiPreview(conflicts: 25),
        ),
      );
      await show(tester, owner);
      expect(find.byType(DeckListItem), findsNWidgets(20));
      await tap(tester, find.text('Показать ещё'));
      expect(find.byType(DeckListItem), findsNWidgets(25));
      expect(find.textContaining('private-remote-name'), findsNothing);
      expect(owner.confirmations, isEmpty);
      await finish(tester, owner);
    },
  );

  testWidgets(
    'pending action and owner replacement ignore old completion and keep new consent separate',
    (tester) async {
      final old = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: await uiPreview()),
      );
      final gate = Completer<void>();
      old.onConfirm = () => gate.future;
      await show(tester, old);
      await tap(tester, key('sync-merge-confirm'));
      expect(
        tester.widget<DeckButton>(key('sync-merge-confirm')).onPressed,
        isNull,
      );
      final next = CycleActionsFake(
        SyncCycleView(SyncCyclePhase.consent, preview: await uiPreview()),
      );
      await show(tester, next);
      gate.completeError(StateError('private-error-sentinel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('private-error-sentinel'), findsNothing);
      expect(key('sync-merge-consent'), findsNothing);
      expect(next.confirmations, isEmpty);
      await finish(tester, next);
      await old.dispose();
    },
  );

  testWidgets(
    'locked and active statuses disable retry; unknown failure has no raw code',
    (tester) async {
      final owner = CycleActionsFake(
        const SyncCycleView(SyncCyclePhase.waitingForKey),
      );
      await show(tester, owner);
      expect(tester.widget<DeckButton>(key('sync-retry')).onPressed, isNull);
      owner.emit(const SyncCycleView(SyncCyclePhase.publishing));
      await tester.pumpAndSettle();
      expect(tester.widget<DeckButton>(key('sync-retry')).onPressed, isNull);
      owner.emit(
        const SyncCycleView(
          SyncCyclePhase.error,
          errorCode: 'private-code-sentinel',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('private-code-sentinel'), findsNothing);
      expect(find.text('Синхронизация требует внимания.'), findsOneWidget);
      expect(tester.widget<DeckButton>(key('sync-retry')).onPressed, isNotNull);
      await finish(tester, owner);
    },
  );
}
