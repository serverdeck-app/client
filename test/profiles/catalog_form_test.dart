import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_form.dart';
import 'package:serverdeck/theme/brand_theme.dart';

import '../fixtures/feature_harness.dart';

void main() {
  testWidgets(
    'creation inherits fields and preserves explicitly typed 22 when group changes',
    (tester) async {
      final h = FeatureHarness();
      addTearDown(() async {
        var closed = false;
        final closing = h.dispose().whenComplete(() => closed = true);
        for (var i = 0; i < 20 && !closed; i++) {
          await tester.pump();
        }
        expect(closed, isTrue);
        await closing;
      });
      final owner = h.operations.catalog;
      final actor = h.actors.ui;
      Future<String> save(CatalogChange change) async =>
          (await owner.changeCatalog(
            actor,
            (await owner.readCatalog(actor)).request(),
            change,
          )).value!.entityId;
      final root = await save(
        const SaveGroup(name: 'project', username: 'deploy', port: 2222),
      );
      final child = await save(
        SaveGroup(name: 'web', parentId: root, port: 2200),
      );
      final tag = await save(const SaveTag(name: 'prod'));
      final c = ProfileController(
        operations: h.operations,
        catalogOperations: owner,
        actor: actor,
        newId: h.newId,
        poll: false,
      );
      addTearDown(c.dispose);
      await c.refresh();
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<ProfileSaveOutcome>(
                context: context,
                builder: (_) =>
                    ProfileForm(controller: c, pickKey: () async => null),
              ),
              child: const Text('new'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('new'));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('placement-group')));
      await tap(find.text('project / web').last);
      final fields = find.byType(TextField);
      String field(int index) =>
          tester.widget<TextField>(fields.at(index)).controller!.text;
      expect(field(2), '2200');
      expect(field(3), 'deploy');
      await tester.enterText(fields.at(2), '22');
      await tap(find.byKey(const ValueKey('placement-group')));
      await tap(find.text('project').last);
      expect(field(2), '22');
      await tap(find.text('Вернуть предложенные значения'));
      expect(field(2), '2222');
      await tap(find.byKey(const ValueKey('placement-group')));
      await tap(find.text('project / web').last);
      await tap(find.byKey(ValueKey('placement-tag-$tag')));
      await tester.enterText(fields.at(0), 'test');
      await tester.enterText(fields.at(1), 'server.test');
      await tester.enterText(fields.at(4), 'synthetic-only');
      await tap(find.text('Сохранить'));
      final profile = h.repository.state.profiles.values.single;
      expect(profile.port, 2200);
      expect(profile.username, 'deploy');
      final m = (await owner.readCatalog(actor))
          .catalog
          .members[profile.profileId]!;
      expect(m.groupId, child);
      expect(m.tagIds, {tag});
    },
  );
}
