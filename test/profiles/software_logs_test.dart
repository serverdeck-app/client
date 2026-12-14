import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/console/console_models.dart';
import 'package:serverdeck/console/console_owner.dart';
import 'package:serverdeck/console/console_view.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/journals/journal_owner.dart';
import 'package:serverdeck/journals/journal_view.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_view.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/software/software_models.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/software/software_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../console/fakes.dart';
import '../fixtures/feature_harness.dart' show featureTurns;
import '../journals/journal_owner_test.dart' show FakeJournalConnection;
import '../software/software_view_test.dart'
    show SoftwareWidgetHarness, WidgetOperationState;
import 'server_workflow_test.dart' show WorkflowOperations;

void main() {
  late SoftwareWidgetHarness h;
  late FakeJournalConnection port;
  late JournalsOwner journals;
  late SoftwareOwner software;
  late FakeConsolePort consolePort;
  late ConsoleOwner console;
  late ProfileController controller;
  setUp(() {
    h = SoftwareWidgetHarness();
    port = FakeJournalConnection()..connected = false;
    journals = JournalsOwner(
      repository: h.repository,
      actor: h.actors.ui,
      connections: port,
      newId: h.newId,
      utcNow: h.clock.now,
      monotonicNow: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    software = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    final state = WidgetOperationState(h);
    consolePort = FakeConsolePort(state.versions)..connected = false;
    console = ConsoleOwner(
      actors: h.actors,
      gate: h.gate,
      state: state,
      repository: h.repository,
      connections: consolePort,
      configuration: () => const ConsoleConfiguration(),
      newId: h.newId,
      monotonicNow: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    final operations = WorkflowOperations()..profile = h.profile;
    controller = ProfileController(
      operations: operations,
      actor: h.actors.ui,
      newId: h.newId,
      poll: false,
    );
  });
  testWidgets(
    'software actions open logs and console for the selected profile',
    (tester) async {
      try {
        final saved = await tester.runAsync(
          () => software.save(
            h.actors.ui,
            h.profile.profileId,
            SoftwareCardInput(
              name: 'Redis',
              version: null,
              service: 'redis.service',
              dataPaths: [],
              configPaths: [],
            ),
            mutationId: h.newId(),
          ),
        );
        final id = saved!.value!.entityId;
        Future<void> openCard() async {
          final collection = tester.widget<DeckCollection<SoftwareCardView>>(
            find.byType(DeckCollection<SoftwareCardView>),
          );
          final card = collection.rows.singleWhere(
            (row) => row.softwareId == id,
          );
          collection.actions!(card).whereType<DeckButton>().first.onPressed!();
          await tester.pumpAndSettle();
        }

        Widget workspace(PlatformCapabilities capabilities) => MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(
            body: ProfileViewPanel(
              pickKey: () async => null,
              controller: controller,
              software: software,
              journals: journals,
              consoles: console,
              capabilities: capabilities,
            ),
          ),
        );
        await tester.pumpWidget(workspace(PlatformCapabilities.windows));
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        await tester.tap(find.text(h.profile.displayName));
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        expect(find.byType(SoftwareView), findsOneWidget);
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        tester
            .widget<DeckButton>(find.byKey(ValueKey('software-logs-$id')))
            .onPressed!();
        await tester.pump();
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        final view = tester.widget<JournalView>(find.byType(JournalView));
        expect(view.profileId, h.profile.profileId);
        expect(view.connectionRevision, h.profile.connectionRevision);
        expect(view.initialService, 'redis.service');
        expect(find.text('Источник: redis.service'), findsOneWidget);
        expect(port.requests, isEmpty);
        tester.widget<DeckTabs>(find.byType(DeckTabs)).onSelected!(0);
        await tester.pumpAndSettle();
        tester.widget<DeckTabs>(find.byType(DeckTabs)).onSelected!(1);
        await tester.pumpAndSettle();
        expect(
          tester.widget<JournalView>(find.byType(JournalView)).initialService,
          isNull,
        );
        tester.widget<DeckTabs>(find.byType(DeckTabs)).onSelected!(0);
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        await openCard();
        tester
            .widget<DeckButton>(find.byKey(ValueKey('software-console-$id')))
            .onPressed!();
        await tester.pumpAndSettle();
        final terminal = tester.widget<ConsoleView>(find.byType(ConsoleView));
        expect(terminal.profileId, h.profile.profileId);
        expect(terminal.connectionRevision, h.profile.connectionRevision);
        expect(terminal.serverLabel, h.profile.displayName);
        expect(consolePort.openings, isEmpty);

        await tester.pumpWidget(workspace(PlatformCapabilities.android));
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        expect(find.byType(ConsoleView), findsNothing);
        expect(find.byType(SoftwareView), findsOneWidget);
        expect(find.text('Логи'), findsNothing);
        expect(find.text('redis.service'), findsOneWidget);
        await tester.tap(find.byKey(ValueKey('deck-row-$id')));
        await tester.pumpAndSettle();
        expect(find.text('Открыть консоль'), findsNothing);
        Future<void> press(String label) async {
          final button = find.widgetWithText(DeckButton, label);
          tester.widget<DeckButton>(button).onPressed!();
          await tester.runAsync(() => featureTurns());
          await tester.pumpAndSettle();
        }

        Future<void> back() async {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }

        expect(find.text('Добавить ПО'), findsNothing);
        await press('История карточки');
        expect(find.text('created'), findsNothing);
        expect(find.text('Карточка создана · Redis'), findsOneWidget);
        final event = find.widgetWithText(
          DeckListItem,
          'Карточка создана · Redis',
        );
        tester.widget<DeckListItem>(event).onTap!();
        await tester.pumpAndSettle();
        expect(find.text('Время события UTC'), findsOneWidget);
        expect(find.text('Источник'), findsOneWidget);
        expect(find.text('История: Redis'), findsOneWidget);
        await press('Написать сообщение');
        expect(find.text('Сообщение о работе'), findsOneWidget);
        final fields = find.byType(DropdownButtonFormField<String>);
        String? value(Finder field) =>
            tester.widget<DropdownButtonFormField<String>>(field).initialValue;
        tester.widget<DropdownButtonFormField<String>>(fields.first).onChanged!(
          'install',
        );
        tester.widget<DropdownButtonFormField<String>>(fields.last).onChanged!(
          'success',
        );
        await tester.pump();
        await back();
        await press('Продолжить ввод');
        expect(value(fields.first), 'install');
        expect(value(fields.last), 'success');
        expect(find.text('Сообщение о работе'), findsOneWidget);
        await back();
        await press('Выйти без сохранения');
        await press('Написать сообщение');
        expect(value(fields.first), 'other');
        expect(value(fields.last), 'unknown');
        await press('Отменить сообщение');
        expect(find.text('История: Redis'), findsOneWidget);
        await back();
        expect(find.text('Подробности: Redis'), findsOneWidget);
        await back();
        expect(find.text('Добавить ПО'), findsOneWidget);
        await press('Добавить ПО');
        expect(find.text('Новая карточка ПО'), findsOneWidget);
        await press('Сохранить карточку');
        expect(find.text('Введите название до 100 символов'), findsOneWidget);
        await back();
        expect(find.text('Выйти без сохранения'), findsNothing);
        await press('Добавить ПО');
        await tester.enterText(
          find.byKey(const ValueKey('software-name')),
          'Draft',
        );
        await press('Отмена');
        await press('Продолжить ввод');
        expect(find.text('Draft'), findsOneWidget);
        await back();
        await press('Выйти без сохранения');
        await press('История');
        expect(find.text('История хоста'), findsOneWidget);
        await back();
        await tester.tap(find.byType(BackButton));
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
        expect(controller.selected, isNull);
        expect(find.text('Добавить сервер'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        await tester.runAsync(() async {
          await software.dispose();
          await journals.dispose();
          await console.dispose();
          await consolePort.events.close();
          await port.stream.close();
          await h.dispose();
        });
      }
    },
  );
}
