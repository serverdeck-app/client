import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_form.dart';
import 'package:serverdeck/profiles/profile_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/sync/sync_repository.dart' show syncLoginRequired;
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/catalog.dart';
import '../fixtures/domain_repository.dart';
import '../fixtures/monitoring_harness.dart' show MonitoringHarness;

final _id = CatalogFixture.id;

final class CatalogUi extends Fake implements AppOperations, CatalogOperations {
  CatalogUi({int count = 2}) : fixture = CatalogFixture(count: count) {
    for (final p in fixture.profiles) {
      db.state.profiles[p.profileId] = Profile()..profileId = p.profileId;
    }
    db.state.catalog = CatalogRecord()
      ..catalogRevision = 1
      ..payload = ServerCatalog.parse(
        fixture.snapshot(),
        profileIds: fixture.profileIds,
      ).payload;
  }

  final db = MemoryDomainRepository();
  final CatalogFixture fixture;
  final updates = UpdateActivity();
  final events = StreamController<void>.broadcast(sync: true);
  final commands = <CatalogChange>[];
  final actor = ActorAuthority(_id(9000)).ui;
  int? listRevision;
  Completer<void>? readBarrier, writeBarrier;
  OperationFailure? failure;
  final cancellations = <(String, String)>[];
  final savedNames = <String?>[];
  final creationPlans = <CatalogRequest>[];
  late final controller = ProfileController(
    operations: this,
    catalogOperations: this,
    actor: actor,
    newId: () => _id(8000),
    poll: false,
    updateActivity: updates,
    domainChanges: events.stream,
  );

  void dispose() {
    controller.dispose();
    updates.dispose();
    unawaited(events.close());
    db.disposeNotifications();
  }

  OperationResult<T> ok<T extends PublicValue>(T value) =>
      OperationResult.success(
        value,
        OperationMeta(dataRevision: 1, ownerEpoch: actor.ownerEpoch),
      );

  @override
  Future<OperationResult<ProfilesPage>> listProfiles(
    Actor actor, {
    int limit = 50,
    String? cursor,
  }) async {
    final start = int.parse(cursor ?? '0');
    return ok(
      ProfilesPage(
        items: fixture.profiles.skip(start).take(limit).toList(),
        snapshotRevision:
            listRevision ?? db.state.settings.profilesListRevision,
        nextCursor: start + limit < fixture.profiles.length
            ? (start + limit).toString()
            : null,
      ),
    );
  }

  static const _trust = TrustView(
    trustRevision: 1,
    observationRevision: 1,
    changed: false,
  );
  ConnectionView connection = const ConnectionView(
    state: ConnectionState.disconnected,
  );

  @override
  Future<OperationResult<TrustView>> getTrust(Actor actor, String id) async =>
      ok(_trust);

  @override
  Future<OperationResult<ConnectionView>> getConnection(
    Actor actor,
    String id,
  ) async => ok(connection);

  @override
  Future<OperationResult<ConnectionView>> cancelConnection(
    Actor actor,
    String id, {
    required String attemptId,
  }) async {
    cancellations.add((id, attemptId));
    connection = const ConnectionView(state: ConnectionState.cancelled);
    return ok(connection);
  }

  @override
  Future<OperationResult<MutationValue>> createWithAssignment(
    UiActor actor,
    ProfileDraft draft, {
    required String mutationId,
    required CatalogRequest request,
    String? groupId,
    Set<String> tagIds = const {},
  }) async {
    creationPlans.add(request);
    if (!request.claim()) throw const OperationFailure(FailureCode.conflict);
    db.read((r) => request.check(actor, r));
    return ok(MutationValue(entityId: _id(7), revision: 1));
  }

  @override
  Future<OperationResult<MutationValue>> updateProfile(
    Actor actor,
    String id,
    ProfilePatch patch, {
    required int expectedRevision,
    required String mutationId,
  }) async {
    savedNames.add(patch.displayName);
    return ok(MutationValue(entityId: id, revision: expectedRevision + 1));
  }

  void bind() {
    db.state.syncState
      ..enabled = true
      ..serviceOrigin = 'https://sync.example.test'
      ..accountId = _id(6100)
      ..deviceId = _id(6200)
      ..vaultId = _id(6300);
    db.state.syncState.identityGeneration++;
  }

  Future<void> requireLogin() async {
    db.state.syncState.errorCode = syncLoginRequired;
    db.state.syncState.identityGeneration++;
    await controller.refresh();
  }

