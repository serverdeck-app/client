import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/runtime/update_activity.dart';

import '../fixtures/profile_harness.dart';

void main() {
  test(
    'passive catalog refresh leaves the automatic update revision alone',
    () async {
      final activity = UpdateActivity();
      addTearDown(activity.dispose);
      final h = ProfileHarness(updateActivity: activity);
      addTearDown(h.dispose);
      final owner = CatalogOwner(h.owner);
      addTearDown(owner.dispose);
      final initial = activity.revision;
      for (var i = 0; i < 3; i++) {
        await owner.readCatalog(h.actors.ui);
        expect(activity.revision, initial);
        expect(activity.blocker, isNull);
      }
      final current = await owner.readCatalog(h.actors.ui);
      final result = await owner.changeCatalog(
        h.actors.ui,
        current.request(),
        const SaveTag(name: 'prod'),
      );
      expect(result.ok, isTrue);
      expect(activity.revision, greaterThan(initial));
    },
  );
  test(
    'only the current native UI reads the catalog; stop fences pending work',
    () async {
      final h = ProfileHarness();
      addTearDown(h.dispose);
      final owner = CatalogOwner(h.owner);
      addTearDown(owner.dispose);
      final other = ActorAuthority(h.actors.ownerEpoch);
      Matcher failure(FailureCode code) =>
          throwsA(isA<OperationFailure>().having((e) => e.code, 'code', code));
      await expectLater(
        owner.readCatalog(other.ui),
        failure(FailureCode.authRequired),
      );
      final created = await h.create();
      final view = await owner.readCatalog(h.actors.ui);
      expect(view.profileRevisions.keys, [created.value!.entityId]);
      expect(view.catalog.isEmpty, isTrue);
      final page = await h.owner.listProfiles(h.mcp);
      expect(
        page.value!.items.single.toJson().keys,
        isNot(contains(anyOf('catalog', 'groupId', 'tags', 'syncAutoBlocked'))),
      );
      await owner.stopAdmission();
      await expectLater(
        owner.readCatalog(h.actors.ui),
        failure(FailureCode.shuttingDown),
      );
    },
  );
}
