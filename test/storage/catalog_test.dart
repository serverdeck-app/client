import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/catalog.dart';
import '../fixtures/domain_repository.dart';
import '../fixtures/sync_cycle.dart';
import '../fixtures/sync_catalog.dart';

import 'package:serverdeck/sync/sync_cycle.dart';

void main() {
  for (final extra in [false, true]) {
    test(
      'wrong singleton id and excess rows block catalog publication (extra $extra)',
      () async {
        final h = CycleHarness();
        await h.setup();
        addTearDown(h.dispose);
        h.freshCloud();
        final domain = h.apply.feature.repository;
        final local = domain.state;
        local.profiles.clear();
        local.credentials.clear();
        local.softwareCards.clear();
        local.syncState.syncGeneration = 0;
        final original = syncCatalog(group: 'project');
        await h.cloud([], catalog: original);
        await h.cycle.resume();
        expect(h.cycle.view.phase, SyncCyclePhase.synced);
        if (extra) {
          domain.state.extraCatalog = CatalogRecord()
            ..id = 2
            ..payload = original.payload;
        } else {
          domain.state.catalog!.id = 2;
        }
        expect(
          () => domain.read((r) => r.readCatalog()),
          throwsA(isA<OperationFailure>()),
        );
        await h.cycle.retry();
        expect(h.cycle.view.phase, SyncCyclePhase.error);
        expect(h.server.publications, 0);
        expect(h.readCloud().catalog.payload, original.payload);
      },
    );
  }

  final fixture = CatalogFixture();
  late MemoryDomainRepository db;
  late ServerCatalog catalog;
  setUp(() {
    db = MemoryDomainRepository();
    for (final p in fixture.profiles) {
      db.state.profiles[p.profileId] = Profile()..profileId = p.profileId;
    }
    catalog = ServerCatalog.parse(
      fixture.snapshot(),
      profileIds: fixture.profileIds,
    );
    addTearDown(db.disposeNotifications);
  });

  test('schema addition and absence leave the original workspace usable', () {
    expect(workspaceSchemas.map((s) => s.name), contains('CatalogRecord'));
    expect(db.read((r) => r.syncState.catalogVaultId), isNull);
    expect(db.read((r) => r.readCatalog().revision), 0);
    expect(db.read((r) => r.readCatalog().catalog.isEmpty), isTrue);
    expect(db.read((r) => r.settings.logicalFormat), 2);
  });

  test(
    'only committed changes notify, equal writes preserve revision',
    () async {
      final events = <int>[];
      final sub = db.domainChanges.listen((_) {
        events.add(db.read((r) => r.readCatalog().revision));
      });
      addTearDown(sub.cancel);
      expect(await db.write((r) => r.replaceCatalog(catalog)), isTrue);
      expect(await db.write((r) => r.replaceCatalog(catalog)), isFalse);
      db.failCommit = true;
      await expectLater(
        db.write((r) => r.replaceCatalog(ServerCatalog.empty())),
        throwsStateError,
      );
      await Future<void>.delayed(Duration.zero);
      expect(events, [1]);
      expect(db.read((r) => r.readCatalog().catalog.payload), catalog.payload);
      await db.write((r) => r.replaceCatalog(ServerCatalog.empty()));
      expect(db.read((r) => r.readCatalog().revision), 2);
    },
  );

  test('catalog and profile delete roll back and commit together', () async {
    final id = fixture.profiles.first.profileId;
    await db.write((r) => r.replaceCatalog(catalog));
    db.failCommit = true;
    await expectLater(db.write((r) => r.deleteProfile(id)), throwsStateError);
    expect(db.state.profiles.containsKey(id), isTrue);
    expect(
      db.read((r) => r.readCatalog().catalog.members.containsKey(id)),
      isTrue,
    );
    await db.write((r) => r.deleteProfile(id));
    final after = db.read((r) => r.readCatalog());
    expect(after.revision, 2);
    expect(after.catalog.members.keys, [fixture.profiles.last.profileId]);
  });

  test(
    'corrupt data, dangling links and overflow never turn into empty data',
    () async {
      final error = isA<OperationFailure>().having(
        (e) => e.code,
        'code',
        FailureCode.storageUnavailable,
      );
      db.state.catalog = CatalogRecord()..payload = 'bad';
      expect(() => db.read((r) => r.readCatalog()), throwsA(error));
      db.state.catalog = CatalogRecord()
        ..payload = catalog.payload
        ..catalogRevision = 0;
      expect(() => db.read((r) => r.readCatalog()), throwsA(error));
      db.state.catalog!.catalogRevision = 9007199254740991;
      await expectLater(
        db.write((r) => r.replaceCatalog(ServerCatalog.empty())),
        throwsA(
          isA<OperationFailure>().having(
            (e) => e.code,
            'code',
            FailureCode.resourceExhausted,
          ),
        ),
      );
      db.state.profiles.clear();
      expect(() => db.read((r) => r.readCatalog()), throwsA(error));
      expect(db.state.catalog!.payload, catalog.payload);
    },
  );
}
