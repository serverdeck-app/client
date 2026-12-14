import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';
import 'package:serverdeck/operations/operation_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/command_port.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';

void main() {
  late FeatureHarness h;
  late FakeCommands port;
  late OperationOwner owner;
  late String profile, client, id;
  late int reconciled;
  Future<Uint8List> mask(Uint8List bytes, String _) async =>
      Uint8List.fromList(bytes);
  Future<void> init(WidgetTester tester) async {
    reconciled = 0;
    h = FeatureHarness(
      onClientInvalidated: (key) => owner.invalidateClient(key),
    );
    profile = await h.create();
    port = FakeCommands();
    final store = OperationStore(
      repository: h.repository,
      utcNow: h.clock.now,
      newId: h.newId,
      protect: mask,
      unprotect: mask,
    );
    await store.initialize();
    owner = OperationOwner(
      store: store,
      port: port,
      state: h.state,
      actors: h.actors,
      now: h.clock.monotonic,
      schedule: h.clock.schedule,
    );
    client = await issueOperationGrant(h);
    id = await owner.execute(
      h.actors.mcp(clientId: client, grantVersion: 1),
      profileId: profile,
      command: 'private-command',
    );
    await tester.pump();
    port.channels.single.sink(utf8.encode('active'), false);
    port.channels.single.sink(utf8.encode('warning'), true);
  }

  Future<void> cleanUp() async {
    await owner.stopAdmission();
    for (final channel in port.channels) {
      channel.abort();
    }
    await owner.cancelPending();
    await owner.drain();
    await owner.dispose();
    owner.store.dispose();
    await h.dispose();
  }

  Widget app([String? server]) => MaterialApp(
    theme: BrandTheme.dark,
    home: Scaffold(
      body: SingleChildScrollView(
        child: OperationView(
          owner: owner,
          actor: h.actors.ui,
          profileId: server ?? profile,
          serverLabel: 'Fixture server',
          onReconcile: () {
            reconciled++;
          },
          onRevoke: (client, version) async {
            await h.grants.revoke(
              h.actors.ui,
              client,
              confirmed: true,
              expectedVersion: version,
            );
          },
        ),
      ),
    ),
  );
  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(app());
    expect(find.byType(DeckCode), findsNothing);
    expect(find.byType(DeckLogMessage), findsNothing);
    tester.widget<DeckListItem>(find.byType(DeckListItem)).onTap!();
    await tester.pump();
  }

  Future<void> press(WidgetTester tester, String text) async {
    final b = tester.widget<DeckButton>(find.widgetWithText(DeckButton, text));
    expect(b.onPressed, isNotNull);
    b.onPressed!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  void check(String title, Future<void> Function(WidgetTester) body) {
    testWidgets(title, (tester) async {
      await init(tester);
      try {
        await body(tester);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await cleanUp();
      }
    });
  }

  check(
    'explicit local details expose active command, stop keeps proven status',
    (tester) async {
      await open(tester);
      expect(
        tester.widget<DeckCode>(find.byType(DeckCode)).text,
        'private-command',
      );
      expect(
        tester
            .widgetList<DeckLogMessage>(find.byType(DeckLogMessage))
            .map((w) => w.message),
        ['active', 'warning'],
      );
      await press(tester, 'Остановить');
      expect(port.channels.single.stops, 0);
      await press(tester, 'Подтвердить остановку');
      await tester.pump();
      expect(port.channels.single.stops, 1);

      port.channels.single.finish(exit: 0);
      await tester.pump();

      await tester.pump();
      expect(find.byType(DeckCode), findsNothing);
      expect(find.text('Выполнено'), findsWidgets);
      expect(owner.read(h.actors.ui, id).exitCode, 0);
      h.clock.advance(const Duration(minutes: 11));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DeckLogMessage), findsNothing);
      expect(find.text('Вывод недоступен'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  check('unknown opens server history without dispatch', (tester) async {
    port.channels.single.finish();
    await tester.pump();

    await open(tester);
    expect(find.byType(DeckCode), findsNothing);
    await press(tester, 'Сверить');
    expect(reconciled, 1);
    expect(port.channels, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });
  check('an earlier target remains local history without a dispatch shortcut', (
    tester,
  ) async {
    port.channels.single.finish();
    await tester.pump();
    h.repository.state.operations[id]!.targetChanged = true;
    await open(tester);
    expect(find.text('Прежняя цель'), findsOneWidget);
    expect(find.text('Сверить'), findsNothing);
    expect(find.byType(DeckLogMessage), findsNWidgets(2));
    expect(
      () => owner.localDetails(h.actors.ui, featureId(8100), id),
      throwsA(isA<OperationException>()),
    );
  });
  check('a queued command stays hidden and cancellation prevents dispatch', (
    tester,
  ) async {
    port.available = false;
    final queued = await owner.execute(
      h.actors.mcp(clientId: client, grantVersion: 1),
      profileId: profile,
      command: 'queued-private',
    );
    await tester.pumpWidget(app());
    tester.widget<DeckListItem>(find.byKey(ValueKey(queued))).onTap!();
    await tester.pump();
    expect(find.byType(DeckCode), findsNothing);
    await press(tester, 'Остановить');
    await press(tester, 'Подтвердить остановку');
    await tester.pump();
    expect(owner.read(h.actors.ui, queued).state, 'cancelled');
    expect(port.channels, hasLength(1));
  });
  check(
    'failed terminal write retains current target invalidation before retry',
    (tester) async {
      h.repository.failCommit = true;
      port.channels.single.finish(exit: 0);
      await tester.pump();
      expect(h.repository.state.operations[id]!.state, 'running');
      h.repository.state.operations[id]!.targetChanged = true;
      expect(owner.read(h.actors.ui, id).state, 'unknown');
      expect(
        () => owner.read(h.actors.mcp(clientId: client, grantVersion: 1), id),
        throwsA(
          isA<OperationException>().having(
            (e) => e.code,
            'code',
            'OPERATION_NOT_FOUND',
          ),
        ),
      );
      await open(tester);
      expect(find.text('Прежняя цель'), findsOneWidget);
      expect(find.text('Сверить'), findsNothing);
      expect(find.byType(DeckLogMessage), findsNWidgets(2));
    },
  );
  check('revocation stops work, local history survives', (tester) async {
    await open(tester);
    await press(tester, 'Отозвать доступ');
    await press(tester, 'Подтвердить отзыв');
    await tester.pump();
    await tester.pump();
    expect(port.channels.single.stops, 1);
    expect(owner.read(h.actors.ui, id).clientId, client);
    expect(find.text('Отозвать доступ'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  check('switching profiles retires pending confirmation and private detail', (
    tester,
  ) async {
    await open(tester);
    await press(tester, 'Остановить');
    await tester.pumpWidget(app(featureId(8100)));
    await tester.pump();
    expect(find.text('Подтвердить остановку'), findsNothing);
    expect(find.byType(DeckCode), findsNothing);
    expect(port.channels.single.stops, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
