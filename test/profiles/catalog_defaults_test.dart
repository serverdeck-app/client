import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/profile_harness.dart';

void main() {
  late ProfileHarness h;
  late CatalogOwner owner;
  late String root, child, tag;
  Future<CatalogSnapshot> read() => owner.readCatalog(h.actors.ui);
  Future<String> save(CatalogChange change) async => (await owner.changeCatalog(
    h.actors.ui,
    (await read()).request(),
    change,
  )).value!.entityId;
  setUp(() async {
    h = ProfileHarness();
    addTearDown(h.dispose);
    owner = CatalogOwner(h.owner);
    addTearDown(owner.dispose);
    root = await save(
      const SaveGroup(name: 'project', username: 'deploy', port: 2222),
    );
    child = await save(SaveGroup(name: 'web', parentId: root, port: 2200));
    tag = await save(const SaveTag(name: 'production'));
  });

  test(
    'manual values, source, nearest ancestor and explicit default port',
    () async {
      final catalog = (await read()).catalog;
      final suggested = catalog.resolve(groupId: child);
      expect(suggested.username, 'deploy');
      expect(suggested.usernameGroupId, root);
      expect(suggested.port, 2200);
      expect(suggested.portGroupId, child);
      final manual = catalog.resolve(
        groupId: child,
        port: 22,
        importedPort: 2221,
        importedUsername: 'ops',
      );
      expect(manual.port, 22);
      expect(manual.portSource, CatalogSource.manual);
      expect(manual.username, 'ops');
      expect(catalog.resolve().username, isNull);
    },
  );

  test(
    'one receipt covers the concrete profile and the exact assignment',
    () async {
      final before = await read();
      final generation = h.repository.state.syncState.syncGeneration;
      Future<OperationResult<MutationValue>> create(String groupId) =>
          owner.createWithAssignment(
            h.actors.ui,
            h.draft(port: 22, username: 'deploy'),
            mutationId: 'create',
            request: before.request(),
            groupId: groupId,
            tagIds: {tag},
          );
      final id = (await create(child)).value!.entityId;
      expect((await create(child)).value!.replayed, isTrue);
      expect((await create(root)).error?.code, FailureCode.conflict);
      expect(h.repository.state.syncState.syncGeneration, generation + 1);
      expect(h.repository.state.receipts.length, 1);
      final after = await read();
      expect(after.profileRevisions.keys, [id]);
      expect(after.catalogRevision, before.catalogRevision + 1);
      expect(after.profilesListRevision, before.profilesListRevision + 1);
      expect(after.catalog.members[id]!.tagIds, {tag});
      expect(after.catalog.members[id]!.groupId, child);
      await save(
        SaveGroup(name: 'project', id: root, username: 'other', port: 2223),
      );
      await save(
        AssignProfiles(profileIds: [id], replaceGroup: true, groupId: root),
      );
      expect(h.repository.state.profiles[id]!.port, 22);
      expect(h.repository.state.profiles[id]!.username, 'deploy');
      expect(h.repository.state.profiles[id]!.connectionRevision, 1);
    },
  );

  test(
    'a full profile store fails before touching the supplied secret',
    () async {
      for (var n = 0; n < 1000; n++) {
        final id = fixtureId(1000 + n);
        h.repository.state.profiles[id] = Profile()..profileId = id;
      }
      final result = await owner.createWithAssignment(
        h.actors.ui,
        h.draft(),
        mutationId: 'full',
        request: (await read()).request(),
        groupId: child,
      );
      expect(result.error?.code, FailureCode.resourceExhausted);
      expect(h.protector.calls, 0);
    },
  );
  test(
    'cancelled, stale and invalid plans never leave partial profiles',
    () async {
      final stale = await read();
      await save(const SaveTag(name: 'new'));
      final current = await read();
      for (final request in [
        stale.request(),
        current.request()..cancel(),
        current.request(),
      ]) {
        final result = await owner.createWithAssignment(
          h.actors.ui,
          h.draft(),
          mutationId: 'failed',
          request: request,
          groupId: fixtureId(800),
        );
        expect(result.ok, isFalse);
        expect(h.repository.state.profiles, isEmpty);
        expect(h.repository.state.credentials, isEmpty);
        expect(h.repository.state.receipts, isEmpty);
        expect(h.repository.state.endpoints, isEmpty);
        expect(h.protector.calls, 0);
      }
      final result = await owner.createWithAssignment(
        h.actors.ui,
        h.draft(username: ''),
        mutationId: 'missing',
        request: current.request(),
        groupId: child,
      );
      expect(result.error?.field, OperationField.username);
      expect(h.repository.state.profiles, isEmpty);
    },
  );
}
