import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/files_view.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/software/software_models.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../files/test_server.dart';
import '../fixtures/feature_harness.dart' show featureId;
import '../software/software_view_test.dart' show SoftwareWidgetHarness;
import 'catalog_view_test.dart' show CatalogUi;

enum _Exit { tab, server, androidBack }

void main() {
  late CatalogUi ui;
  late ProfileController controller;
  late TestServer server;
  late FilesOwner files;
  const path = '/home/service.conf';
  const text = 'port=8080';
  final cardId = featureId(22);

  setUp(() {
    ui = CatalogUi();
    controller = ui.controller;
    server = TestServer();
    server.files[path] = Uint8List.fromList(text.codeUnits);
    server.host.profile = ui.fixture.profiles.first;
    ui.connection = ConnectionView(
      state: ConnectionState.connected,
      sessionId: server.host.session,
    );
    addTearDown(ui.dispose);
  });

  void selectServer(WidgetTester t, String name) {
    t
        .widget<DeckListItem>(
          find.byWidgetPredicate((w) => w is DeckListItem && w.title == name),
        )
        .onTap!();
  }

  DeckTabs tabs(WidgetTester t) => t.widget<DeckTabs>(find.byType(DeckTabs));

  void selectTab(WidgetTester t, String name) {
    final bar = tabs(t);
    bar.onSelected!(bar.labels.indexOf(name));
  }

  Future<void> mount(
    WidgetTester t, {
    bool android = false,
    SoftwareOwner? software,
    Future<void> Function()? openPage,
  }) async {
    files = server.host.owner(android: android);
    addTearDown(files.dispose);
    if (android) {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      files.lifecycle(AppLifecycleState.resumed);
    }
    await t.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: ProfileViewPanel(
            controller: controller,
            pickKey: () async => null,
            capabilities: android
                ? PlatformCapabilities.android
                : PlatformCapabilities.windows,
            software: software,
            files: files,
            onImport: openPage,
            onApplicationSettings: openPage,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    if (android) {
      await t.tap(find.byTooltip('Открыть меню серверов'));
      await t.pumpAndSettle();
    }
    selectServer(t, 'Server 0');
    await t.pumpAndSettle();
    expect(tabs(t).labels.take(2), ['ПО', 'Файлы']);
    if (software == null) {
      selectTab(t, 'Файлы');
      await t.pump();
      await t.pump();
    }
  }

  // Pending file operations can keep indeterminate progress animating.
  Future<void> advance(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    await t.pump();
  }

  Future<void> attempt(WidgetTester t, _Exit exit) async {
    switch (exit) {
      case _Exit.tab:
        selectTab(t, 'ПО');
      case _Exit.server:
        selectServer(t, 'Server 1');
      case _Exit.androidBack:
        await t.binding.handlePopRoute();
    }
    await advance(t);
  }

  void checkDestination(WidgetTester t, _Exit exit) {
    expect(find.byType(FilesView), findsNothing);
    expect(find.text('Выйти из файлов?'), findsNothing);
    expect(files.attached, isFalse);
    expect(files.directory, isNull);
    expect(files.preview, isNull);
    expect(files.result, isNull);
    expect(controller.selected, switch (exit) {
      _Exit.tab => ui.fixture.profiles.first.profileId,
      _Exit.server => ui.fixture.profiles.last.profileId,
      _Exit.androidBack => null,
    });
    if (exit != _Exit.androidBack) {
      expect(tabs(t).labels[tabs(t).selected], 'ПО');
    }
  }

  for (final exit in _Exit.values) {
    for (final phase in [FilePhase.pick, FilePhase.write, FilePhase.publish]) {
      testWidgets('$exit during $phase requires a decision before leaving', (
        t,
      ) async {
        final android = exit == _Exit.androidBack;
        await mount(t, android: android);
        final local = server.host.local;
        final hold = Completer<void>();
        late final Future<FileResult> pending;
        switch (phase) {
          case FilePhase.pick:
            local.choosing = hold;
            pending = files.upload();
            if (android) files.confirm(files.prompt!);
          case FilePhase.write:
            local.writing = hold;
            pending = files.download(files.directory!.entries.single);
            await t.pump();
            files.confirm(files.prompt!);
          case FilePhase.publish:
            server.ack = hold;
            pending = files.mkdir();
            files.confirm(files.prompt!, name: 'new');
          default:
            fail('unexpected stage');
        }
        await advance(t);
        final lease = server.host.current;
        final folder = files.directory;
        void stillHere() {
          expect(controller.selected, server.host.profile.profileId);
          expect(find.byType(FilesView), findsOneWidget);
          expect(files.directory, same(folder));
          expect(files.phase, phase);
          expect(local.events, isNot(contains('cancel')));
          if (phase != FilePhase.pick) expect(lease.aborts, 0);
        }

        await attempt(t, exit);
        stillHere();
        expect(
          find.textContaining('изменение может выполниться'),
          findsOneWidget,
        );
        expect(
          find.textContaining('неполная или временная копия'),
          findsOneWidget,
        );
        expect(ui.updates.blocker, UpdateBlocker.dialog);
        await t.tap(find.text('Остаться'));
        await advance(t);
        stillHere();
        expect(ui.updates.blocker, isNull);
        await attempt(t, exit);
        stillHere();
        await t.tap(find.text('Отменить и выйти'));
        await t.pumpAndSettle();
        checkDestination(t, exit);
        expect(ui.updates.blocker, isNull);
        expect(
          (await pending).outcome,
          phase == FilePhase.publish
              ? FileOutcome.unknown
              : FileOutcome.cancelled,
        );
        final calls = [...server.calls];
        hold.complete();
        await t.pumpAndSettle();
        checkDestination(t, exit);
        expect(server.calls, calls);
        expect(server.applied, phase == FilePhase.publish ? 1 : 0);
        expect(lease.aborts, 1);
        expect(local.events, switch (phase) {
          FilePhase.pick => ['pick', 'cancel'],
          FilePhase.write => ['pick', 'write', 'cancel'],
          _ => isEmpty,
        });
      });
    }
  }

  for (final preview in [false, true]) {
    testWidgets('leaving during a read cancels immediately, preview=$preview', (
      t,
    ) async {
      final hold = Completer<void>();
      if (!preview) server.beforeList = hold;
      await mount(t, android: preview);
      if (preview) {
        server.beforeRead = hold;
        unawaited(files.open(files.directory!.entries.single));
        await advance(t);
      }
      expect(server.calls.last, preview ? 'read' : 'dir /home');
      final exit = preview ? _Exit.androidBack : _Exit.tab;
      await attempt(t, exit);
      checkDestination(t, exit);
      expect(server.host.current.aborts, 1);
      hold.complete();
      await t.pumpAndSettle();
      checkDestination(t, exit);
      expect(find.byType(DeckCode), findsNothing);
    });
  }

  for (final importing in [false, true]) {
    testWidgets('a full-page route leaves Files first, import=$importing', (
      t,
    ) async {
      final local = server.host.local;
      final opens = <bool>[];
      await mount(
        t,
        openPage: () async {
          opens.add(!files.attached && local.events.last == 'cancel');
        },
      );
      local.choosing = Completer<void>();
      final pending = files.upload();
      await t.tap(
        importing
            ? find.byTooltip('Импорт серверов')
            : find.text('Настройки приложения'),
      );
      await advance(t);
      expect(opens, isEmpty);
      expect(find.text('Выйти из файлов?'), findsOneWidget);
      await t.tap(find.text('Отменить и выйти'));
      await advance(t);
      expect(opens, [true]);
      checkDestination(t, _Exit.tab);
      local.choosing!.complete();
      await t.pumpAndSettle();
      expect((await pending).outcome, FileOutcome.cancelled);
      expect(files.prompt, isNull);
    });
  }

  for (final android in [false, true]) {
    testWidgets(
      'back from a downloading preview keeps its list, android=$android',
      (t) async {
        await mount(t, android: android);
        final folder = files.directory!;
        await files.open(folder.entries.single);
        final preview = files.preview!;
        final local = server.host.local;
        local.writing = Completer<void>();
        final pending = files.download();
        await t.pump();
        files.confirm(files.prompt!);
        await advance(t);
        Future<void> back() async {
          if (android) {
            await t.binding.handlePopRoute();
          } else {
            final button = find.widgetWithText(DeckButton, 'К списку файлов');
            await t.widget<DeckButton>(button).onPressed!();
          }
          await advance(t);
        }

        await back();
        await t.tap(find.text('Остаться'));
        await advance(t);
        expect(files.preview, same(preview));
        expect(files.phase, FilePhase.write);
        expect(local.events, ['pick', 'write']);
        await back();
        await t.tap(find.text('Отменить и выйти'));
        await advance(t);
        expect(files.preview, isNull);
        expect(files.directory, same(folder));
        expect(controller.selected, server.host.profile.profileId);
        expect(local.events, ['pick', 'write', 'cancel']);
        expect((await pending).outcome, FileOutcome.cancelled);
        local.writing!.complete();
        await t.pumpAndSettle();
        expect(find.text('service.conf'), findsOneWidget);
        expect(find.byType(DeckCode), findsNothing);
      },
    );
  }

  for (final leave in [false, true]) {
    testWidgets(
      'revocation cuts off access before the decision, leave=$leave',
      (t) async {
        await mount(t);
        final local = server.host.local;
        local.choosing = Completer<void>();
        final pending = files.upload();
        await attempt(t, _Exit.server);
        expect(find.text('Остаться'), findsOneWidget);
        server.host.allowed = false;
        server.host.changed();
        expect(files.attached, isFalse);
        expect(files.directory, isNull);
        expect(local.events, ['pick', 'cancel']);
        await advance(t);
        expect((await pending).issue, 'REVOKED');
        expect(find.textContaining('Доступ отозван'), findsOneWidget);
        expect(find.text('service.conf'), findsNothing);
        await t.tap(find.text(leave ? 'Отменить и выйти' : 'Остаться'));
        local.choosing!.complete();
        await t.pumpAndSettle();
        expect(local.events, ['pick', 'cancel']);
        expect(files.prompt, isNull);
        expect(files.attached, isFalse);
        if (leave) {
          checkDestination(t, _Exit.server);
        } else {
          expect(controller.selected, server.host.profile.profileId);
        }
      },
    );
  }

  Future<SoftwareWidgetHarness> mountSoftware(
    WidgetTester t, {
    bool android = false,
    required ProfileView cardProfile,
  }) async {
    final h = SoftwareWidgetHarness();
    addTearDown(h.dispose);
    controller = ProfileController(
      operations: ui,
      actor: h.actors.ui,
      newId: h.newId,
      poll: false,
    );
    addTearDown(controller.dispose);
    final state = h.repository.state;
    for (final profile in ui.fixture.profiles) {
      state.profiles[profile.profileId] = Profile()
        ..profileId = profile.profileId
        ..endpointId = profile.endpointId
        ..normalizedHost = profile.host
        ..username = profile.username;
    }
    final card = SoftwareCardRecord()
      ..softwareId = cardId
      ..profileId = cardProfile.profileId
      ..endpointId = cardProfile.endpointId
      ..username = cardProfile.username
      ..host = cardProfile.host
      ..name = 'Service'
      ..configPaths = [path, '/home'];
    state.softwareCards[cardId] = card;
    server.host.card = SoftwareCardView(card, currentTarget: true);
    final software = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    addTearDown(software.dispose);
    await mount(t, android: android, software: software);
    return h;
  }

  Future<void> showCard(WidgetTester t, {bool android = false}) async {
    if (android) {
      final row = find.byKey(ValueKey('deck-row-$cardId'));
      await t.ensureVisible(row);
      await t.tap(row);
    } else {
      final table = t.widget<DeckCollection<SoftwareCardView>>(
        find.byType(DeckCollection<SoftwareCardView>),
      );
      await table.actions!(table.rows.single)
          .whereType<DeckButton>()
          .first
          .onPressed!();
    }
    await t.pumpAndSettle();
  }

  DeckButton configButton(WidgetTester t, [int index = 0]) =>
      t.widget<DeckButton>(
        find.byKey(ValueKey(('software-config', cardId, index))),
      );

  testWidgets(
    'Android backgrounding invalidates an opening config even in the same SSH session',
    (t) async {
      final h = await mountSoftware(
        t,
        android: true,
        cardProfile: server.host.profile,
      );
      await showCard(t, android: true);
      final gate = Completer<void>();
      h.authorizationWait = gate.future;
      final sessionId = server.host.session;
      final pending = Future<void>.sync(configButton(t).onPressed!);
      await t.pump();
      expect(configButton(t).onPressed, isNull);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        files.lifecycle(state);
        t.binding.handleAppLifecycleStateChanged(state);
      }
      gate.complete();
      await pending;
      await t.pumpAndSettle();
      expect(server.host.session, sessionId);
      expect(server.host.leases, isEmpty);
      expect(server.calls, isEmpty);
      expect(find.byType(FilesView), findsNothing);
      expect(
        find.text('Данные или подтверждение уже изменились.'),
        findsOneWidget,
      );
      await configButton(t).onPressed!();
      await t.pumpAndSettle();
      expect(files.preview?.text, text);
      expect(server.host.leases, hasLength(1));
    },
  );

  for (final android in [false, true]) {
    testWidgets('reconnect before card validation finishes, android=$android', (
      t,
    ) async {
      final h = await mountSoftware(
        t,
        android: android,
        cardProfile: server.host.profile,
      );
      await showCard(t, android: android);
      final oldOpen = configButton(t).onPressed!;
      final gate = Completer<void>();
      h.authorizationWait = gate.future;
      final pending = Future<void>.sync(oldOpen);
      await t.pump();
      expect(configButton(t).onPressed, isNull);
      server.host.session = featureId(94);
      server.host.changed();
      ui.connection = ConnectionView(
        state: ConnectionState.connected,
        sessionId: server.host.session,
      );
      // Check both a stale projection and a panel already rebuilt for the same
      // profile with a replacement session.
      if (android) {
        await controller.refresh();
        await t.pump();
      }
      gate.complete();
      await pending;
      await t.pumpAndSettle();
      expect(
        find.text('Данные или подтверждение уже изменились.'),
        findsOneWidget,
      );
      expect(find.byType(FilesView), findsNothing);
      await controller.refresh();
      await t.pumpAndSettle();
      await oldOpen();
      expect(server.host.leases, isEmpty);
      expect(server.calls, isEmpty);
      await configButton(t).onPressed!();
      await t.pumpAndSettle();
      expect(files.preview?.text, text);
      expect(server.host.leases, hasLength(1));
    });

    testWidgets('config and directory return to their card, android=$android', (
      t,
    ) async {
      final profile = server.host.profile;
      await mountSoftware(t, android: android, cardProfile: profile);
      await showCard(t, android: android);
      final details = find.byKey(ValueKey('software-details-$cardId'));
      for (final i in [0, 1]) {
        expect(details, findsOneWidget);
        await configButton(t, i).onPressed!();
        await t.pumpAndSettle();
        expect(details, findsNothing);
        expect(files.activeProfileId, profile.profileId);
        if (i == 0) {
          expect(t.widget<DeckCode>(find.byType(DeckCode)).text, text);
        } else {
          expect(files.directory!.path, '/home');
          expect(find.text('service.conf'), findsOneWidget);
        }
        if (android) {
          await t.binding.handlePopRoute();
        } else {
          final back = find.widgetWithText(DeckButton, 'К карточке ПО');
          await t.widget<DeckButton>(back).onPressed!();
        }
        await t.pumpAndSettle();
        expect(details, findsOneWidget);
        expect(controller.selected, profile.profileId);
        expect(files.attached, isFalse);
      }
      expect(server.host.local.events, isEmpty);
    });
  }

  testWidgets(
    'a second server hides the retiring transfer and retries only from its card',
    (t) async {
      final other = ui.fixture.profiles.last;
      await mountSoftware(t, cardProfile: other);
      server.files['/home/first.dat'] = Uint8List(12345);
      selectTab(t, 'Файлы');
      await t.pumpAndSettle();
      final host = server.host;
      final hold = host.local.closing = Completer<void>();
      final pending = files.download(
        files.directory!.entries.firstWhere((e) => e.name == 'first.dat'),
      );
      await t.pump();
      host.delayRetire = true;
      files.confirm(files.prompt!);
      await advance(t);
      final lease = host.current;
      late final List<String> calls;
      try {
        expect(files.phase, FilePhase.closing);
        expect(files.bytes, 12345);
        expect(find.textContaining('12345 из 12345'), findsOneWidget);
        await attempt(t, _Exit.server);
        ui.connection = ConnectionView(
          state: ConnectionState.connected,
          sessionId: featureId(95),
        );
        await t.tap(find.text('Отменить и выйти'));
        await t.pumpAndSettle();
        expect((await pending).outcome, FileOutcome.cancelled);
        expect(lease.isRetired, isFalse);
        expect(controller.selected, other.profileId);
        host.delayRetire = false;
        host.profile = other;
        host.session = ui.connection.sessionId;
        await showCard(t);
        calls = [...server.calls];
        await configButton(t).onPressed!();
        await advance(t);
        expect(find.textContaining('Канал или файл занят'), findsOneWidget);
        expect(find.textContaining('Скачивание'), findsNothing);
        expect(find.textContaining('12345'), findsNothing);
        expect(find.textContaining('first.dat'), findsNothing);
        expect(find.textContaining('test.txt'), findsNothing);
        expect(find.text('К карточке ПО'), findsOneWidget);
        expect(files.preview, isNull);
      } finally {
        lease.release();
        hold.complete();
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(server.calls, calls);
      expect(host.current, same(lease));
      expect(files.preview, isNull);
      await t
          .widget<DeckButton>(find.widgetWithText(DeckButton, 'К карточке ПО'))
          .onPressed!();
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('software-details-$cardId')), findsOneWidget);
      await configButton(t).onPressed!();
      await t.pumpAndSettle();
      expect(files.activeProfileId, other.profileId);
      expect(files.preview?.text, text);
      expect(server.calls.where((v) => v == 'open $path'), hasLength(1));
    },
  );
}
