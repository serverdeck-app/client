import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/receipt_book.dart';
import 'package:serverdeck/files/sftp_port.dart';
import 'package:serverdeck/software/software_models.dart';
import 'package:serverdeck/software/software_owner.dart';
import 'package:serverdeck/software/software_view.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import '../fixtures/feature_harness.dart' show featureId, featureTurns;
import 'software_view_test.dart' show SoftwareWidgetHarness;

ProfileView _profile(String host) => ProfileView(
  profileId: featureId(1),
  revision: 1,
  connectionRevision: 1,
  displayName: 'Server',
  host: host,
  port: 22,
  username: 'root',
  authKind: AuthKind.password,
  hasCredential: true,
  endpointId: '0' * 64,
);

SoftwareCardRecord _record(int id, {String host = 'server.invalid'}) =>
    SoftwareCardRecord()
      ..softwareId = featureId(id)
      ..profileId = featureId(1)
      ..host = host
      ..endpointId = '0' * 64
      ..username = 'root'
      ..name = 'Service $id'
      ..createdAt = id
      ..configPaths = ['/etc/config', '/opt/config', '/a/../b'];

void main() {
  test('address normalization accepts DNS and IPv6 spellings only for the same target', () {
    for (final (host, canonical) in [
      ('EXAMPLE.COM.', 'example.com'),
      ('[2001:0DB8:0000:0000:0:0:0:0001]', '2001:db8::1'),
    ]) {
      final card = SoftwareCardView(
        _record(2, host: canonical),
        currentTarget: true,
      );
      final link = ConfigLink(card, '/etc/config');
      expect(link.matches(_profile(host), card), isTrue);
      expect(link.matches(_profile(canonical), card), isTrue);
      expect(link.matches(_profile('elsewhere.invalid'), card), isFalse);
    }
  });

  test('binding requires the original card, revision, exact path and user', () {
    final profile = _profile('server.invalid');
    final original = SoftwareCardView(_record(2), currentTarget: true);
    final link = ConfigLink(original, '/opt/config');
    expect(link.matches(profile, original), isTrue);
    expect(link.matches(profile, null), isFalse);
    expect(
      link.matches(profile, SoftwareCardView(_record(2), currentTarget: false)),
      isFalse,
    );
    for (final changed in [
      _record(3),
      _record(2)..revision = 2,
      _record(2)..profileId = featureId(7),
      _record(2)..endpointId = '1' * 64,
      _record(2)..username = 'Root',
      _record(2)..host = 'other.invalid',
      _record(2)..port = 2222,
      _record(2)..configPaths = ['/etc/config', '/opt/Config'],
    ]) {
      final latest = SoftwareCardView(changed, currentTarget: true);
      expect(link.matches(profile, latest), isFalse);
      expect(ConfigLink(latest, link.path).matches(profile, original), isFalse);
    }
    for (final path in ['/a/../b', '/etc/CONFIG', '/config']) {
      expect(ConfigLink(original, path).matches(profile, original), isFalse);
    }
  });

  late SoftwareWidgetHarness h;
  late SoftwareOwner owner;
  late List<ConfigLink> opened;
  String? sessionId;
  setUp(() {
    h = SoftwareWidgetHarness();
    owner = SoftwareOwner(
      gate: h.gate,
      repository: h.repository,
      receipts: ReceiptBook(h.signer, h.clock.now),
      newId: h.newId,
      utcNow: h.clock.now,
    );
    opened = [];
    sessionId = featureId(20);
  });
  tearDown(() async {
    await owner.dispose();
    await h.dispose();
  });

  String addCard(int id) {
    final card = _record(id);
    h.repository.state.softwareCards[card.softwareId] = card;
    return card.softwareId;
  }

  Future<void> show(
    WidgetTester tester, {
    required bool mobile,
    String? initial,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SoftwareView(
              owner: owner,
              actor: h.actors.ui,
              profile: h.profile,
              newId: h.newId,
              initialSoftwareId: initial,
              onConfig: (
                current: () => (
                  profileRevision: h.profile.revision,
                  sessionId: sessionId,
                  filesGeneration: 1,
                ),
                open: opened.add,
              ),
              mobilePage: mobile ? (body, page, back, footer) => body : null,
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() => featureTurns());
    await tester.pumpAndSettle();
  }

  DeckButton button(WidgetTester tester, String id, int index) => tester
      .widget<DeckButton>(find.byKey(ValueKey(('software-config', id, index))));

  for (final mobile in [false, true]) {
    final platform = mobile ? 'mobile' : 'desktop';
    testWidgets(
      '$platform selects the requested config, guards repeated taps and invalid names',
      (tester) async {
        final id = addCard(2);
        await show(tester, mobile: mobile);
        if (mobile) {
          await tester.tap(find.byKey(ValueKey('deck-row-$id')));
        } else {
          final table = tester.widget<DeckCollection<SoftwareCardView>>(
            find.byType(DeckCollection<SoftwareCardView>),
          );
          table.actions!(table.rows.single)
              .whereType<DeckButton>()
              .first
              .onPressed!();
        }
        await tester.pumpAndSettle();
        expect(button(tester, id, 0).onPressed, isNotNull);
        expect(button(tester, id, 2).onPressed, isNull);
        expect(find.text('Путь не поддерживается в «Файлах»'), findsOneWidget);
        final open = button(tester, id, 1).onPressed!;
        final gate = Completer<void>();
        h.authorizationWait = gate.future;
        final pending = Future<void>.sync(open);
        await open();
        expect(opened, isEmpty);
        gate.complete();
        await tester.pumpAndSettle();
        await pending;
        expect(opened.single.path, '/opt/config');
        expect(opened.single.card.softwareId, id);
        expect(opened.single.card.revision, 1);
      },
    );

    testWidgets(
      '$platform restores a card outside the current page, then returns to the list',
      (tester) async {
        for (var i = 2; i < 27; i++) {
          addCard(i);
        }
        final target = addCard(27);
        await show(tester, mobile: mobile, initial: target);
        expect(
          find.byKey(ValueKey('software-details-$target')),
          findsOneWidget,
        );
        await button(tester, target, 0).onPressed!();
        await tester.pumpAndSettle();
        expect(opened.single.path, '/etc/config');
        final close = find.text('Закрыть подробности');
        await tester.ensureVisible(close);
        await tester.tap(close);
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('software-details-$target')), findsNothing);
        expect(find.byKey(ValueKey('deck-row-$target')), findsNothing);
        expect(
          find.byKey(ValueKey('deck-row-' + featureId(2))),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('a deleted return card quietly falls back to the current list', (
    tester,
  ) async {
    final id = addCard(2);
    await show(tester, mobile: true, initial: featureId(3));
    expect(find.byKey(ValueKey('deck-row-$id')), findsOneWidget);
    expect(find.text('Открыть'), findsNothing);
    expect(find.textContaining('Карточка ПО уже удалена'), findsNothing);
  });
  testWidgets(
    'a different account cannot use a link even when endpointId still matches',
    (tester) async {
      final id = addCard(2);
      h.repository.state.softwareCards[id]!.username = 'Root';
      await show(tester, mobile: true, initial: id);
      expect(button(tester, id, 0).onPressed, isNull);
      expect(find.textContaining('не совпадает с профилем'), findsWidgets);
      expect(opened, isEmpty);
    },
  );
  testWidgets(
    'a config action cannot adopt a session that appeared during authorization',
    (tester) async {
      final id = addCard(2);
      sessionId = null;
      await show(tester, mobile: true, initial: id);
      final gate = Completer<void>();
      h.authorizationWait = gate.future;
      final pending = Future<void>.sync(button(tester, id, 0).onPressed!);
      sessionId = featureId(21);
      gate.complete();
      await pending;
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(
        find.text('Данные или подтверждение уже изменились.'),
        findsOneWidget,
      );
      await button(tester, id, 0).onPressed!();
      expect(opened.single.path, '/etc/config');
    },
  );
  testWidgets(
    'a changed revision at click time aborts navigation before dispatch',
    (tester) async {
      final id = addCard(2);
      await show(tester, mobile: false, initial: id);
      h.repository.state.softwareCards[id]!.revision++;
      await button(tester, id, 0).onPressed!();
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(
        find.text('Данные или подтверждение уже изменились.'),
        findsOneWidget,
      );
    },
  );
  testWidgets(
    'a late callback cannot navigate after closing and reopening the same card',
    (tester) async {
      final id = addCard(2);
      await show(tester, mobile: false);
      final table = tester.widget<DeckCollection<SoftwareCardView>>(
        find.byType(DeckCollection<SoftwareCardView>),
      );
      final toggle = table.actions!(table.rows.single)
          .whereType<DeckButton>()
          .first
          .onPressed!;
      await toggle();
      await tester.pumpAndSettle();
      final open = button(tester, id, 0).onPressed!;
      final gate = Completer<void>();
      h.authorizationWait = gate.future;
      final pending = Future<void>.sync(open);
      await toggle();
      await toggle();
      gate.complete();
      await tester.pumpAndSettle();
      await pending;
      await open();
      expect(opened, isEmpty);
      expect(button(tester, id, 0).onPressed, isNotNull);
    },
  );
  testWidgets('a return id from another profile never exposes its details', (
    tester,
  ) async {
    final current = addCard(2);
    final foreign = addCard(3);
    final profileId = featureId(4);
    h.repository.state.profiles[profileId] = Profile()..profileId = profileId;
    h.repository.state.softwareCards[foreign]!.profileId = profileId;
    await show(tester, mobile: false, initial: foreign);
    expect(find.byKey(ValueKey('deck-row-$current')), findsOneWidget);
    expect(find.byKey(ValueKey('software-details-$foreign')), findsNothing);
    expect(find.text('Открыть'), findsNothing);
  });
}
