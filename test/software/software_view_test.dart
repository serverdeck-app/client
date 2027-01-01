import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/operations/operation_store.dart'
    show OperationException;
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/runtime/update_activity_scope.dart';
import 'package:serverdeck/software/software_models.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/software/software_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/mutation_receipts.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/domain_repository.dart';
import '../fixtures/feature_harness.dart'
    show featureId, FeatureClock, featureTurns;

final class WidgetOperationState implements OperationState {
  WidgetOperationState(this.h);
  final SoftwareWidgetHarness h;
  @override
  String get ownerEpoch => h.actors.ownerEpoch;
  @override
  bool get running => true;
  @override
  int get dataRevision => h.repository.state.settings.dataRevision;
  @override
  EntityVersions? versions(String id) => null;
  @override
  bool isAuthorizedNow(CommandActor actor) => h.actors.owns(actor);
  @override
  Future<void> authorize(CommandActor actor, AuthorizationPoint point) async {
    h.authorizations++;
    if (h.authorizationWait != null) await h.authorizationWait;
    if (h.failure != null) throw h.failure!;
    if (!isAuthorizedNow(actor))
      throw const OperationFailure(FailureCode.authRequired);
  }
}

final class SoftwareWidgetHarness {
  OperationFailure? failure;
  Future<void>? authorizationWait;
  int authorizations = 0;
  SoftwareWidgetHarness() {
    repository.state.profiles[profile.profileId] = Profile()
      ..profileId = profile.profileId
      ..endpointId = profile.endpointId
      ..normalizedHost = profile.host
      ..username = profile.username;
  }
  final actors = ActorAuthority(featureId(9000));
  final repository = MemoryDomainRepository(), clock = FeatureClock();
  final signer = ReceiptSigner(Uint8List.fromList(List.filled(32, 17)));
  late final gate = DomainCommandGate(
    actors: actors,
    state: WidgetOperationState(this),
  );
  int sequence = 100;
  String newId() => featureId(++sequence);
  final profile = ProfileView(
    profileId: featureId(1),
    revision: 1,
    connectionRevision: 1,
    displayName: 'Synthetic',
    host: 'server.invalid',
    port: 22,
    username: 'root',
    authKind: AuthKind.password,
    hasCredential: true,
    endpointId: '0' * 64,
  );
  Future<void> dispose() async {
    gate.stopAdmission();

    signer.dispose();
  }
}

