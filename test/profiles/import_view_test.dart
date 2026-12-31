import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/import_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/runtime/platform_ports.dart';

import '../fixtures/profile_harness.dart';
import 'import_batch_test.dart' show ImportPort;

void main() {
  testWidgets(
    'a fast second source resets defaults and exposes both sources of login fields',
    (tester) async {
      final h = ProfileHarness();
      final port = ImportPort()
        ..setRows('one,host.test,,\ntwo,other.test,2222,deploy');
      final owner = CatalogOwner(h.owner, importPort: port);
      final actor = h.actors.ui;
      final group = await owner.changeCatalog(
        actor,
        (await owner.readCatalog(actor)).request(),
        const SaveGroup(name: 'project', username: 'deploy', port: 2222),
      );
      final wizard = await owner.openImport(actor);
      await wizard.load(CatalogImportSource.csv);
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: ImportView(controller: wizard)),
        ),
      );
      Finder input(String key) => find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(TextField),
      );
      await tester.enterText(input('import-user'), 'manual');
      await tester.enterText(input('import-port'), '2221');
      await tester.pump();
      expect(wizard.rows.first.address, 'manual@host.test:2221');
      await wizard.load(CatalogImportSource.csv);
      await tester.pump();
      for (final key in ['import-user', 'import-port']) {
        expect(tester.widget<TextField>(input(key)).controller!.text, isEmpty);
      }
      expect(wizard.rows.first.address, '…@host.test:22');
      wizard.place(group.value!.entityId, {});
      wizard.selectBatch();
      wizard.confirmation(AuthKind.password);
      await tester.pumpAndSettle();
      expect(find.text('Из источника'), findsNWidgets(2));
      expect(find.text('project'), findsNWidgets(3));
      expect(find.text('deploy@host.test:2222'), findsOneWidget);
      expect(find.text('deploy@other.test:2222'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      wizard.dispose();
      await owner.dispose();
      await h.dispose();
    },
  );
  testWidgets(
    'review addresses before entering a secret and reset input after editing',
    (tester) async {
      final h = ProfileHarness();
      final port = ImportPort()
        ..setRows(
          'web,server.test,,\ntwin,server.test,22,ops\ninvalid,invalid.test,0,ops',
        );
      final owner = CatalogOwner(h.owner, importPort: port);
      final c = await owner.openImport(h.actors.ui);
      addTearDown(() async {
        c.dispose();
        var done = false;
        final future = owner
            .dispose()
            .then((_) => h.dispose())
            .whenComplete(() => done = true);
        for (var i = 0; i < 20 && !done; i++) {
          await tester.pump();
        }
        expect(done, isTrue);
        await future;
      });
      Future<void> tap(String label) async {
        final finder = find.text(label);
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: ImportView(controller: c)),
        ),
      );
      expect(find.text('PuTTY'), findsNothing);
      expect(find.byKey(const ValueKey('import-password')), findsNothing);
      await tap('CSV');
      expect(c.selected, isEmpty);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('import-user')),
          matching: find.byType(TextField),
        ),
        'ops',
      );
      await tester.pumpAndSettle();
      expect(c.rows.map((r) => r.state), [
        RowState.ready,
        RowState.duplicate,
        RowState.invalid,
      ]);
      await tap('Выбрать партию');
      await tap('Продолжить');
      expect(find.text('ops@server.test:22'), findsOneWidget);
      expect(find.textContaining('агент'), findsWidgets);
      c.confirmation(AuthKind.privateKey);
      await tester.pumpAndSettle();
      expect(find.textContaining('OpenSSH Ed25519/RSA'), findsOneWidget);
      expect(find.textContaining('2048'), findsOneWidget);
      expect(find.textContaining('1 МиБ'), findsOneWidget);
      c.confirmation(AuthKind.password);
      await tester.pumpAndSettle();
      h.protector.fail = true;
      await tester.enterText(find.byType(TextField).last, 'synthetic-only');
      await tap('Импортировать');
      expect(
        find.textContaining('системному хранилищу секретов'),
        findsOneWidget,
      );
      expect(find.textContaining('Windows'), findsNothing);
      h.protector.fail = false;
      await tap('Продолжить');
      await tester.enterText(find.byType(TextField).last, 'synthetic-only');
      await tap('Изменить выбор');
      expect(h.repository.state.profiles, isEmpty);
      await tap('Продолжить');
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        isEmpty,
      );
      await tester.enterText(find.byType(TextField).last, 'synthetic-only');
      await tap('Импортировать');
      expect(c.imported.length, 1);
      expect(h.repository.state.profiles.values.single.syncAutoBlocked, isTrue);
      expect(find.textContaining('Добавлено серверов: 1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      c.close();
    },
  );
  test(
    'only one wizard, no confirmation survives method changes or a lost source',
    () async {
      final h = ProfileHarness();
      final owner = CatalogOwner(h.owner, importPort: ImportPort());
      addTearDown(h.dispose);
      addTearDown(owner.dispose);
      final wizard = await owner.openImport(h.actors.ui);
      await expectLater(
        owner.openImport(h.actors.ui),
        throwsA(isA<OperationFailure>()),
      );
      await wizard.load(CatalogImportSource.csv);
      wizard.selectBatch();
      wizard.confirmation(AuthKind.password);
      wizard.editDefaults(username: 'x', port: '22');
      expect(wizard.plan, isNull);
      wizard.confirmation(AuthKind.password);
      await wizard.load(CatalogImportSource.csv);
      expect(wizard.selected, isEmpty);
      expect(wizard.plan, isNull);
      wizard.dispose();
    },
  );
}
