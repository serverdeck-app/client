import 'dart:async';

import 'package:serverdeck/sync/privacy_settings.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/sync/sync_repository.dart' show syncErasurePending;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/sync/device_view.dart';
import 'package:serverdeck/sync/account_view.dart'
    show AccountSection, SyncAccountView;
import 'package:serverdeck/sync/sync_http.dart';
import 'package:serverdeck/sync/sync_owner.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/feature_harness.dart';
import '../fixtures/sync_catalog.dart';
import '../fixtures/sync_lifecycle.dart';
import 'transport_test.dart' as wire;

Finder key(String id) => find.byKey(ValueKey(id));
Future<LifecycleHarness> harness(WidgetTester t) async =>
    (await t.runAsync(() async {
      final h = LifecycleHarness();
      await h.setup();
      return h;
    }))!;
Future<void> show(
  WidgetTester t,
  LifecycleHarness h, {
  bool mobile = false,
}) async {
  await t.pumpWidget(
    MaterialApp(
      theme: BrandTheme.dark,
      home: Scaffold(
        body: SingleChildScrollView(
          child: SyncDeviceView(owner: h.owner, mobile: mobile),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, String id) async {
  final widget = t.widget(key(id));
  await t.runAsync(() async {
    if (widget is DeckButton) {
      final callback = widget.onPressed;
      expect(callback, isNotNull);
      unawaited(Future<void>.sync(callback!));
    } else if (widget is CheckboxListTile) {
      expect(widget.onChanged, isNotNull);
      widget.onChanged!(!(widget.value ?? false));
    } else {
      throw StateError('Unknown functional action');
    }
    await Future<void>.delayed(Duration.zero);
  });
  await t.pumpAndSettle();
}

Future<void> finish(WidgetTester t, LifecycleHarness h) async {
  await t.pumpWidget(const SizedBox.shrink());
  await t.runAsync(h.dispose);
}

bool enabled(WidgetTester t, String id) =>
    t.widget<DeckButton>(key(id)).onPressed != null;

Future<void> stageTwoCopies(WidgetTester t, LifecycleHarness h) async {
  await t.runAsync(() async {
    final id = await h.local.feature.create();
    await h.local.remote([h.local.stored(id)], pending: true);
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    await h.login(
      account: featureId(9300),
      vault: featureId(9301),
      device: featureId(9302),
    );
    await h.local.repository.stageRoot(
      h.local.repository.capture(),
      rootId: featureId(9310),
      snapshotId: featureId(9311),
      revision: 1,
      sourceGeneration:
          h.local.feature.repository.state.syncState.syncGeneration,
      rootCiphertext: Uint8List(28),
      objects: const [],
      pending: true,
      commitId: featureId(9312),
    );
  });
}

void main() {
  testWidgets(
    'cloud deletion discloses an unreadable catalog before confirmation',
    (t) async {
      final h = await harness(t);
      final domain = h.local.feature.repository;
      domain.state.catalog = CatalogRecord()
        ..catalogRevision = 1
        ..payload = '{"private-data":';
      await t.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: PrivacySettings(owner: h.owner)),
        ),
      );
      Future<void> trigger(String text) async {
        final button = t
            .widgetList<DeckButton>(find.byType(DeckButton))
            .singleWhere(
              (b) => b.child is Text && (b.child as Text).data == text,
            );
        await t.runAsync(() async {
          unawaited(Future<void>.sync(button.onPressed!));
          await Future<void>.delayed(Duration.zero);
        });
        await t.pumpAndSettle();
      }

      await trigger('Перейти к удалению аккаунта');
      await trigger('Получить код удаления');
      await trigger('Открыть сервис');
      await t.enterText(
        find.byType(TextField).last,
        '${h.local.fence.identity.accountId}.${wire.token(8)}',
      );
      await trigger('Удалить аккаунт ServerDeck');
      expect(
        find.textContaining('Каталог серверов недоступен'),
        findsOneWidget,
      );
      expect(find.textContaining('private-data'), findsNothing);
      expect(find.text('Удалить аккаунт'), findsOneWidget);
      await t.tap(find.text('Отмена'));
      await t.pumpAndSettle();
      expect(domain.state.syncState.enabled, isTrue);
      expect(h.count('/v1/account/delete'), 0);
      await finish(t, h);
    },
  );

  testWidgets(
    'a damaged catalog has no counts and prevents clearing without blocking logout',
    (t) async {
      final h = await harness(t);
      final domain = h.local.feature.repository;
      domain.state.catalog = CatalogRecord()
        ..catalogRevision = 1
        ..payload = '{"private-data":';
      await show(t, h);
      await tap(t, 'sync-logout');
      expect(
        find.textContaining('Каталог серверов недоступен'),
        findsOneWidget,
      );
      expect(find.textContaining('private-data'), findsNothing);
      expect(find.textContaining('Групп: '), findsNothing);
      final clear = t.widget<CheckboxListTile>(key('sync-clear-local'));
      expect(clear.value, isFalse);
      expect(clear.onChanged, isNull);
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.count('/v1/logout'), 1);
      expect(domain.state.syncState.enabled, isFalse);
      expect(domain.state.catalog!.payload, '{"private-data":');
      await finish(t, h);
    },
  );

  testWidgets(
    'detaching names previous copy deletion and cancellation at either dialog keeps both copies',
    (t) async {
      final h = await harness(t);
      await stageTwoCopies(t, h);
      final state = h.local.feature.repository.state;
      state.syncState.errorCode = syncErasurePending;
      final roots = state.syncRoots.keys.toSet();
      expect(roots, hasLength(2));
      await t.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: PrivacySettings(owner: h.owner)),
        ),
      );
      Future<void> choose(String label) async {
        final action = find.text(label).last;
        await t.ensureVisible(action);
        await t.tap(action);
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pumpAndSettle();
      }

      for (final proceed in [false, true]) {
        final detach = t
            .widgetList<DeckButton>(find.byType(DeckButton))
            .singleWhere(
              (button) =>
                  button.child is Text &&
                  (button.child as Text).data ==
                      'Отвязать только это устройство',
            );
        await t.runAsync(() async {
          unawaited(Future<void>.sync(detach.onPressed!));
          await Future<void>.delayed(Duration.zero);
        });
        await t.pumpAndSettle();
        expect(find.text('Удалить предыдущую копию'), findsOneWidget);
        if (proceed) {
          await choose('Удалить предыдущую копию');
          expect(
            find.text('Отвязать и удалить предыдущую копию'),
            findsOneWidget,
          );
        }
        await choose('Отмена');
        expect(h.local.feature.repository.state.syncRoots.keys.toSet(), roots);
        expect(h.local.feature.repository.state.syncState.enabled, isTrue);
      }
      await finish(t, h);
    },
  );

  testWidgets('Android discloses only the selected device ID locally', (
    t,
  ) async {
    final h = await harness(t);
    for (final n in [9001, 9002]) {
      h.devices.add({
        'id': featureId(n),
        'name': 'Phone $n',
        'platform': 'android',
        'last_seen_at': 1794500000,
      });
    }
    await show(t, h, mobile: true);
    await tap(t, 'sync-devices-refresh');
    final utc = DateTime.fromMillisecondsSinceEpoch(1794500000000, isUtc: true);
    expect(find.text(utc.toIso8601String()), findsNWidgets(2));
    expect(
      t
          .widgetList<DeckKeyValue>(find.byType(DeckKeyValue))
          .where((v) => v.label == 'Последняя активность UTC')
          .every((v) => v.selectable),
      isTrue,
    );
    final count = h.http.requests.length;
    final id = find.text('ID устройства').first;
    expect(find.text(featureId(9001)), findsNothing);
    await t.ensureVisible(id);
    await t.tap(id);
    await t.pumpAndSettle();
    expect(find.text(featureId(9001)), findsOneWidget);
    expect(find.text(featureId(9002)), findsNothing);
    expect(h.http.requests.length, count);
    await finish(t, h);
  });

  testWidgets(
    'device list is explicit, own marker and web revoke expose no secrets',
    (t) async {
      final h = await harness(t);
      h.devices.addAll([
        {
          'id': h.local.fence.identity.deviceId,
          'name': 'Desktop',
          'platform': 'windows',
          'last_seen_at': 1794500000,
        },
        {
          'id': featureId(9001),
          'name': 'Phone',
          'platform': 'android',
          'last_seen_at': 9007199254740991,
        },
      ]);
      await show(t, h);
      expect(h.http.requests, isEmpty);
      await tap(t, 'sync-devices-refresh');
      expect(find.text('Desktop'), findsOneWidget);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.text('Это устройство'), findsOneWidget);
      expect(find.textContaining('Дата недоступна'), findsOneWidget);
      final before = h.count('/v1/devices');
      await tap(t, 'sync-device-web-${featureId(9001)}');
      expect(
        h.browser.pages.single.$2.toString(),
        'https://sync.example.test/devices',
      );
      expect(h.count('/v1/devices'), before);
      expect(
        h.http.requests.where((r) => r.uri.path.endsWith('/revoke')),
        isEmpty,
      );
      for (final token in [
        wire.token(3),
        wire.token(4),
        'opaque.proof.synthetic',
      ]) {
        expect(find.textContaining(token), findsNothing);
      }
      expect(find.textContaining('замените'), findsOneWidget);
      await finish(t, h);
    },
  );

  testWidgets(
    'logout preview defaults keep; cancel preserves data; confirm requires fresh consent',
    (t) async {
      final h = await harness(t);
      final id = await t.runAsync(h.local.feature.create);
      await t.runAsync(
        () => editCatalog(
          h.local.feature.repository,
          syncCatalog(group: 'private-group', tag: 'private-tag', profile: id),
        ),
      );
      await show(t, h);
      await tap(t, 'sync-logout');
      expect(find.text('Серверов: 1; карточек ПО: 0'), findsOneWidget);
      expect(
        find.text('Групп: 1, тегов: 1, серверов с назначениями: 1'),
        findsOneWidget,
      );
      expect(find.textContaining('private-'), findsNothing);
      expect(
        t.widget<CheckboxListTile>(key('sync-clear-local')).value,
        isFalse,
      );
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      expect(enabled(t, 'sync-disconnect-confirm'), isTrue);
      await tap(t, 'sync-disconnect-cancel');
      expect(h.local.feature.repository.state.syncState.enabled, isTrue);
      expect(h.http.requests, isEmpty);
      await tap(t, 'sync-logout');
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.local.feature.repository.state.profiles.containsKey(id), isTrue);
      expect(h.local.feature.repository.state.syncState.enabled, isFalse);
      expect(find.textContaining('Локальный выход завершён'), findsOneWidget);
      expect(find.textContaining('Сервис подтвердил отзыв'), findsOneWidget);
      await finish(t, h);
    },
  );

  testWidgets(
    'clear requires new consent and removes local records only on confirm',
    (t) async {
      final h = await harness(t);
      await t.runAsync(h.local.feature.create);
      await show(t, h);
      await tap(t, 'sync-switch-account');
      expect(find.byType(DeckPlanSummary), findsOneWidget);
      expect(find.textContaining('импорт'), findsWidgets);
      await tap(t, 'sync-disconnect-consent');
      expect(find.textContaining('останутся на устройстве'), findsOneWidget);
      await tap(t, 'sync-clear-local');
      expect(find.textContaining('будут удалены с устройства'), findsOneWidget);
      expect(find.textContaining('останутся на устройстве'), findsNothing);
      expect(
        find.textContaining('Сохранённая копия остаётся локально'),
        findsNothing,
      );
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.local.feature.repository.state.profiles, isEmpty);
      await finish(t, h);
    },
  );

  testWidgets(
    'offline logout reports local success and permits old service web reconciliation',
    (t) async {
      final h = await harness(t);
      h.handler = (r) async {
        if (r.uri.path == '/v1/logout')
          throw StateError('private-network-detail');
        return null;
      };
      await show(t, h);
      await tap(t, 'sync-logout');
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(find.textContaining('Сервис не подтвердил отзыв'), findsOneWidget);
      expect(find.textContaining('private-network-detail'), findsNothing);
      await tap(t, 'sync-left-service-web');
      expect(
        h.browser.pages.single.$2.toString(),
        'https://sync.example.test/devices',
      );
      expect(h.count('/v1/token/refresh'), 0);
      await finish(t, h);
    },
  );

  testWidgets(
    'proof reset presents recovery warning and explicit local choice before new login',
    (t) async {
      final h = await harness(t);
      await t.runAsync(h.local.feature.create);
      h.status = 'vault_reset';
      await show(t, h);
      await tap(t, 'sync-device-status');
      expect(h.owner.view.phase, SyncAuthPhase.vaultReset);
      expect(find.textContaining('Старый код'), findsOneWidget);
      await tap(t, 'sync-reset-reconnect');
      expect(h.count('/v1/device-authorizations'), 0);
      expect(find.textContaining('новый ключ'), findsWidgets);
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-cancel');
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      expect(h.local.feature.repository.state.syncState.enabled, isTrue);
      await finish(t, h);
    },
  );

  testWidgets('stale local preview fails safely and requires reread', (
    t,
  ) async {
    final h = await harness(t);
    await show(t, h);
    await tap(t, 'sync-logout');
    await t.runAsync(h.local.feature.create);
    await tap(t, 'sync-disconnect-consent');
    await tap(t, 'sync-disconnect-confirm');
    expect(find.textContaining('План устарел'), findsOneWidget);
    expect(key('sync-disconnect-confirm'), findsNothing);
    expect(h.local.feature.repository.state.syncState.enabled, isTrue);
    expect(h.http.requests, isEmpty);
    await finish(t, h);
  });

  testWidgets(
    'late list from replaced owner never appears or changes new actions',
    (t) async {
      final a = await harness(t);
      final b = await harness(t);
      final response = Completer<SyncHttpResponse>();
      a.handler = (r) async =>
          r.uri.path == '/v1/devices' ? response.future : null;
      await show(t, a);
      await tap(t, 'sync-devices-refresh');
      expect(enabled(t, 'sync-logout'), isFalse);
      await show(t, b);
      response.complete(
        wire.jsonResponse({
          'devices': [
            {
              'id': featureId(9002),
              'name': 'OLD-DEVICE',
              'platform': 'windows',
              'last_seen_at': 1,
            },
          ],
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('OLD-DEVICE'), findsNothing);
      expect(enabled(t, 'sync-logout'), isTrue);
      await t.runAsync(a.dispose);
      await finish(t, b);
    },
  );
  testWidgets(
    'self revoke uses native local-first confirmation without other device request',
    (t) async {
      final h = await harness(t);
      await show(t, h);
      await tap(t, 'sync-self-revoke');
      expect(find.text('Отзыв этого устройства'), findsOneWidget);
      expect(find.text('Подтвердить отзыв этого устройства'), findsOneWidget);
      expect(
        find.text(
          'Синхронизация на этом устройстве остановится. Отзыв доступа вступит в силу после подтверждения сервиса. Разрешения остальных устройств сохранятся.',
        ),
        findsOneWidget,
      );
      expect(h.http.requests, isEmpty);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.count('/v1/logout'), 0);
      expect(
        h.count('/v1/devices/${h.local.fence.identity.deviceId}/revoke'),
        1,
      );
      expect(h.local.feature.repository.state.syncState.enabled, isFalse);
      await finish(t, h);
    },
  );

  testWidgets(
    'offline self revoke describes local stop and reports remote uncertainty',
    (t) async {
      final h = await harness(t);
      final path = '/v1/devices/${h.local.fence.identity.deviceId}/revoke';
      h.handler = (request) async {
        if (request.uri.path == path) throw StateError('offline');
        return null;
      };
      await show(t, h);
      await tap(t, 'sync-self-revoke');
      expect(
        find.textContaining(
          'Отзыв доступа вступит в силу после подтверждения сервиса',
        ),
        findsOneWidget,
      );
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.count(path), 1);
      expect(h.local.feature.repository.state.syncState.enabled, isFalse);
      expect(find.textContaining('Сервис не подтвердил отзыв'), findsOneWidget);
      await finish(t, h);
    },
  );

  testWidgets(
    'failed final clear shows blocked state and fresh keep retry preserves data',
    (t) async {
      final h = await harness(t);
      await t.runAsync(h.local.feature.create);
      h.local.batches.afterClose = () async {
        h.local.feature.repository.failCommit = true;
      };
      await show(t, h);
      await tap(t, 'sync-logout');
      await tap(t, 'sync-clear-local');
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
      expect(find.textContaining('Завершите локальный выход'), findsOneWidget);
      expect(key('sync-disconnect-confirm'), findsNothing);
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      expect(h.count('/v1/logout'), 0);
      h.local.batches.afterClose = null;
      await tap(t, 'sync-logout');
      expect(
        t.widget<CheckboxListTile>(key('sync-clear-local')).value,
        isFalse,
      );
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      expect(h.local.feature.repository.state.syncState.enabled, isFalse);
      await finish(t, h);
    },
  );

  testWidgets(
    'reopened devices recover actions when previous cleanup finishes',
    (t) async {
      final h = await harness(t);
      final release = Completer<void>();
      await t.runAsync(() async {
        final id = await h.local.feature.create();
        await h.local.remote([h.local.stored(id)], pending: true);
        await h.lifecycle.disconnect(await h.lifecycle.preview());
      });
      await show(t, h);
      await tap(t, 'sync-detached-preview');
      await tap(t, 'sync-detached-consent');
      h.local.feature.repository.beforeWrite = () => release.future;
      await tap(t, 'sync-detached-delete');
      expect(h.lifecycle.busy, isTrue);
      await t.pumpWidget(const SizedBox.shrink());
      await show(t, h);
      expect(enabled(t, 'sync-cache-reclaim'), isFalse);
      expect(key('sync-detached-consent'), findsNothing);
      h.local.feature.repository.beforeWrite = null;
      await t.runAsync(() async {
        release.complete();
        await h.lifecycle.drain();
      });
      await t.pumpAndSettle();
      expect(enabled(t, 'sync-cache-reclaim'), isTrue);
      expect(key('sync-detached-consent'), findsNothing);
      await finish(t, h);
    },
  );

  testWidgets(
    'detached intent requires explicit discard and does not delete current profiles',
    (t) async {
      final h = await harness(t);
      await t.runAsync(() async {
        final id = await h.local.feature.create();
        await h.local.remote([h.local.stored(id)], pending: true);
        await h.lifecycle.disconnect(await h.lifecycle.preview());
      });
      await show(t, h);
      await tap(t, 'sync-detached-preview');
      expect(find.text('Старых ожидающих копий: 1'), findsOneWidget);
      expect(enabled(t, 'sync-detached-delete'), isFalse);
      await tap(t, 'sync-detached-consent');
      await tap(t, 'sync-detached-cancel');
      expect(h.local.feature.repository.state.syncRoots, isNotEmpty);
      await tap(t, 'sync-detached-preview');
      expect(enabled(t, 'sync-detached-delete'), isFalse);
      await tap(t, 'sync-detached-consent');
      await tap(t, 'sync-detached-delete');
      expect(h.local.feature.repository.state.syncRoots, isEmpty);
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      await tap(t, 'sync-cache-reclaim');
      expect(
        find.textContaining('Очистка неиспользуемого кэша завершена'),
        findsOneWidget,
      );
      await finish(t, h);
    },
  );

  testWidgets(
    'second detached group blocks keep until separate old-copy choice',
    (t) async {
      final h = await harness(t);
      await stageTwoCopies(t, h);
      await show(t, h);
      await tap(t, 'sync-logout');
      await tap(t, 'sync-disconnect-consent');
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-discard-previous');
      expect(
        t.widget<CheckboxListTile>(key('sync-disconnect-consent')).value,
        isFalse,
      );
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.local.feature.repository.state.syncRoots.keys, [
        featureId(9310),
      ]);
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      await finish(t, h);
    },
  );

  testWidgets(
    'late A list does not leave error or old content after same owner binds B',
    (t) async {
      final h = await harness(t);
      final response = Completer<SyncHttpResponse>();
      h.handler = (r) async =>
          r.uri.path == '/v1/devices' ? response.future : null;
      await show(t, h);
      await tap(t, 'sync-devices-refresh');
      await t.runAsync(() async {
        await h.lifecycle.disconnect(await h.lifecycle.preview());
        h.handler = null;
        await h.login(
          account: featureId(9400),
          vault: featureId(9401),
          device: featureId(9402),
        );
        response.complete(
          wire.jsonResponse({
            'devices': [
              {
                'id': featureId(9403),
                'name': 'OLD-A',
                'platform': 'android',
                'last_seen_at': 1,
              },
            ],
          }),
        );
        await featureTurns();
      });
      await t.pumpAndSettle();
      expect(h.owner.view.phase, SyncAuthPhase.signedIn);
      expect(find.text('OLD-A'), findsNothing);
      expect(find.textContaining('Не удалось выполнить'), findsNothing);
      expect(find.textContaining('Локальный выход завершён'), findsNothing);
      expect(enabled(t, 'sync-logout'), isTrue);
      await finish(t, h);
    },
  );

  testWidgets(
    'closing an unconfirmed view has no side effects and next preview is unchecked',
    (t) async {
      final h = await harness(t);
      await show(t, h);
      await tap(t, 'sync-logout');
      await tap(t, 'sync-disconnect-consent');
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
      expect(h.local.feature.repository.state.syncState.enabled, isTrue);
      expect(h.http.requests, isEmpty);
      await show(t, h);
      await tap(t, 'sync-logout');
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await finish(t, h);
    },
  );
  testWidgets(
    'rebind shows canonical target, sends nothing before fresh consent and cancel preserves A',
    (t) async {
      final h = await harness(t);
      await t.runAsync(h.local.feature.create);
      final protected = h
          .local
          .feature
          .repository
          .state
          .syncSecrets
          .protectedAccess!
          .toList();
      await show(t, h);
      expect(key('sync-next-origin'), findsNothing);
      await tap(t, 'sync-rebind-preview');
      expect(find.text('Смена сервиса синхронизации'), findsOneWidget);
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-cancel');
      expect(
        h.local.feature.repository.state.syncSecrets.protectedAccess,
        protected,
      );
      expect(
        h.local.feature.repository.state.syncState.serviceOrigin,
        h.local.fence.identity.serviceOrigin,
      );
      expect(h.http.requests, isEmpty);
      await tap(t, 'sync-rebind-preview');
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      final state = h.local.feature.repository.state;
      expect(state.syncState.enabled, isFalse);
      expect(state.syncState.serviceOrigin, 'https://serverdeck.ru');
      expect(state.syncSecrets.protectedAccess, isNull);
      expect(state.syncSecrets.protectedRefresh, isNull);
      expect(state.syncSecrets.protectedVaultRootKey, isNull);
      expect(state.profiles.length, 1);
      expect(
        h.http.requests.every(
          (r) => r.uri.origin == h.local.fence.identity.serviceOrigin,
        ),
        isTrue,
      );
      expect(h.count('/v1/device-authorizations'), 0);
      await finish(t, h);
    },
  );

  testWidgets(
    'legacy rebind offers explicit ServerDeck login without automatic requests',
    (t) async {
      final h = await harness(t);
      Future<void> showSection(AccountSection section) => t.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SyncAccountView(
                owner: h.owner,
                section: section,
                platform: 'windows',
                defaultDeviceName: 'Desktop',
              ),
            ),
          ),
        ),
      );
      await showSection(AccountSection.account);
      await t.pumpAndSettle();
      final accountId = find.text(h.owner.view.accountId!);
      final deviceId = find.text(h.owner.view.deviceId!);
      expect(accountId, findsNothing);
      expect(deviceId, findsNothing);
      expect(key('sync-logout'), findsNothing);
      final ids = find.text('Идентификаторы');
      await t.ensureVisible(ids);
      await t.tap(ids);
      await t.pumpAndSettle();
      expect(accountId, findsOneWidget);
      expect(deviceId, findsOneWidget);
      await showSection(AccountSection.devices);
      await t.pumpAndSettle();
      expect(find.text('Управление аккаунтом'), findsOneWidget);
      expect(key('sync-next-origin'), findsNothing);
      await tap(t, 'sync-rebind-preview');
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(key('sync-login'), findsNothing);
      await showSection(AccountSection.account);
      await t.pumpAndSettle();
      expect(key('sync-service-origin'), findsNothing);
      expect(key('sync-enable-consent'), findsNothing);
      expect(enabled(t, 'sync-login'), isTrue);
      expect(
        find.widgetWithText(DeckKeyValue, 'https://serverdeck.ru'),
        findsOneWidget,
      );
      expect(h.count('/v1/device-authorizations'), 0);
      await finish(t, h);
    },
  );

  testWidgets(
    'failed final rebind keeps A origin blocked until a new target preview succeeds',
    (t) async {
      final h = await harness(t);
      await t.runAsync(h.local.feature.create);
      h.local.batches.afterClose = () async {
        h.local.feature.repository.failCommit = true;
      };
      await show(t, h);
      expect(key('sync-next-origin'), findsNothing);
      await tap(t, 'sync-rebind-preview');
      await tap(t, 'sync-clear-local');
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
      expect(
        h.local.feature.repository.state.syncState.serviceOrigin,
        h.local.fence.identity.serviceOrigin,
      );
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      expect(h.http.requests, isEmpty);
      h.local.batches.afterClose = null;
      await tap(t, 'sync-rebind-preview');
      expect(
        t.widget<CheckboxListTile>(key('sync-clear-local')).value,
        isFalse,
      );
      expect(enabled(t, 'sync-disconnect-confirm'), isFalse);
      await tap(t, 'sync-disconnect-consent');
      await tap(t, 'sync-disconnect-confirm');
      expect(
        h.local.feature.repository.state.syncState.serviceOrigin,
        'https://serverdeck.ru',
      );
      expect(h.local.feature.repository.state.profiles, isNotEmpty);
      expect(h.count('/v1/device-authorizations'), 0);
      await finish(t, h);
    },
  );
}
