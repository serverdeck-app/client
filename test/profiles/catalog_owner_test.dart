import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/profile_harness.dart';

void main() {
  late ProfileHarness h;
  late CatalogOwner owner;
  late String id;
  setUp(() async {
    h = ProfileHarness();
    owner = CatalogOwner(h.owner);
    addTearDown(h.dispose);
    addTearDown(owner.dispose);
    id = (await h.create()).value!.entityId;
  });

  Future<CatalogSnapshot> read() => owner.readCatalog(h.actors.ui);
  Future<OperationResult<MutationValue>> commit(
    CatalogChange change, {
    CatalogSnapshot? from,
  }) async => owner.changeCatalog(
    h.actors.ui,
    (from ?? await read()).request(),
    change,
  );
  Future<String> save(CatalogChange change) async =>
      (await commit(change)).value!.entityId;

  test(
    'one thousand assignments update the catalog once and keep SSH revisions',
    () async {
      final group = await save(const SaveGroup(name: 'web'));
      final tag = await save(const SaveTag(name: 'prod'));
      final db = h.repository;
      for (var n = 0; n < 999; n++) {
        final pid = fixtureId(5000 + n);
        db.state.profiles[pid] = Profile()
          ..profileId = pid
          ..connectionRevision = 5;
      }
      final before = await read();
      final generation = db.state.syncState.syncGeneration;
      final version = db.state.settings.dataRevision;
      final command = AssignProfiles(
        profileIds: before.profileRevisions.keys,
        groupId: group,
        replaceGroup: true,
        add: {tag},
      );
      await save(command);
      await save(command);
      final after = await read();
      expect(after.catalog.members.length, 1000);
      expect(
        after.catalog.members.values.every(
          (m) => m.groupId == group && m.tagIds.contains(tag),
        ),
        isTrue,
      );
      expect(after.catalogRevision, before.catalogRevision + 1);
      expect(after.profilesListRevision, before.profilesListRevision);
      expect(db.state.syncState.syncGeneration, generation + 1);
      expect(db.state.settings.dataRevision, version + 1);
      expect(
        db.state.profiles.values.where((p) => p.connectionRevision == 5).length,
        999,
      );
      expect(h.connections.closeCalls, 0);
    },
  );

  test(
    'tag or group edits leave connections alone and advance dirty once',
    () async {
      final root = await save(const SaveGroup(name: 'VPS'));
      final child = await save(SaveGroup(name: 'db', parentId: root));
      final tag = await save(const SaveTag(name: 'prod'));
      final before = await read();
      final assignment = AssignProfiles(
        profileIds: [id],
        replaceGroup: true,
        groupId: child,
        add: {tag},
      );
      final generation = h.repository.state.syncState.syncGeneration;
      await save(assignment);
      final now = await read();
      expect(now.catalog.members[id]!.tagIds, {tag});
      expect(now.catalog.groupPath(child), 'VPS / db');
      expect(now.catalogRevision, before.catalogRevision + 1);
      expect(now.profilesListRevision, before.profilesListRevision);
      expect(now.profileRevisions, before.profileRevisions);
      await save(assignment);
      expect(h.repository.state.syncState.syncGeneration, generation + 1);
      expect(h.connections.closeCalls, 0);
      expect((await commit(RemoveGroup(root, confirmed: true))).ok, isFalse);
      expect((await commit(RemoveTag(tag, confirmed: false))).ok, isFalse);
      await save(RemoveGroup(child, confirmed: true));
      expect((await read()).catalog.members[id]!.groupId, isNull);
      await save(RemoveTag(tag, confirmed: true));
      expect((await read()).catalog.members, isEmpty);
    },
  );

  test(
    'moving a branch preserves IDs and rejects cycles and collisions',
    () async {
      final root = await save(const SaveGroup(name: 'Root'));
      final child = await save(SaveGroup(name: 'Db', parentId: root));
      final next = await save(const SaveGroup(name: 'New'));
      expect(
        (await commit(SaveGroup(name: 'Root', id: root, parentId: child))).ok,
        isFalse,
      );
      expect((await commit(const SaveGroup(name: 'root'))).ok, isFalse);
      await save(SaveGroup(name: 'data', id: child, parentId: next));
      expect((await read()).catalog.groupPath(child), 'New / data');
    },
  );

  test(
    'concurrent changes reject the old plan and prevent partial assignment',
    () async {
      final group = await save(const SaveGroup(name: 'Hosts'));
      final plan = await read();
      await save(const SaveTag(name: 'a'));
      final assign = AssignProfiles(
        profileIds: [id],
        replaceGroup: true,
        groupId: group,
      );
      expect(
        (await commit(assign, from: plan)).error?.code,
        FailureCode.conflict,
      );
      expect(
        (await commit(
          AssignProfiles(
            profileIds: [id, fixtureId(88)],
            replaceGroup: true,
            groupId: group,
          ),
        )).ok,
        isFalse,
      );
      expect((await read()).catalog.members, isEmpty);
      final before = await read();
      h.repository.state.syncState.identityGeneration++;
      expect((await commit(assign, from: before)).ok, isFalse);
      final request = (await read()).request();
      h.repository.beforeWrite = () async {
        request.cancel();
      };
      expect(
        (await owner.changeCatalog(h.actors.ui, request, assign)).ok,
        isFalse,
      );
      expect((await read()).catalog.members, isEmpty);
    },
  );

  test(
    'profile edit via MCP invalidates preview, UI deletion cascades once',
    () async {
      final tag = await save(const SaveTag(name: 'staging'));
      await save(AssignProfiles(profileIds: [id], add: {tag}));
      final selected = await read();
      final db = h.repository;
      final description = selected.catalog.payload;
      final dataRevision = db.state.settings.dataRevision;
      final beforeGeneration = db.state.syncState.syncGeneration;
      final dynamic profiles = h.owner;
      expect(
        () => profiles.deleteProfile(
          h.mcp,
          id,
          expectedRevision: 1,
          confirmed: true,
        ),
        throwsA(isA<TypeError>()),
      );
      final intact = await read();
      expect(intact.catalog.payload, description);
      expect(intact.catalogRevision, selected.catalogRevision);
      expect(intact.profilesListRevision, selected.profilesListRevision);
      expect(db.state.settings.dataRevision, dataRevision);
      expect(db.state.syncState.syncGeneration, beforeGeneration);
      final changed = await h.owner.updateProfile(
        h.mcp,
        id,
        const ProfilePatch(displayName: 'renamed'),
        expectedRevision: 1,
        mutationId: 'rename',
      );
      expect(changed.ok, isTrue);
      expect(
        (await commit(RemoveTag(tag, confirmed: true), from: selected)).ok,
        isFalse,
      );
      expect((await read()).catalog.members[id]!.tagIds, {tag});
      final generation = h.repository.state.syncState.syncGeneration;
      final removed = await h.owner.deleteProfile(
        h.actors.ui,
        id,
        expectedRevision: 2,
        confirmed: true,
      );
      expect(removed.ok, isTrue);
      expect((await read()).catalog.members, isEmpty);
      expect(h.repository.state.syncState.syncGeneration, generation + 1);
    },
  );
}