void main() {
  late SoftwareWidgetHarness h;
  late SoftwareOwner owner;
  late String profile;
  setUp(() async {
    h = SoftwareWidgetHarness();
    profile = h.profile.profileId;
    owner = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
  });
  void testSoftwareWidgets(
    String description,
    Future<void> Function(WidgetTester) body,
  ) {
    testWidgets(description, (tester) async {
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        for (var i = 0; i < 6; i++) {
          await tester.pump();
          await tester.runAsync(() => featureTurns());
        }
        await tester.runAsync(() async {
          await owner.dispose();
          await h.dispose();
        });
      }
    });
  }

  Future<void> show(
    WidgetTester tester, {
    Future<void> Function(String)? copyText,
    VoidCallback? console,
    ValueChanged<String>? logs,
    ProfileView? target,
    UpdateActivity? updateActivity,
    bool settle = true,
    bool mobile = false,
  }) async {
    final projection = target ?? h.profile;
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        builder: (context, child) => updateActivity == null
            ? child!
            : UpdateActivityScope(activity: updateActivity, child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SoftwareView(
              mobilePage: mobile
                  ? (body, page, back, footer) =>
                        Column(children: [body, ?footer])
                  : null,
              owner: owner,
              actor: h.actors.ui,
              profile: projection,
              newId: h.newId,
              copyText: copyText,
              onConsole: console,
              onLogs: logs,
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
    }
  }

  Future<void> click(
    WidgetTester tester,
    String text, {
    bool dialog = false,
  }) async {
    final target = dialog
        ? find.descendant(of: find.byType(Dialog), matching: find.text(text))
        : find.text(text);
    await tester.ensureVisible(target.first);
    await tester.tap(target.first);
    for (var i = 0; i < 6; i++) {
      await tester.pump();
      await tester.runAsync(() => featureTurns());
    }
    await tester.pumpAndSettle();
  }

  Future<void> deleteSelected(WidgetTester tester) async {
    await click(tester, 'Удалить карточку');
    await click(tester, 'Удалить карточку', dialog: true);
  }

  Future<String> seed(
    WidgetTester tester, {
    String name = 'Redis',
    SoftwareCardInput? input,
  }) async => (await tester.runAsync(
    () => owner.save(
      h.actors.ui,
      profile,
      input ??
          SoftwareCardInput(
            name: name,
            version: null,
            service: null,
            dataPaths: [],
            configPaths: [],
          ),
      mutationId: h.newId(),
    ),
  ))!.value!.entityId;

  Finder card(String id) => find.byKey(ValueKey('deck-row-$id'));
  Finder cardPanel(String id) => find.byKey(ValueKey('software-details-$id'));

  Finder details(String id) =>
      find.descendant(of: card(id), matching: find.text('Подробности'));

  Future<void> toggle(WidgetTester tester, String id) async {
    if (find.byType(DeckCollection<SoftwareCardView>).evaluate().isEmpty) {
      await tester.ensureVisible(card(id));
      await tester.tap(card(id));
      await tester.pumpAndSettle();
      return;
    }
    final table = tester.widget<DeckCollection<SoftwareCardView>>(
      find.byType(DeckCollection<SoftwareCardView>),
    );
    final row = table.rows.singleWhere((row) => row.softwareId == id);
    final open = table.actions!(row).whereType<DeckButton>().first;
    open.onPressed!();
    await tester.pumpAndSettle();
  }

  testSoftwareWidgets(
    'current check displays agent evidence and clears it on a new observation',
    (tester) async {
      final id = await seed(tester);
      Map<String, dynamic>? facts = {
        'updateState': 'blocked',
        'blockedReason': 'RESTART',
        'healthStatus': 'unhealthy',
        'runningVersion': 'old-process',
        'installedVersion': 'new-package',
        'restartRequired': true,
      };
      owner.latestCheck = (actor, p, c, rev) async {
        expect((p, c, rev), (profile, id, 1));
        return facts;
      };
      await show(tester);
      await toggle(tester, id);
      expect(find.text('RESTART'), findsOneWidget);
      expect(find.text('Обнаружена неисправность'), findsOneWidget);
      expect(find.text('old-process'), findsOneWidget);
      expect(find.text('new-package'), findsOneWidget);
      facts = null;
      await tester.runAsync(
        () => h.repository.write(
          (r) => r.putObservation(
            ObservationRecord()
              ..profileId = profile
              ..cardId = id,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('old-process'), findsNothing);
    },
  );
  testSoftwareWidgets(
    'empty check history still shows retention and the separate OS observation',
    (tester) async {
      owner.latestCheck = (actor, p, c, revision) async => {
        'updateState': 'unchanged',
        'installedVersion': 'retained-version',
      };
      owner.checkHistory = (actor, p, c, cursor) async => {
        'items': [],
        'nextCursor': null,
      };
      await show(tester);
      await click(tester, 'История');
      expect(find.text('История проверок обновлений'), findsOneWidget);
      expect(
        find.textContaining('до 30 дней и до 10 000 проверок на все профили'),
        findsOneWidget,
      );
      expect(find.text('Нет сохранённых записей о проверках'), findsOneWidget);
      expect(find.text('Проверка обновлений ОС'), findsOneWidget);
      expect(find.text('retained-version'), findsOneWidget);
    },
  );
  testSoftwareWidgets(
    'a history gap discards stale pagination and retries from the first page',
    (tester) async {
      final cursors = <String?>[];
      owner.checkHistory = (actor, p, c, cursor) async {
        cursors.add(cursor);
        if (cursor != null) throw const OperationException('HISTORY_GAP');
        final first = cursors.length == 1;
        return {
          'items': [
            <String, dynamic>{
              'checkId': h.newId(),
              'at': '2026-12-14T01:00:00.000Z',
              'observation': <String, dynamic>{
                'updateState': 'blocked',
                'blockedReason': first ? 'SOURCE' : 'OFFLINE',
              },
            },
          ],
          'nextCursor': first ? 'old-page' : null,
        };
      };
      await show(tester);
      await click(tester, 'История');
      expect(find.text('SOURCE'), findsOneWidget);
      await click(tester, 'Далее');
      const gap =
          'История проверок изменилась. Загрузите её с первой страницы.';
      expect(find.text(gap), findsOneWidget);
      expect(find.text('SOURCE'), findsNothing);
      expect(find.text('Далее'), findsNothing);
      expect(find.text('Нет сохранённых записей о проверках'), findsNothing);
      await click(tester, 'Повторить загрузку проверок');
      expect(cursors, [null, 'old-page', null]);
      expect(find.text('OFFLINE'), findsOneWidget);
      expect(find.text(gap), findsNothing);
    },
  );
  testSoftwareWidgets(
    'other history errors still allow retry and refresh on an observation',
    (tester) async {
      var first = true;
      owner.checkHistory = (actor, p, c, cursor) async {
        if (first) throw const OperationException('STORAGE_UNAVAILABLE');
        return {'items': [], 'nextCursor': null};
      };
      await show(tester);
      await click(tester, 'История');
      expect(
        find.text('Не удалось прочитать историю проверок.'),
        findsOneWidget,
      );
      expect(find.text('Повторить загрузку проверок'), findsOneWidget);
      first = false;
      await tester.runAsync(
        () => h.repository.write(
          (r) => r.putObservation(ObservationRecord()..profileId = profile),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Повторить загрузку проверок'), findsNothing);
      expect(find.text('Нет сохранённых записей о проверках'), findsOneWidget);
    },
  );
  testSoftwareWidgets(
    'card history shows separate attempts after grant cancellation',
    (tester) async {
      final id = await seed(tester);
      owner.checkHistory = (actor, p, c, cursor) async {
        expect((p, c), (profile, id));
        return {
          'items': [
            for (final reason in ['CANCELLED', 'NO_METHOD'])
              <String, dynamic>{
                'cardId': id,
                'checkId': h.newId(),
                'at': '2026-12-14T01:00:00.000Z',
                'observation': <String, dynamic>{
                  'updateState': 'blocked',
                  'blockedReason': reason,
                },
              },
          ],
          'nextCursor': null,
        };
      };
      await show(tester);
      await toggle(tester, id);
      await click(tester, 'История карточки');
      expect(
        find.textContaining('до 30 дней и до 10 000 проверок на все профили'),
        findsOneWidget,
      );
      expect(find.text('CANCELLED'), findsOneWidget);
      expect(find.text('NO_METHOD'), findsOneWidget);
    },
  );
  testSoftwareWidgets('delete cannot use consent across a changed SSH target', (
    tester,
  ) async {
    final id = await seed(tester);
    await show(tester);
    await toggle(tester, id);
    await click(tester, 'Удалить карточку');
    h.repository.state.profiles[profile]!.connectionRevision++;
    await click(tester, 'Удалить карточку', dialog: true);
    expect(h.repository.state.softwareCards, contains(id));
    expect(
      h.repository.state.softwareEvents.values.where(
        (event) => event.kind == 'deleted',
      ),
      isEmpty,
    );
  });

  Finder action(String id, String label) => find.descendant(
    of: cardPanel(id),
    matching: find.widgetWithText(DeckButton, label),
  );

  String seedEvent({
    String kind = 'note',
    String? softwareId,
    String? softwareName = 'Snapshot name',
    String summary = 'Synthetic message',
    bool mcp = false,
    String outcome = 'success',
    int? createdAt,
  }) {
    final id = h.newId();
    h.repository.state.softwareEvents[id] = SoftwareEventRecord()
      ..eventId = id
      ..profileId = profile
      ..endpointId = h.profile.endpointId
      ..host = 'original.invalid'
      ..port = 2222
      ..username = 'saved-user'
      ..softwareId = softwareId
      ..softwareName = softwareName
      ..kind = kind
      ..action = kind == 'note' ? 'install' : null
      ..outcome = kind == 'note' ? outcome : null
      ..changedFields = kind == 'updated' ? ['version', 'service'] : []
      ..actorKind = mcp ? 'mcp' : 'ui'
      ..clientId = mcp ? featureId(77) : null
      ..summary = summary
      ..createdAt = createdAt ?? h.clock.now() + h.sequence;
    return id;
  }

  Finder event(String id) => find.byKey(ValueKey('software-event-$id'));
  Finder eventDetails(String id) => find.descendant(
    of: event(id),
    matching: find.text('Подробности события'),
  );
  Future<void> toggleEvent(WidgetTester tester, String id) async {
    await tester.ensureVisible(eventDetails(id));
    await tester.tap(eventDetails(id));
    await tester.pumpAndSettle();
  }

  Finder eventText(String id, String text) =>
      find.descendant(of: event(id), matching: find.textContaining(text));
  DeckKeyValue eventValue(WidgetTester tester, String id, String label) =>
      tester
          .widgetList<DeckKeyValue>(
            find.descendant(of: event(id), matching: find.byType(DeckKeyValue)),
          )
          .singleWhere((value) => value.label == label);

  testSoftwareWidgets(
    'logs passes exact valid unit and explains unavailable cases',
    (tester) async {
      final units = <String>[];
      final id = await seed(
        tester,
        input: SoftwareCardInput(
          name: 'Redis',
          version: null,
          service: 'redis@main.service',
          dataPaths: [],
          configPaths: [],
        ),
      );
      await show(tester, logs: units.add);
      DeckButton button() =>
          tester.widget<DeckButton>(find.byKey(ValueKey('software-logs-$id')));
      expect(button().onPressed, isNotNull);
      button().onPressed!();
      expect(units, ['redis@main.service']);
      expect(h.repository.state.softwareEvents.length, 1);
      await show(tester);
      expect(button().onPressed, isNull);
      expect(button().disabledReason, 'Журналы недоступны');
      h.repository.state.softwareCards[id]!.service = 'redis; rm -rf /';
      await show(tester, logs: units.add);
      await click(tester, 'Обновить список');
      expect(button().onPressed, isNull);
      expect(button().disabledReason, contains('.service'));
      h.repository.state.softwareCards[id]!.service = 'docker:example';
      await click(tester, 'Обновить список');
      expect(button().onPressed, isNull);
      expect(button().disabledReason, 'Только systemd');
      expect(find.text('docker:example'), findsWidgets);
      expect(units, ['redis@main.service']);
      h.repository.state.softwareCards[id]!.service = null;
      await click(tester, 'Обновить список');
      expect(button().disabledReason, 'Служба не указана');
      h.repository.state.profiles[profile]!.endpointId = '1' * 64;
      await click(tester, 'Обновить список');
      expect(button().disabledReason, 'Карточка относится к другому хосту');
      expect(
        find.descendant(
          of: card(id),
          matching: find.text('Другой хост профиля'),
        ),
        findsOneWidget,
      );
      await toggle(tester, id);
      expect(
        find.descendant(
          of: cardPanel(id),
          matching: find.text('root@server.invalid:22'),
        ),
        findsWidgets,
      );
    },
  );

  testSoftwareWidgets(
    'event summary covers kinds, author, UTC and reported outcomes',
    (tester) async {
      final ids = {
        for (final kind in ['created', 'updated', 'deleted', 'note'])
          kind: seedEvent(kind: kind, mcp: kind == 'note'),
      };
      final host = seedEvent(
        softwareName: null,
        outcome: 'failed',
        createdAt: 9007199254740991,
      );
      await show(tester);
      await click(tester, 'История');
      for (final entry in {
        'created': 'Карточка создана',
        'updated': 'Карточка изменена',
        'deleted': 'Карточка удалена',
        'note': 'Сообщение',
      }.entries) {
        final id = ids[entry.key]!;
        expect(eventText(id, '${entry.value} · Snapshot name'), findsOneWidget);
        expect(
          eventText(
            id,
            entry.key == 'note' ? 'MCP: ${featureId(77)}' : 'Пользователь',
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: event(id), matching: find.byType(DeckKeyValue)),
          findsNothing,
        );
        if (entry.key != 'note') {
          expect(eventText(id, ' · Сообщённый исход: success'), findsNothing);
        }
      }
      expect(
        eventText(ids['note']!, ' · Сообщённый исход: success'),
        findsOneWidget,
      );
      expect(eventText(host, 'Сообщение · Хост'), findsOneWidget);
      expect(eventText(host, ' · Сообщённый исход: failed'), findsOneWidget);
      expect(eventText(host, ' · 9007199254740991 ms UTC'), findsOneWidget);
      await toggleEvent(tester, ids['updated']!);
      expect(
        eventValue(tester, ids['updated']!, 'Изменённые поля').value,
        'version, service',
      );
      await toggleEvent(tester, ids['note']!);
      expect(
        eventValue(tester, ids['note']!, 'Источник').value,
        'MCP: ${featureId(77)}',
      );
      expect(eventValue(tester, ids['note']!, 'Действие').value, 'install');
      expect(
        eventValue(tester, ids['note']!, 'Сообщённый исход').value,
        'success',
      );
      final millis = h.repository.state.softwareEvents[ids['note']]!.createdAt;
      expect(
        eventValue(tester, ids['note']!, 'Время события UTC').selectable,
        isTrue,
      );
      final local = eventValue(tester, ids['note']!, 'Местное время').value;
      expect(eventText(ids['note']!, local), findsNWidgets(2));
      expect(
        eventValue(tester, ids['note']!, 'Время события UTC').value,
        DateTime.fromMillisecondsSinceEpoch(
          millis,
          isUtc: true,
        ).toIso8601String(),
      );
    },
  );

  testSoftwareWidgets(
    'event preview has Unicode-safe 160 limit and full selectable literal text',
    (tester) async {
      final exactly = '🙂' * 160;
      final longer = '${'🙂' * 160}z';
      final exactId = seedEvent(summary: exactly);
      final longId = seedEvent(summary: longer);
      const literal = '  line one\r\n\tline two   [link](bad://literal)  ';
      final literalId = seedEvent(summary: literal);
      final emptyId = seedEvent(summary: ' \r\n\t ');
      await show(tester);
      await click(tester, 'История');
      expect(eventText(exactId, exactly), findsOneWidget);
      expect(eventText(longId, '${'🙂' * 159}…'), findsOneWidget);
      expect(
        eventText(literalId, 'line one line two [link](bad://literal)'),
        findsOneWidget,
      );
      expect(eventText(emptyId, 'Без текста'), findsOneWidget);
      await toggleEvent(tester, longId);
      expect(eventValue(tester, longId, 'Сообщение').value, longer);
      expect(eventValue(tester, longId, 'Сообщение').selectable, isTrue);
      await toggleEvent(tester, literalId);
      expect(eventValue(tester, literalId, 'Сообщение').value, literal);
      expect(
        eventValue(tester, literalId, 'Цель').value,
        'saved-user@original.invalid:2222',
      );
      expect(eventValue(tester, literalId, 'Цель').selectable, isTrue);
    },
  );

  testSoftwareWidgets(
    'event disclosure is independent, keyboard accessible and effect-free',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final id = await seed(tester);
        final first = seedEvent(softwareId: id);
        final second = seedEvent(softwareId: id);
        var console = 0;
        await show(tester, console: () => console++);
        await click(tester, 'История');
        final reads = h.authorizations;
        final revision = h.repository.state.settings.dataRevision;
        final events = h.repository.state.softwareEvents.length;
        expect(
          tester.getSemantics(eventDetails(first)),
          isSemantics(hasExpandedState: true, isExpanded: false),
        );
        Focus.of(tester.element(eventDetails(first))).requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(eventDetails(first)),
          isSemantics(hasExpandedState: true, isExpanded: true),
        );
        expect(eventText(first, 'Цель'), findsOneWidget);
        expect(eventText(second, 'Цель'), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(eventText(first, 'Цель'), findsNothing);
        final rowTitle = eventText(first, 'Сообщение · Snapshot name');
        await tester.ensureVisible(rowTitle);
        await tester.tap(rowTitle);
        await tester.pumpAndSettle();
        expect(eventText(first, 'Цель'), findsOneWidget);
        await toggleEvent(tester, first);
        await toggleEvent(tester, first);
        await toggleEvent(tester, second);
        await click(tester, 'К списку ПО');
        await toggle(tester, id);
        await click(tester, 'История');
        expect(eventText(first, 'Цель'), findsOneWidget);
        expect(eventText(second, 'Цель'), findsOneWidget);
        await click(tester, 'К списку ПО');
        await tester.enterText(
          find.descendant(
            of: find.byType(DeckSearch),
            matching: find.byType(TextField),
          ),
          'absent',
        );
        await tester.pumpAndSettle();
        await click(tester, 'История');
        expect(eventText(first, 'Цель'), findsOneWidget);
        expect(h.authorizations, reads);
        expect(h.repository.state.settings.dataRevision, revision);
        expect(h.repository.state.softwareEvents.length, events);
        expect(console, 0);
      } finally {
        semantics.dispose();
      }
    },
  );

  testSoftwareWidgets(
    'event refresh preserves ids, failures retain disclosure and removed ids are forgotten',
    (tester) async {
      final first = seedEvent();
      await show(tester);
      await click(tester, 'История');
      await toggleEvent(tester, first);
      final second = seedEvent();
      await click(tester, 'Обновить список');
      expect(eventText(first, 'Цель'), findsOneWidget);
      expect(eventText(second, 'Цель'), findsNothing);
      h.failure = const OperationFailure(FailureCode.storageUnavailable);
      await click(tester, 'Обновить список');
      expect(eventText(first, 'Цель'), findsOneWidget);
      h.failure = null;
      await click(tester, 'Обновить список');
      expect(eventText(first, 'Цель'), findsOneWidget);
      final removed = h.repository.state.softwareEvents.remove(first)!;
      await click(tester, 'Обновить список');
      expect(event(first), findsNothing);
      h.repository.state.softwareEvents[first] = removed;
      await click(tester, 'Обновить список');
      expect(eventText(first, 'Цель'), findsNothing);
    },
  );

  testSoftwareWidgets('history round trip retains search and selected card', (
    tester,
  ) async {
    final id = await seed(tester);
    final other = await seed(tester, name: 'Docker');
    final entry = seedEvent(softwareId: id);
    await show(tester);
    expect(event(entry), findsNothing);
    final search = find.descendant(
      of: find.byType(DeckSearch),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'red');
    await tester.pumpAndSettle();
    await toggle(tester, id);
    await click(tester, 'История карточки');
    expect(event(entry), findsOneWidget);
    expect(card(id), findsNothing);
    await toggleEvent(tester, entry);
    await click(tester, 'К списку ПО');
    expect(tester.widget<TextField>(search).controller!.text, 'red');
    expect(cardPanel(id), findsOneWidget);
    expect(card(other), findsNothing);
    expect(event(entry), findsNothing);
    await click(tester, 'История карточки');
    expect(eventText(entry, 'Цель'), findsOneWidget);
    await click(tester, 'К списку ПО');
    h.failure = const OperationFailure(FailureCode.storageUnavailable);
    await click(tester, 'История карточки');
    expect(eventText(entry, 'Цель'), findsOneWidget);
    h.failure = null;
  });

  testSoftwareWidgets('event history filters and profile reset disclosure', (
    tester,
  ) async {
    final cardId = await seed(tester);
    final id = seedEvent(softwareId: cardId);
    await show(tester);
    await click(tester, 'История');
    await toggleEvent(tester, id);
    await click(tester, 'К списку ПО');
    await toggle(tester, cardId);
    await click(tester, 'История карточки');
    expect(eventText(id, 'Цель'), findsNothing);
    await toggleEvent(tester, id);
    await click(tester, 'История хоста');
    expect(eventText(id, 'Цель'), findsNothing);
    await toggleEvent(tester, id);
    final old = h.profile;
    final other = ProfileView(
      profileId: featureId(2),
      revision: 1,
      connectionRevision: 1,
      displayName: 'Other',
      host: old.host,
      port: old.port,
      username: old.username,
      authKind: old.authKind,
      hasCredential: true,
      endpointId: old.endpointId,
    );
    h.repository.state.profiles[other.profileId] = Profile()
      ..profileId = other.profileId
      ..endpointId = other.endpointId
      ..normalizedHost = other.host
      ..username = other.username;
    await show(tester, target: other);
    expect(event(id), findsNothing);
    await show(tester);
    await click(tester, 'История');
    expect(eventText(id, 'Цель'), findsNothing);
  });

  testSoftwareWidgets(
    'history pagination resets events independently of card pagination',
    (tester) async {
      for (var i = 0; i < 26; i++) {
        await seed(tester, name: 'Page card $i');
      }
      h.repository.state.softwareEvents.clear();
      final ids = [for (var i = 0; i < 26; i++) seedEvent(summary: 'Event $i')];
      await show(tester);
      await click(tester, 'История');
      await toggleEvent(tester, ids.last);
      await click(tester, 'К списку ПО');
      tester
          .widgetList<DeckPagination>(find.byType(DeckPagination))
          .first
          .onPageChanged(1);
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
      await click(tester, 'История');
      expect(eventText(ids.last, 'Цель'), findsOneWidget);
      Future<void> pageHistory(int page) async {
        tester
            .widgetList<DeckPagination>(find.byType(DeckPagination))
            .last
            .onPageChanged(page);
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
      }

      await pageHistory(1);
      expect(event(ids.last), findsNothing);
      await toggleEvent(tester, ids.first);
      await pageHistory(0);
      expect(eventText(ids.last, 'Цель'), findsNothing);
      await pageHistory(1);
      expect(eventText(ids.first, 'Цель'), findsNothing);
    },
  );

  testSoftwareWidgets(
    'software table exposes columns and single selection without effects',
    (tester) async {
      final first = await seed(tester);
      final second = await seed(tester, name: 'Nginx');
      var consoleCalls = 0;
      await show(tester, console: () => consoleCalls++);
      final table = tester.widget<DeckCollection<SoftwareCardView>>(
        find.byType(DeckCollection<SoftwareCardView>),
      );
      expect(table.columns.map((column) => column.label), [
        'Название',
        'Версия',
        'Служба',
      ]);
      expect(table.rows.map((row) => row.softwareId), [first, second]);
      for (final row in table.rows) {
        expect(table.columns[1].value(row), 'Не указана');
        expect(table.columns[2].value(row), 'Не указана');
      }
      expect(
        find.descendant(
          of: card(first),
          matching: find.text('root@server.invalid:22'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: card(second),
          matching: find.text('root@server.invalid:22'),
        ),
        findsNothing,
      );
      expect(find.text('Данные'), findsNothing);
      expect(find.text('Изменить карточку'), findsNothing);
      final reads = h.authorizations;
      final revision = h.repository.state.settings.dataRevision;
      final events = h.repository.state.softwareEvents.length;
      await toggle(tester, first);
      expect(action(first, 'Изменить карточку'), findsOneWidget);
      expect(action(second, 'Изменить карточку'), findsNothing);
      expect(
        tester
            .widgetList<DeckKeyValue>(
              find.descendant(
                of: cardPanel(first),
                matching: find.byType(DeckKeyValue),
              ),
            )
            .singleWhere((value) => value.label == 'Служба')
            .value,
        'Не указана',
      );
      expect(find.text('Нет сведений'), findsNWidgets(2));
      await toggle(tester, second);
      expect(action(first, 'Изменить карточку'), findsNothing);
      expect(action(second, 'Изменить карточку'), findsOneWidget);
      await toggle(tester, second);
      expect(find.text('Изменить карточку'), findsNothing);
      await toggle(tester, first);
      await click(tester, 'Закрыть подробности');
      expect(find.text('Изменить карточку'), findsNothing);
      expect(h.authorizations, reads);
      expect(h.repository.state.settings.dataRevision, revision);
      expect(h.repository.state.softwareEvents.length, events);
      expect(consoleCalls, 0);
    },
  );

  testSoftwareWidgets(
    'details preserve full literal values, paths and UTC fallback',
    (tester) async {
      final name = 'Long software ${'n' * 80}';
      final version = 'v${'1' * 250}';
      final path = '/data/${'x' * 900}';
      final id = await seed(
        tester,
        input: SoftwareCardInput(
          name: name,
          version: version,
          service: 'redis-server.service',
          dataPaths: [path, '/data/second'],
          configPaths: ['/etc/redis/a.conf', '/etc/redis/b.conf'],
        ),
      );
      await show(tester);
      expect(find.text(name), findsOneWidget);
      expect(
        find.descendant(of: card(id), matching: find.text(version)),
        findsOneWidget,
      );
      await toggle(tester, id);
      final values = tester
          .widgetList<DeckKeyValue>(
            find.descendant(
              of: cardPanel(id),
              matching: find.byType(DeckKeyValue),
            ),
          )
          .toList();
      expect(
        values.singleWhere((v) => v.label == 'Данные').value,
        '$path\n/data/second',
      );
      expect(values.singleWhere((v) => v.label == 'Данные').selectable, isTrue);
      expect(
        values.singleWhere((v) => v.label == 'Конфиги').value,
        '/etc/redis/a.conf\n/etc/redis/b.conf',
      );
      expect(
        values.singleWhere((v) => v.label == 'Исходный хост').value,
        'root@server.invalid:22',
      );
      expect(
        values.singleWhere((v) => v.label == 'Исходный хост').selectable,
        isTrue,
      );
      expect(
        find.descendant(
          of: cardPanel(id),
          matching: find.text('redis-server.service'),
        ),
        findsOneWidget,
      );
      final timestamp = tester.widget<DeckTimestamp>(
        find.descendant(
          of: cardPanel(id),
          matching: find.byType(DeckTimestamp),
        ),
      );
      expect(timestamp.value!.isUtc, isTrue);
      expect(
        tester
            .widgetList<DeckCopyButton>(find.byType(DeckCopyButton))
            .singleWhere((b) => b.label == 'Копировать UTC')
            .value,
        timestamp.value!.toIso8601String(),
      );
      expect(
        timestamp.value!.millisecondsSinceEpoch,
        h.repository.state.softwareCards[id]!.updatedAt,
      );
      h.repository.state.softwareCards[id]!.updatedAt = 9007199254740991;
      await click(tester, 'Обновить список');
      expect(find.text('9007199254740991 ms UTC'), findsOneWidget);
      expect(find.text('Копировать UTC'), findsNothing);
      expect(action(id, 'История карточки'), findsOneWidget);
    },
  );

  testSoftwareWidgets(
    'keyboard selects software and exposes selected row semantics',
    (tester) async {
      final semantics = tester.ensureSemantics();
      try {
        final id = await seed(tester);
        await show(tester);
        expect(
          tester.getSemantics(card(id)),
          isSemantics(hasSelectedState: true, isSelected: false),
        );
        // Focus the existing C19 interactive tile, without assuming a tab position.
        final focus = Focus.of(tester.element(details(id)));
        focus.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(action(id, 'Изменить карточку'), findsOneWidget);
        expect(
          tester.getSemantics(card(id)),
          isSemantics(hasSelectedState: true, isSelected: true),
        );
        expect(
          find.descendant(
            of: card(id),
            matching: find.bySemanticsLabel(RegExp('Подробности')),
          ),
          findsWidgets,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(action(id, 'Изменить карточку'), findsNothing);
        expect(
          tester.getSemantics(card(id)),
          isSemantics(hasSelectedState: true, isSelected: false),
        );
      } finally {
        semantics.dispose();
      }
    },
  );

  testSoftwareWidgets('mobile deletion keeps details open until refusal', (
    tester,
  ) async {
    final id = await seed(tester);
    await show(tester, mobile: true);
    await toggle(tester, id);
    final menu = find.byTooltip('Действия карточки');
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await click(tester, 'Удалить карточку');
    final blocked = Completer<void>();
    h.authorizationWait = blocked.future;
    final close = action(id, 'Закрыть подробности');
    try {
      await click(tester, 'Удалить карточку', dialog: true);
      expect(tester.widget<DeckButton>(close).onPressed, isNull);
      h.failure = const OperationFailure(FailureCode.authRequired);
    } finally {
      h.authorizationWait = null;
      blocked.complete();
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
    }
    expect(h.repository.state.softwareCards, contains(id));
    expect(find.byType(DeckNotice), findsWidgets);
    expect(tester.widget<DeckButton>(close).onPressed, isNotNull);
  });

  testSoftwareWidgets(
    'mobile reread cannot replace a new draft after cancellation',
    (tester) async {
      final id = await seed(tester);
      await show(tester, mobile: true);
      await toggle(tester, id);
      await click(tester, 'Изменить карточку');
      h.repository.state.softwareCards[id]!.revision++;
      await click(tester, 'Сохранить карточку');
      final blocked = Completer<void>();
      h.authorizationWait = blocked.future;
      final name = find.byKey(const ValueKey('software-name'));
      try {
        tester
            .widget<DeckButton>(
              find.widgetWithText(DeckButton, 'Перечитать карточку'),
            )
            .onPressed!();
        await tester.pump();
        await click(tester, 'Отмена');
        await click(tester, 'Закрыть подробности');
        await click(tester, 'Добавить ПО');
        await tester.enterText(name, 'New draft');
      } finally {
        h.authorizationWait = null;
        blocked.complete();
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
      }
      expect(tester.widget<DeckTextField>(name).controller!.text, 'New draft');
      expect(find.text('Новая карточка ПО'), findsOneWidget);
    },
  );

  testSoftwareWidgets(
    'mobile note defaults reset on connection revision change',
    (tester) async {
      await show(tester, mobile: true);
      await click(tester, 'История');
      await click(tester, 'Написать сообщение');
      final fields = find.byType(DropdownButtonFormField<String>);
      tester.widget<DropdownButtonFormField<String>>(fields.first).onChanged!(
        'install',
      );
      tester.widget<DropdownButtonFormField<String>>(fields.last).onChanged!(
        'success',
      );
      await tester.pump();
      final p = h.profile;
      await show(
        tester,
        mobile: true,
        target: ProfileView(
          profileId: p.profileId,
          revision: p.revision + 1,
          connectionRevision: p.connectionRevision + 1,
          displayName: p.displayName,
          host: p.host,
          port: p.port,
          username: p.username,
          authKind: p.authKind,
          hasCredential: p.hasCredential,
          endpointId: p.endpointId,
        ),
      );
      await click(tester, 'История');
      await click(tester, 'Написать сообщение');
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(fields.first)
            .initialValue,
        'other',
      );
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(fields.last)
            .initialValue,
        'unknown',
      );
    },
  );

  testSoftwareWidgets('pending preserves action rules and console callback', (
    tester,
  ) async {
    final id = await seed(tester);
    var consoleCalls = 0;
    await show(tester, console: () => consoleCalls++);
    await toggle(tester, id);
    await click(tester, 'Изменить карточку');
    final blocked = Completer<void>();
    h.authorizationWait = blocked.future;
    try {
      final save = tester.widget<DeckButton>(
        find.widgetWithText(DeckButton, 'Сохранить карточку'),
      );
      save.onPressed!();
      await tester.pump();
      for (final label in [
        'Изменить карточку',
        'Удалить карточку',
        'История карточки',
      ]) {
        expect(tester.widget<DeckButton>(action(id, label)).onPressed, isNull);
      }
      final logsButton = tester.widget<DeckButton>(
        find.byKey(ValueKey('software-logs-$id')),
      );
      expect(logsButton.onPressed, isNull);
      expect(logsButton.disabledReason, 'Операция выполняется');
      tester.widget<DeckButton>(action(id, 'Открыть консоль')).onPressed!();
      expect(consoleCalls, 1);
    } finally {
      h.authorizationWait = null;
      blocked.complete();
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
    }
    expect(h.repository.state.softwareCards[id]!.revision, 2);
    expect(
      tester.widget<DeckButton>(action(id, 'Изменить карточку')).onPressed,
      isNotNull,
    );
  });

  testSoftwareWidgets('profile change and return reset disclosure', (
    tester,
  ) async {
    final id = await seed(tester);
    final old = h.profile;
    final other = ProfileView(
      profileId: featureId(2),
      revision: 1,
      connectionRevision: 1,
      displayName: 'Other',
      host: old.host,
      port: old.port,
      username: old.username,
      authKind: old.authKind,
      hasCredential: true,
      endpointId: old.endpointId,
    );
    h.repository.state.profiles[other.profileId] = Profile()
      ..profileId = other.profileId
      ..endpointId = other.endpointId
      ..normalizedHost = other.host
      ..username = other.username;
    await show(tester);
    await toggle(tester, id);
    await click(tester, 'Удалить карточку');
    expect(find.byType(Dialog), findsOneWidget);
    await show(tester, target: other);
    expect(find.byType(Dialog), findsNothing);
    expect(h.repository.state.softwareCards, contains(id));
    expect(card(id), findsNothing);
    expect(find.text('Карточек ПО нет'), findsOneWidget);
    await show(tester);
    expect(details(id), findsOneWidget);
    expect(action(id, 'Изменить карточку'), findsNothing);
  });

  testSoftwareWidgets(
    'refresh preserves remaining ids and filter resets disclosure',
    (tester) async {
      final id = await seed(tester);
      await show(tester);
      await toggle(tester, id);
      await tester.runAsync(
        () => owner.save(
          h.actors.ui,
          profile,
          SoftwareCardInput(
            name: 'New name',
            version: '2',
            service: 'new-service',
            dataPaths: [],
            configPaths: [],
          ),
          softwareId: id,
          expectedRevision: 1,
          mutationId: h.newId(),
        ),
      );
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: cardPanel(id), matching: find.text('New name')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: cardPanel(id), matching: find.text('new-service')),
        findsOneWidget,
      );
      final newId = await seed(tester, name: 'New card');
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
      expect(action(id, 'Изменить карточку'), findsOneWidget);
      expect(action(newId, 'Изменить карточку'), findsNothing);
      final search = find.descendant(
        of: find.byType(DeckSearch),
        matching: find.byType(TextField),
      );
      await tester.enterText(search, 'New');
      await tester.pumpAndSettle();
      expect(find.text('Изменить карточку'), findsNothing);
      await toggle(tester, id);
      await tester.enterText(search, 'absent');
      await tester.pumpAndSettle();
      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      expect(find.text('Изменить карточку'), findsNothing);
      await toggle(tester, id);
      await deleteSelected(tester);
      expect(card(id), findsNothing);
      expect(action(newId, 'Изменить карточку'), findsNothing);
    },
  );

  testSoftwareWidgets(
    'loading and failed reads never claim an empty inventory; refresh recovers',
    (tester) async {
      h.failure = const OperationFailure(FailureCode.storageUnavailable);
      await show(tester, settle: false);
      expect(find.text('Получаем данные'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        await tester.pump();
        await tester.runAsync(() => featureTurns());
      }
      await tester.pumpAndSettle();
      expect(
        find.text('Не удалось прочитать или сохранить локальные данные.'),
        findsOneWidget,
      );
      expect(find.text('Карточек ПО нет'), findsNothing);
      h.failure = null;
      await click(tester, 'Обновить список');
      expect(find.text('Карточек ПО нет'), findsOneWidget);
    },
  );
  testSoftwareWidgets(
    'conflict keeps draft and requires explicit reread before saving',
    (tester) async {
      final id = await seed(tester);
      await show(tester);
      await toggle(tester, id);
      await click(tester, 'Изменить карточку');
      await tester.enterText(
        find.byKey(const ValueKey('software-name')),
        'Local draft',
      );
      await tester.runAsync(
        () => owner.save(
          h.actors.ui,
          profile,
          SoftwareCardInput(
            name: 'Concurrent edit',
            version: null,
            service: null,
            dataPaths: [],
            configPaths: [],
          ),
          softwareId: id,
          expectedRevision: 1,
          mutationId: h.newId(),
        ),
      );
      await tester.runAsync(() => featureTurns());
      await tester.pumpAndSettle();
      await click(tester, 'Сохранить карточку');
      expect(
        tester
            .widget<DeckTextField>(find.byKey(const ValueKey('software-name')))
            .controller!
            .text,
        'Local draft',
      );
      expect(
        tester
            .widget<DeckButton>(
              find.widgetWithText(DeckButton, 'Сохранить карточку'),
            )
            .onPressed,
        isNull,
      );
      expect(h.repository.state.softwareCards[id]!.name, 'Concurrent edit');
      await click(tester, 'Перечитать карточку');
      expect(
        tester
            .widget<DeckTextField>(find.byKey(const ValueKey('software-name')))
            .controller!
            .text,
        'Concurrent edit',
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-name')),
        'Reviewed edit',
      );
      await click(tester, 'Сохранить карточку');
      expect(h.repository.state.softwareCards[id]!.revision, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testSoftwareWidgets(
    'failed local save retains draft and retry has one effect',
    (tester) async {
      await show(tester);
      await click(tester, 'Добавить ПО');
      await tester.enterText(
        find.byKey(const ValueKey('software-name')),
        'Redis',
      );
      h.repository.failCommit = true;
      await click(tester, 'Сохранить карточку');
      expect(
        find.text('Не удалось прочитать или сохранить локальные данные.'),
        findsOneWidget,
      );
      expect(h.repository.state.softwareCards, isEmpty);
      expect(
        tester
            .widget<DeckTextField>(find.byKey(const ValueKey('software-name')))
            .controller!
            .text,
        'Redis',
      );
      await click(tester, 'Сохранить карточку');
      expect(h.repository.state.softwareCards.length, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testSoftwareWidgets(
    'filter searches only displayed page and pagination reaches remaining card',
    (tester) async {
      final ids = <String>[];
      for (var i = 0; i < 26; i++) {
        ids.add(await seed(tester, name: 'Seed$i'));
      }
      await show(tester);
      await toggle(tester, ids.first);
      await click(tester, 'Далее');
      expect(action(ids.last, 'Изменить карточку'), findsNothing);
      await toggle(tester, ids.last);
      await click(tester, 'Назад');
      expect(action(ids.first, 'Изменить карточку'), findsNothing);
      await tester.enterText(
        find.descendant(
          of: find.byType(DeckSearch),
          matching: find.byType(TextField),
        ),
        'Seed25',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ничего не найдено'), findsOneWidget);
      expect(find.textContaining('по запросу «Seed25»'), findsOneWidget);
      await click(tester, 'Сбросить поиск');
      expect(find.text('Seed0'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(DeckSearch),
          matching: find.byType(TextField),
        ),
        'Seed25',
      );
      await tester.pumpAndSettle();
      await click(tester, 'Далее');
      expect(
        find.descendant(of: card(ids.last), matching: find.text('Seed25')),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testSoftwareWidgets(
    'old-target card disables console and editing while local delete stays available',
    (tester) async {
      final id = await seed(tester);
      await tester.runAsync(
        () => h.repository.write(
          (r) => r.putProfile(
            r.profile(profile)!
              ..profileRevision = 2
              ..connectionRevision = 2
              ..endpointId = '1' * 64
              ..normalizedHost = 'changed.invalid',
          ),
        ),
      );
      final old = h.profile;
      final target = ProfileView(
        profileId: old.profileId,
        revision: 2,
        connectionRevision: 2,
        displayName: old.displayName,
        host: 'changed.invalid',
        port: 22,
        username: old.username,
        authKind: old.authKind,
        hasCredential: true,
        endpointId: '1' * 64,
      );
      await show(
        tester,
        target: target,
        console: () => fail('Old target must not open current console'),
      );
      expect(find.text('Другой хост профиля'), findsOneWidget);
      expect(action(id, 'Изменить карточку'), findsNothing);
      await toggle(tester, id);
      expect(
        tester
            .widget<DeckButton>(find.byKey(ValueKey('software-console-$id')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<DeckButton>(
              find.widgetWithText(DeckButton, 'Изменить карточку'),
            )
            .onPressed,
        isNull,
      );
      await deleteSelected(tester);
      expect(h.repository.state.softwareCards, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testSoftwareWidgets(
    'note shows reported outcome and remains readable after card deletion',
    (tester) async {
      final id = await seed(tester);
      await show(tester);
      await toggle(tester, id);
      await click(tester, 'История карточки');
      await click(tester, 'Написать сообщение');
      await tester.enterText(
        find.byKey(const ValueKey('software-note-summary')),
        'Изменён конфиг Redis',
      );
      await click(tester, 'Добавить сообщение');
      final noteId = h.repository.state.softwareEvents.values
          .singleWhere((e) => e.kind == 'note')
          .eventId;
      expect(eventText(noteId, ' · Сообщённый исход: unknown'), findsOneWidget);
      await toggleEvent(tester, noteId);
      expect(
        h.repository.state.softwareEvents.values
            .singleWhere((e) => e.kind == 'note')
            .softwareId,
        id,
      );
      expect(find.text('Сообщённый исход'), findsOneWidget);
      expect(find.text('unknown'), findsOneWidget);
      expect(find.text('Пользователь'), findsWidgets);
      await click(tester, 'К списку ПО');
      await deleteSelected(tester);
      await click(tester, 'История');
      expect(
        eventValue(tester, noteId, 'Сообщение').value,
        'Изменён конфиг Redis',
      );
      expect(find.text('История: Redis'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testSoftwareWidgets(
    'form validates, saves five fields and deletes only local card',
    (tester) async {
      await show(tester);
      expect(find.text('Карточек ПО нет'), findsOneWidget);
      await click(tester, 'Добавить ПО');
      await click(tester, 'Сохранить карточку');
      expect(find.textContaining('Некорректное'), findsWidgets);
      await tester.enterText(
        find.byKey(const ValueKey('software-name')),
        'Redis',
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-version')),
        'test-version',
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-service')),
        'redis-server',
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-dataPaths')),
        '/var/lib/redis',
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-configPaths')),
        '/etc/redis/redis.conf',
      );
      await click(tester, 'Сохранить карточку');
      expect(h.repository.state.softwareCards.values.single.configPaths, [
        '/etc/redis/redis.conf',
      ]);
      expect(find.text('test-version'), findsOneWidget);
      await toggle(
        tester,
        h.repository.state.softwareCards.values.single.softwareId,
      );
      await click(tester, 'Удалить карточку');
      expect(find.text('Удалить карточку «Redis»?'), findsOneWidget);
      expect(find.textContaining('Сервер: Synthetic.'), findsOneWidget);
      await click(tester, 'Отмена', dialog: true);
      expect(h.repository.state.softwareCards, isNotEmpty);
      await deleteSelected(tester);
      expect(h.repository.state.softwareCards, isEmpty);
      expect(h.repository.state.softwareEvents.length, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testSoftwareWidgets(
    'inline card, report and analysis drafts block automatic restart',
    (tester) async {
      final activity = UpdateActivity();
      addTearDown(activity.dispose);
      final id = await seed(tester);
      await show(tester, updateActivity: activity);
      expect(activity.blocker, isNull);
      await click(tester, 'Добавить ПО');
      expect(activity.blocker, UpdateBlocker.dialog);
      await click(tester, 'Отмена');
      expect(activity.blocker, isNull);
      await toggle(tester, id);
      await click(tester, 'История карточки');
      await click(tester, 'Написать сообщение');
      expect(activity.blocker, UpdateBlocker.dialog);
      await click(tester, 'Отменить сообщение');
      expect(activity.blocker, isNull);
      await click(tester, 'К списку ПО');
      await click(tester, 'Подготовить задание для ИИ');
      expect(activity.blocker, UpdateBlocker.dialog);
      await tester.pumpWidget(const SizedBox());
      expect(activity.blocker, isNull);
    },
  );
  testSoftwareWidgets(
    'empty mobile inventory opens an AI draft without executing commands',
    (tester) async {
      final copied = <String>[];
      await show(
        tester,
        mobile: true,
        copyText: (value) async {
          copied.add(value);
        },
      );
      expect(find.text('Карточек ПО нет'), findsOneWidget);
      await click(tester, 'Подготовить задание для ИИ');
      expect(find.textContaining('ИИ-клиент с доступом MCP'), findsOneWidget);
      expect(copied, isEmpty);
    },
  );
  testSoftwareWidgets('analysis is copied explicitly and invokes no shell', (
    tester,
  ) async {
    final copied = <String>[];
    var console = 0;
    await show(
      tester,
      copyText: (value) async {
        copied.add(value);
      },
      console: () => console++,
    );
    expect(copied, isEmpty);
    await click(tester, 'Подготовить задание для ИИ');
    await tester.enterText(
      find.byKey(const ValueKey('software-analysis-request')),
      'Redis',
    );
    expect(copied, isEmpty);
    await click(tester, 'Копировать задание');
    expect(copied.single, contains(profile));
    expect(copied.single, contains('Redis'));
    expect(console, 0);
    expect(h.repository.state.softwareCards, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
  testSoftwareWidgets(
    'update instructions are literal and both copy tasks have no command or write effects',
    (tester) async {
      const text = '  vendor releases\r\ncheck version 😀  ';
      final id = await seed(
        tester,
        input: SoftwareCardInput(
          name: 'Redis',
          version: '1.0',
          service: null,
          dataPaths: [],
          configPaths: [],
          updateInstructions: text,
        ),
      );
      final copied = <String>[];
      await show(tester, copyText: (s) async => copied.add(s));
      final count = h.repository.state.softwareEvents.length;
      await click(tester, 'Скопировать задание проверки обновлений ОС');
      expect(copied.single, contains('ОС и системных пакетов'));
      await toggle(tester, id);
      expect(find.text(text), findsOneWidget);
      await click(tester, 'Скопировать задание проверки обновления');
      expect(copied.last, contains(text));
      expect(copied.last, contains(id));
      expect(copied.last, contains('только проверить'));
      expect(copied.last, contains('updates.report'));
      expect(copied.last, contains('commands.execute'));
      expect(copied.last, contains('UNKNOWN_RESULT'));
      expect(h.repository.state.softwareEvents.length, count);
      expect(h.repository.state.softwareCards[id]!.version, '1.0');
      await click(tester, 'Изменить карточку');
      expect(
        tester
            .widget<DeckTextField>(
              find.byKey(const ValueKey('software-updateInstructions')),
            )
            .controller!
            .text,
        text,
      );
      await tester.enterText(
        find.byKey(const ValueKey('software-updateInstructions')),
        'new\nsource',
      );
      await click(tester, 'Сохранить карточку');
      expect(
        h.repository.state.softwareCards[id]!.updateInstructions,
        'new\nsource',
      );
    },
  );
  testSoftwareWidgets(
    'clipboard failure permits explicit retry without changing inventory',
    (tester) async {
      var attempts = 0;
      await show(
        tester,
        copyText: (_) async {
          if (++attempts == 1) throw StateError('clipboard');
        },
      );
      await click(tester, 'Скопировать задание проверки обновлений ОС');
      expect(attempts, 1);
      expect(h.repository.state.softwareEvents, isEmpty);
      await click(tester, 'Скопировать задание проверки обновлений ОС');
      expect(attempts, 2);
      expect(h.repository.state.softwareCards, isEmpty);
    },
  );
  testSoftwareWidgets(
    'closing details during pending preparation cancels clipboard delivery',
    (tester) async {
      final id = await seed(tester);
      final copied = <String>[];
      await show(tester, copyText: (s) async => copied.add(s));
      await toggle(tester, id);
      final blocked = Completer<void>();
      h.authorizationWait = blocked.future;
      try {
        tester
            .widget<DeckButton>(
              action(id, 'Скопировать задание проверки обновления'),
            )
            .onPressed!();
        await tester.pump();
        expect(
          tester
              .widget<DeckButton>(
                action(id, 'Скопировать задание проверки обновления'),
              )
              .onPressed,
          isNull,
        );
        tester
            .widget<DeckButton>(
              find.widgetWithText(DeckButton, 'Закрыть подробности'),
            )
            .onPressed!();
        await tester.pump();
      } finally {
        h.authorizationWait = null;
        blocked.complete();
        await tester.runAsync(() => featureTurns());
        await tester.pumpAndSettle();
      }
      expect(copied, isEmpty);
    },
  );
  for (final change in [
    'profile',
    'connectionRevision',
    'owner',
    'revision',
    'delete',
    'selection',
    'dispose',
  ]) {
    testSoftwareWidgets(
      'pending update copy is cancelled by $change without clipboard or domain writes',
      (tester) async {
        final id = await seed(tester),
            otherId = await seed(tester, name: 'Other');
        final copied = <String>[];
        await show(tester, copyText: (text) async => copied.add(text));
        await toggle(tester, id);
        final blocked = Completer<void>();
        SoftwareOwner? retired;
        final writes = h.repository.committedWrites;
        final events = h.repository.state.softwareEvents.length;
        h.authorizationWait = blocked.future;
        try {
          tester
              .widget<DeckButton>(
                action(id, 'Скопировать задание проверки обновления'),
              )
              .onPressed!();
          await tester.pump();
          switch (change) {
            case 'profile':
            case 'connectionRevision':
              final p = h.profile;
              await show(
                tester,
                settle: false,
                copyText: (text) async => copied.add(text),
                target: ProfileView(
                  profileId: change == 'profile' ? featureId(2) : p.profileId,
                  revision: p.revision,
                  connectionRevision: p.connectionRevision + 1,
                  displayName: p.displayName,
                  host: p.host,
                  port: p.port,
                  username: p.username,
                  authKind: p.authKind,
                  hasCredential: p.hasCredential,
                  endpointId: p.endpointId,
                ),
              );
            case 'owner':
              retired = owner;
              owner = SoftwareOwner(
                gate: h.gate,
                repository: h.repository,
                receipts: ReceiptBook(h.signer, h.clock.now),
                newId: h.newId,
                utcNow: h.clock.now,
              );
              await show(
                tester,
                settle: false,
                copyText: (text) async => copied.add(text),
              );
            case 'revision':
              h.repository.state.softwareCards[id]!.revision++;
            case 'delete':
              h.repository.state.softwareCards.remove(id);
            case 'selection':
              final table = tester.widget<DeckCollection<SoftwareCardView>>(
                find.byType(DeckCollection<SoftwareCardView>),
              );
              final other = table.rows.singleWhere(
                (row) => row.softwareId == otherId,
              );
              table.actions!(other).whereType<DeckButton>().first.onPressed!();
              await tester.pump();
            case 'dispose':
              await tester.pumpWidget(const SizedBox());
          }
        } finally {
          h.authorizationWait = null;
          blocked.complete();
          await tester.runAsync(() => featureTurns());
          await tester.pumpAndSettle();
          if (retired != null) await tester.runAsync(retired.dispose);
        }
        expect(copied, isEmpty);
        expect(h.repository.committedWrites, writes);
        expect(h.repository.state.softwareEvents.length, events);
      },
    );
  }
}