  @override
  Future<OperationResult<ProfileDetails>> getProfile(
    Actor actor,
    String id,
  ) async => ok(
    ProfileDetails(
      profile: fixture.profiles.firstWhere((p) => p.profileId == id),
      trust: _trust,
      connection: connection,
    ),
  );

  @override
  Future<CatalogSnapshot> readCatalog(UiActor actor) async {
    final result = db.read((r) => CatalogSnapshot.capture(actor, r));
    await readBarrier?.future;
    return result;
  }

  @override
  Future<OperationResult<MutationValue>> changeCatalog(
    UiActor actor,
    CatalogRequest request,
    CatalogChange change,
  ) async {
    commands.add(change);
    await writeBarrier?.future;
    if (failure != null) return OperationResult.failure(failure!);
    return ok(MutationValue(entityId: _id(5), revision: 1));
  }
}

void main() {
  final root = _id(1001), leaf = _id(1002), prod = _id(2001), web = _id(2002);

  test(
    '1000 profiles retain source order and active workspace across filters',
    () async {
      final ui = CatalogUi(count: 1000);
      addTearDown(ui.dispose);
      final c = ui.controller;
      await c.select(_id(0));
      c.setFilters(groupId: root, tagIds: {prod, web});
      c.setQuery('HOST-9');
      expect(
        c.visibleProfiles,
        c.items.where(
          (p) => p.host.startsWith('host-9') && p.username == 'admin',
        ),
      );
      expect(c.items, hasLength(1000));
      expect(c.details!.profile.profileId, _id(0));
      c.selectAllVisible();
      expect(c.bulkIds, c.visibleProfiles.map((p) => p.profileId).toSet());
      c.setQuery('host-8');
      expect(c.bulkIds, isEmpty);
      c.resetFilters();
      expect(c.visibleProfiles, c.items);
      c.selectAllVisible();
      expect(c.bulkIds, hasLength(1000));
      final prior = c.catalogSnapshot!;
      ui.db.state.settings.profilesListRevision++;
      await c.refresh();
      expect(c.bulkIds, isEmpty);
      expect(
        (await c.changeCatalog(
          prior.request(),
          AssignProfiles(profileIds: [_id(1)]),
        ))?.code,
        FailureCode.conflict,
      );
      expect(ui.commands, isEmpty);
    },
  );

  test(
    'only removed filters clear, account switch resets the entire selection',
    () async {
      final ui = CatalogUi();
      addTearDown(ui.dispose);
      final c = ui.controller;
      await c.refresh();
      c.setFilters(groupId: leaf, tagIds: {prod, web});
      c.setQuery('Server');
      c.selectAllVisible();
      final old = c.catalogSnapshot!.catalog;
      ui.db.state.catalog!
        ..catalogRevision = 2
        ..payload = ServerCatalog(
          groups: old.groups.values,
          tags: [old.tags[prod]!],
          members: [],
          profileIds: ui.fixture.profileIds,
        ).payload;
      await c.refresh();
      expect(c.filterGroupId, leaf);
      expect(c.filterTagIds, {prod});
      expect(c.query, 'Server');
      expect(c.catalogNotice, isNotNull);
      expect(c.bulkIds, isEmpty);
      ui.db.state.catalog!
        ..catalogRevision = 3
        ..payload = ServerCatalog(
          groups: [old.groups[root]!],
          tags: [old.tags[prod]!],
          members: [],
          profileIds: ui.fixture.profileIds,
        ).payload;
      await c.refresh();
      expect(c.filterGroupId, isNull);
      expect(c.filterTagIds, {prod});
      expect(c.query, 'Server');
      c.setFilters(groupId: root, tagIds: {prod});
      ui.bind();
      await c.refresh();
      expect(c.filterGroupId, isNull);
      expect(c.filterTagIds, isEmpty);
      expect(c.query, isEmpty);
      expect(c.catalogNotice, isNull);
    },
  );

  test('login expiration invalidates catalog writes but retains filters in the same account', () async {
    final ui = CatalogUi()..bind();
    addTearDown(ui.dispose);
    final c = ui.controller;
    await c.refresh();
    c.setFilters(groupId: leaf, tagIds: {web});
    c.setQuery('Server');
    c.selectAllVisible();
    final previous = c.catalogSnapshot!;
    await ui.requireLogin();
    expect(c.currentCatalog(previous), isFalse);
    expect(c.bulkIds, isEmpty);
    expect(
      (await c.changeCatalog(
        previous.request(),
        const SaveTag(name: 'local'),
      ))?.code,
      FailureCode.conflict,
    );
    expect(ui.commands, isEmpty);
    expect(c.filterGroupId, leaf);
    expect(c.filterTagIds, {web});
    expect(c.query, 'Server');
    ui.db.state.syncState
      ..errorCode = null
      ..deviceId = _id(6201);
    ui.db.state.syncState.identityGeneration++;
    await c.refresh();
    expect(c.filterGroupId, leaf);
    expect(c.filterTagIds, {web});
    expect(c.query, 'Server');
    ui.db.state.syncState.accountId = _id(6101);
    ui.db.state.syncState.identityGeneration++;
    await c.refresh();
    expect(c.filterGroupId, isNull);
    expect(c.filterTagIds, isEmpty);
    expect(c.query, isEmpty);
  });

  test(
    'late reads, mixed revisions and corrupt catalogs cannot drive edits',
    () async {
      final ui = CatalogUi();
      addTearDown(ui.dispose);
      final c = ui.controller;
      final seen = <int?>[];
      c.addListener(() => seen.add(c.catalogSnapshot?.catalogRevision));
      ui.readBarrier = Completer<void>();
      final loading = c.refresh();
      await Future<void>.delayed(Duration.zero);
      ui.db.state.catalog!.catalogRevision = 2;
      ui.events.add(null);
      ui.readBarrier!.complete();
      await loading;
      expect(seen, isNot(contains(1)));
      expect(c.catalogSnapshot!.catalogRevision, 2);
      ui.listRevision = 3;
      await c.refresh();
      expect(c.catalogSnapshot, isNull);
      expect(c.catalogError?.code, FailureCode.conflict);
      ui.listRevision = null;
      ui.db.state.catalog!.payload = '{';
      await c.refresh();
      expect(c.catalogSnapshot, isNull);
      expect(c.catalogError?.code, FailureCode.storageUnavailable);
      expect(c.items, hasLength(2));
    },
  );

  test(
    'pending command blocks repeats and disposes unsent credentials',
    () async {
      final ui = CatalogUi();
      addTearDown(ui.dispose);
      final c = ui.controller;
      await c.refresh();
      ui.writeBarrier = Completer<void>();
      final change = c.changeCatalog(
        c.catalogSnapshot!.request(),
        const SaveTag(name: 'A'),
      );
      final password = PasswordInput('fixture');
      final denied = await c.create(
        ProfileDraft(
          displayName: 'b',
          host: 'b',
          username: 'admin',
          authentication: password,
        ),
        'mutation',
      );
      expect(denied?.code, FailureCode.conflict);
      expect(() => password.password, throwsStateError);
      expect(ui.updates.blocker, UpdateBlocker.data);
      ui.writeBarrier!.complete();
      expect(await change, isNull);
      expect(ui.updates.blocker, isNull);
      expect(ui.commands, hasLength(1));
    },
  );

  Future<void> mount(
    WidgetTester tester,
    CatalogUi ui, {
    Future<void> Function()? onImport,
  }) async {
    addTearDown(ui.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: ProfileViewPanel(
            controller: ui.controller,
            pickKey: () async => null,
            onImport: onImport,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('sync login expiration preserves an independent profile edit', (
    tester,
  ) async {
    final ui = CatalogUi(count: 1)..bind();
    await mount(tester, ui);
    await press(tester, find.byTooltip('Server 0').first);
    await press(tester, find.byTooltip('Действия профиля'));
    await press(tester, find.text('Изменить профиль'));
    final name = find
        .descendant(
          of: find.byType(ProfileForm),
          matching: find.byType(TextField),
        )
        .first;
    await tester.enterText(name, 'New local name');
    await ui.requireLogin();
    await tester.pumpAndSettle();
    expect(find.byType(ProfileForm), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, 'New local name');
    await press(tester, find.text('Сохранить'));
    expect(ui.savedNames, ['New local name']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'login expiration requires explicit recheck of a new profile placement',
    (tester) async {
      final ui = CatalogUi(count: 1)..bind();
      await mount(tester, ui);
      ui.controller.setFilters(groupId: leaf);
      await tester.pumpAndSettle();
      await press(tester, find.byTooltip('Добавить сервер'));
      final fields = find.descendant(
        of: find.byType(ProfileForm),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'New server');
      await tester.enterText(fields.at(1), 'new.test');
      await tester.enterText(fields.last, 'synthetic');
      await ui.requireLogin();
      await tester.pumpAndSettle();
      await press(tester, find.text('Сохранить'));
      expect(
        ui.controller.currentCatalog(ui.creationPlans.single.snapshot),
        isFalse,
      );
      expect(ui.controller.lastSavedProfileId, isNull);
      await press(tester, find.text('Обновить каталог'));
      expect(ui.creationPlans, hasLength(1));
      expect(
        tester.widget<TextField>(fields.first).controller!.text,
        'New server',
      );
      expect(find.text('Обновить каталог'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final phrase in [false, true]) {
    testWidgets(
      'sync login expiration keeps the automatic SSH prompt actionable, phrase=$phrase',
      (tester) async {
        final ui = CatalogUi(count: 1)..bind();
        addTearDown(ui.dispose);
        final monitor = MonitoringHarness();
        addTearDown(monitor.dispose);
        monitor.owner.setActive(true);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final profile = ui.fixture.profiles.single;
        ui.connection = phrase
            ? const ConnectionView(
                state: ConnectionState.needPassphrase,
                attemptId: 'attempt',
                pendingInput: PendingInput(
                  attemptId: 'attempt',
                  nonce: 'phrase',
                  expiresAt: 1900000000000,
                ),
              )
            : ConnectionView(
                state: ConnectionState.needTrust,
                attemptId: 'attempt',
                challenge: TrustChallenge(
                  kind: TrustKind.first,
                  attemptId: 'attempt',
                  nonce: 'key',
                  endpointId: profile.endpointId,
                  profileRevision: 1,
                  trustRevision: 1,
                  observationRevision: 1,
                  fingerprint: 'SHA256:fixture',
                  expiresAt: 1900000000000,
                  host: profile.host,
                  port: profile.port,
                  keyType: 'ssh-ed25519',
                ),
              );
        await tester.pumpWidget(
          MaterialApp(
            theme: BrandTheme.dark,
            home: Scaffold(
              body: ProfileViewPanel(
                controller: ui.controller,
                pickKey: () async => null,
                monitoring: monitor.owner,
                capabilities: PlatformCapabilities.android,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final title = phrase
            ? find.textContaining('Парольная фраза приватного ключа')
            : find.text('Принять ключ сервера SSH?');
        expect(title, findsOneWidget);
        if (phrase) await tester.enterText(find.byType(TextField), 'typed');
        await ui.requireLogin();
        await tester.pumpAndSettle();
        expect(title, findsOneWidget);
        if (phrase)
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'typed',
          );
        expect(ui.cancellations, isEmpty);
        await press(tester, find.text('Отмена'));
        expect(ui.cancellations, [(profile.profileId, 'attempt')]);
        await tester.pumpWidget(const SizedBox.shrink());
        await monitor.owner.stopAdmission();
      },
    );
  }

  testWidgets('empty branches are selectable even before the first profile', (
    tester,
  ) async {
    final ui = CatalogUi(count: 0);
    await mount(tester, ui);
    expect(ui.controller.items, isEmpty);
    await press(tester, find.byTooltip('Фильтры каталога'));
    await press(tester, find.byTooltip('Раскрыть Shop'));
    await press(
      tester,
      find.descendant(
        of: find.byKey(ValueKey('deck-node-$leaf')),
        matching: find.text('Выбрать'),
      ),
    );
    await press(tester, find.text('Применить'));
    expect(ui.controller.filterGroupId, leaf);
    expect(find.text('Shop / Web'), findsOneWidget);
    await press(tester, find.text('Сбросить фильтры'));
    expect(ui.controller.filterGroupId, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'desktop exposes filter, import, group path, tags and login blocker',
    (tester) async {
      final ui = CatalogUi();
      int imports = 0;
      ui.db.state.profiles[_id(1)]!.syncAutoBlocked = true;
      await mount(
        tester,
        ui,
        onImport: () async {
          imports++;
        },
      );
      await press(tester, find.byTooltip('Импорт серверов'));
      expect(imports, 1);
      await press(tester, find.byTooltip('Фильтры каталога'));
      expect(find.byType(DeckPathTree), findsOneWidget);
      await press(tester, find.text('web'));
      await press(tester, find.text('Применить'));
      expect(ui.controller.visibleProfiles.single.profileId, _id(1));
      await press(tester, find.text('Server 1').first);
      expect(
        find.text('Для автоматического подключения войдите вручную'),
        findsWidgets,
      );
      await press(tester, find.text('Настройки'));
      expect(find.text('Shop / Web'), findsOneWidget);
      expect(find.text('prod, web'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('bulk assignment sends only visible IDs and selected changes', (
    tester,
  ) async {
    final ui = CatalogUi();
    await mount(tester, ui);
    await tester.enterText(find.byType(TextField), 'Admin');
    await tester.pumpAndSettle();
    await press(tester, find.byTooltip('Выбрать серверы'));
    await press(tester, find.text('Выбрать все'));
    await press(tester, find.text('Назначить'));
    await press(tester, find.text('Оставить группу'));
    await press(tester, find.text('Без группы').last);
    await press(tester, find.text('web').first);
    await press(tester, find.text('web').last);
    await press(tester, find.text('prod').first);
    await press(tester, find.text('Сохранить'));
    final change = ui.commands.single as AssignProfiles;
    expect(change.profileIds, [_id(1)]);
    expect(change.replaceGroup, isTrue);
    expect(change.groupId, isNull);
    expect(change.add, {prod});
    expect(change.remove, {web});
    expect(ui.controller.bulkIds, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('stale confirmation never applies to a changed list or account', (
    tester,
  ) async {
    final ui = CatalogUi();
    await mount(tester, ui);
    await press(tester, find.byTooltip('Группы и теги'));
    expect(ui.updates.blocker, UpdateBlocker.dialog);
    await press(tester, find.text('Shop / Web'));
    await press(tester, find.text('Удалить'));
    expect(find.textContaining('Серверов в группе: 1'), findsOneWidget);
    ui.db.state.settings.profilesListRevision++;
    await ui.controller.refresh();
    await tester.pumpAndSettle();
    expect(find.text('Подтвердить удаление'), findsNothing);
    expect(find.textContaining('Данные изменились'), findsOneWidget);
    ui.db.state.syncState.identityGeneration++;
    await ui.controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(DeckDialogLayout), findsNothing);
    expect(ui.commands, isEmpty);
    expect(ui.updates.blocker, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lost write reply causes a reread without retry', (tester) async {
    final ui = CatalogUi()
      ..failure = const OperationFailure(FailureCode.storageUnavailable);
    await mount(tester, ui);
    await press(tester, find.byTooltip('Группы и теги'));
    await press(tester, find.text('prod'));
    await press(tester, find.text('Удалить'));
    ui.db.state.catalog!.catalogRevision = 2;
    await press(tester, find.text('Подтвердить удаление'));
    expect((ui.commands.single as RemoveTag).confirmed, isTrue);
    expect(ui.controller.catalogSnapshot!.catalogRevision, 2);
    expect(
      find.textContaining('Не удалось подтвердить сохранение'),
      findsOneWidget,
    );
    expect(find.text('Подтвердить удаление'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'unavailable catalog offers retry independently of the profile list',
    (tester) async {
      final ui = CatalogUi();
      final original = ui.db.state.catalog!.payload;
      ui.db.state.catalog!.payload = '{';
      await mount(tester, ui);
      expect(
        find.textContaining('Не удалось прочитать группы и теги'),
        findsOneWidget,
      );
      expect(find.byTooltip('Группы и теги'), findsNothing);
      expect(ui.controller.items, hasLength(2));
      ui.db.state.catalog!.payload = original;
      await press(tester, find.text('Повторить чтение'));
      expect(find.byTooltip('Группы и теги'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'group and tag management validates, confirms and reports affected profiles',
    (tester) async {
      final ui = CatalogUi();
      await mount(tester, ui);
      await press(tester, find.byTooltip('Группы и теги'));
      await press(tester, find.text('Shop'));
      expect(find.textContaining('дочерние группы'), findsOneWidget);
      await press(tester, find.text('Отмена'));
      await press(tester, find.text('prod'));
      await press(tester, find.text('Удалить'));
      expect(find.textContaining('Серверов с этим тегом: 2'), findsOneWidget);
      await press(tester, find.text('Отмена'));
      expect(ui.commands, isEmpty);
      await press(tester, find.text('Новая группа'));
      await tester.enterText(find.byType(TextField).first, 'Store');
      await tester.enterText(find.byType(TextField).last, '65536');
      await press(tester, find.text('Сохранить'));
      expect(ui.commands, isEmpty);
      await tester.enterText(find.byType(TextField).last, '2223');
      await press(tester, find.text('Сохранить'));
      expect((ui.commands.single as SaveGroup).port, 2223);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
