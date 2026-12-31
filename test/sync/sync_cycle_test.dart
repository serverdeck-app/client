import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/sync/sync_cycle.dart';
import 'package:serverdeck/sync/sync_crypto.dart';
import 'package:serverdeck/sync/sync_json.dart';
import 'package:serverdeck/sync/sync_wire.dart' show SyncHead;
import 'package:serverdeck/sync/sync_apply.dart';
import 'package:serverdeck/sync/sync_atomic_apply.dart';
import 'package:serverdeck/sync/sync_owner.dart';
import 'package:serverdeck/sync/sync_models.dart';
import 'package:serverdeck/sync/sync_merge.dart';
import 'package:serverdeck/sync/sync_transport.dart';

import '../fixtures/feature_harness.dart';
import '../fixtures/software_card.dart';
import '../fixtures/sync_cycle.dart';
import '../fixtures/sync_catalog.dart';
import '../fixtures/sync_merge.dart';
import 'device_auth_test.dart' as auth;
import 'crypto_test.dart' show seal;
import 'credential_transfer_test.dart' show Inspector;
import 'transport_test.dart' as wire;

void main() {
  late CycleHarness h;
  setUp(() async {
    h = CycleHarness();
    await h.setup();
  });
  tearDown(() => h.dispose());
  Future<void> turns() => featureTurns(80);

  void emptyDevice() {
    h.freshCloud();
    final domain = h.apply.feature.repository.state;
    domain.profiles.clear();
    domain.credentials.clear();
    domain.softwareCards.clear();
    domain.syncState.syncGeneration = 0;
  }

  for (final future in [true, false]) {
    test(
      'authenticated root with ${future ? 'unknown version' : 'orphan membership'} preserves old base',
      () async {
        emptyDevice();
        final before = syncCatalog(group: 'retained');
        await h.cloud([], catalog: before);
        await h.cycle.resume();
        final domain = h.apply.feature.repository;
        final oldBase = domain.state.syncState.baseRootId;
        final manifest = await h.cloud([], catalog: syncCatalog());
        final data = h.readCloud().toJson();
        if (future) {
          data['version'] = 3;
          data['unknown'] = true;
        } else {
          data['catalog'] = syncCatalog(
            group: 'bad-link',
            profile: mergeId(80),
          ).toJson();
        }
        final encrypted = seal(
          h.apply.crypto.deriveRootKey(manifest.snapshotId),
          syncRootAad(
            h.apply.fence.identity,
            manifest.snapshotId,
            manifest.revision,
            manifest.objects,
          ),
          canonicalSyncJson(data),
        );
        final hash = syncSha256(encrypted);
        h.server.blobs[hash] = encrypted;
        h.server.head = SyncHead.parse({
          'vault_id': manifest.vaultId,
          'revision': manifest.revision,
          'manifest': {
            ...manifest.toJson(),
            'root': {'sha256': hash, 'bytes': encrypted.length},
          },
        }, vaultId: manifest.vaultId);
        await h.cycle.retry();
        expect(h.cycle.view.phase, SyncCyclePhase.error);
        expect(
          h.cycle.view.errorCode,
          future ? 'CONTENT_UPDATE_REQUIRED' : 'INVALID_ARGUMENT',
        );
        expect(domain.state.syncState.baseRootId, oldBase);
        expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
        expect(domain.state.catalog!.payload, before.payload);
        expect(h.server.publications, 0);
      },
    );
  }

  test('existing pending v1 completes before newer local groups request a v2 upgrade', () async {
    final intent = h.pending;
    final domain = h.apply.feature.repository;
    await editCatalog(domain, syncCatalog(group: 'new'));
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.server.publications, 1);
    expect(h.readCloud().version, 1);
    expect(domain.state.syncState.baseRootId, intent.rootId);
    expect(domain.state.syncState.ackGeneration, intent.sourceGeneration);
    expect(domain.state.syncState.catalogVaultId, isNull);
    expect(
      h.cycle.view.preview!.upgradesCatalog(SyncMergeChoice.automatic),
      isTrue,
    );
  });

  test(
    'CAS failure while upgrading v1 requires fresh approval for the new head',
    () async {
      emptyDevice();
      final domain = h.apply.feature.repository;
      await h.cloud([]);
      await h.cycle.resume();
      await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
      await editCatalog(domain, syncCatalog(tag: 'pending'));
      await h.cycle.retry();
      final oldApproval = h.cycle.view.preview!;
      h.server.beforeCommit = (_) async {
        if (h.server.leases.isNotEmpty) {
          h.server.beforeCommit = null;
          await h.cloud([]);
        }
      };
      await h.cycle.confirm(oldApproval, SyncMergeChoice.automatic);
      expect(h.cycle.view.phase, SyncCyclePhase.offlinePending);
      expect(h.server.publications, 0);
      final oldIntent = h.pending.rootId;
      h.apply.feature.clock.advance(const Duration(seconds: 5));
      await turns();
      expect(h.cycle.view.phase, SyncCyclePhase.consent);
      expect(
        h.cycle.view.preview!.upgradesCatalog(SyncMergeChoice.automatic),
        isTrue,
      );
      expect(h.server.cancels, isEmpty);
      expect(h.pending.rootId, oldIntent);
      expect(domain.state.syncState.catalogVaultId, isNull);
      await expectLater(
        h.cycle.confirm(oldApproval, SyncMergeChoice.automatic),
        throwsA(featureFailure(FailureCode.conflict)),
      );
      await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
      expect(h.server.publications, 1);
      expect(h.server.cancels, [oldIntent]);
      expect(h.readCloud().version, 2);
    },
  );

  test('catalog-only v2 download is silent, clearing its final tag still publishes v2', () async {
    emptyDevice();
    final catalog = syncCatalog(tag: 'prod');
    final manifest = await h.cloud([], catalog: catalog);
    await h.cycle.resume();
    final domain = h.apply.feature.repository;
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.publications, 0);
    expect(domain.state.catalog!.payload, catalog.payload);
    expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
    expect(manifest.objects, isEmpty);
    expect(manifest.toJson().toString(), isNot(contains('prod')));
    await editCatalog(domain, syncCatalog());
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.publications, 1);
    expect(h.readCloud().version, 2);
    expect(h.readCloud().catalog.isEmpty, isTrue);
    await h.cloud([]);
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.error);
    expect(domain.state.syncState.baseRevision, 2);
    expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
  });

  for (final lowSpace in [false, true]) {
    test(
      'missing v2 cache rows are reserved from the identical head before a tag edit publishes (low space: $lowSpace)',
      () async {
        emptyDevice();
        final domain = h.apply.feature.repository;
        final manifest = await h.cloud([
          mergeProfile(10),
          mergeCard(20, 10),
        ], catalog: syncCatalog(tag: 'before', profile: mergeId(10)));
        await h.cycle.resume();
        final base = domain.state.syncState.baseRootId;
        domain.state.syncObjects.clear();
        h.server.downloads.clear();
        final renamed = syncCatalog(tag: 'renamed', profile: mergeId(10));
        await editCatalog(domain, renamed);
        final generation = domain.state.syncState.syncGeneration;
        if (lowSpace) {
          h.apply.free =
              syncMinFreeBytes +
              2 * manifest.objects.fold<int>(0, (sum, ref) => sum + ref.bytes) -
              1;
          await h.cycle.retry();
          expect(h.cycle.view.errorCode, 'RESOURCE_EXHAUSTED');
          expect(h.server.downloads, isEmpty);
          expect(domain.state.syncObjects, isEmpty);
          expect(domain.state.syncState.baseRootId, base);
          expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
          expect(domain.state.syncState.ackGeneration, lessThan(generation));
          expect(domain.state.catalog!.payload, renamed.payload);
          h.apply.free = syncMinFreeBytes * 2;
        }
        h.server.beforeRead = (seen, ref) async {
          expect(seen.snapshotId, manifest.snapshotId);
          expect(domain.state.syncState.baseRootId, base);
          for (final object in manifest.objects) {
            final key = h.apply.fence.identity.objectKey(object.sha256);
            expect(domain.state.syncObjects[key]?.reservedLength, object.bytes);
          }
        };
        await h.cycle.retry();
        expect(
          h.cycle.view.phase,
          SyncCyclePhase.synced,
          reason: h.cycle.view.errorCode,
        );
        expect(
          h.server.downloads,
          unorderedEquals(manifest.objects.map((ref) => ref.sha256)),
        );
        expect(h.server.publications, 1);
        expect(h.readCloud().catalog.payload, renamed.payload);
        expect(domain.state.syncState.baseRevision, 2);
        expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
        expect(domain.state.syncState.ackGeneration, generation);
      },
    );
  }

  test('reservation repair rechecks the verified v2 manifest after probing disk space', () async {
    emptyDevice();
    final catalog = syncCatalog(tag: 'before', profile: mergeId(10));
    final manifest = await h.cloud([mergeProfile(10)], catalog: catalog);
    await h.cycle.resume();
    final domain = h.apply.feature.repository;
    final base = domain.state.syncState.baseRootId;
    domain.state.syncObjects.clear();
    h.server.downloads.clear();
    h.apply.probe = () async {
      domain.state.syncRoots[base]!.snapshotId = featureId(990011);
      return h.apply.free;
    };
    await h.cycle.retry();
    expect(h.cycle.view.errorCode, 'CONFLICT');
    expect(h.server.downloads, isEmpty);
    expect(domain.state.syncObjects, isEmpty);
    expect(domain.state.syncState.baseRootId, base);
    expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
    expect(domain.state.catalog!.payload, catalog.payload);
    expect(h.server.publications, 0);
  });

  test('missing v2 base objects cannot allow a v1 downgrade', () async {
    emptyDevice();
    final manifest = await h.cloud([
      mergeProfile(10),
    ], catalog: syncCatalog(group: 'project', profile: mergeId(10)));
    await h.cycle.resume();
    final domain = h.apply.feature.repository;
    domain.state.syncObjects.clear();
    await h.cloud([]);
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.error);
    expect(domain.state.syncState.baseRevision, 1);
    expect(domain.state.syncState.catalogVaultId, manifest.vaultId);
    expect(domain.state.profiles.keys, [mergeId(10)]);
  });

  test('v1 with a full base still needs a fresh v2 approval after rename or cancellation', () async {
    await h.cycle.resume();
    final domain = h.apply.feature.repository;
    expect(h.readCloud().version, 1);
    await editCatalog(domain, syncCatalog(group: 'empty'));
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    final old = h.cycle.view.preview!;
    expect(old.upgradesCatalog(SyncMergeChoice.automatic), isTrue);
    await editCatalog(domain, syncCatalog(group: 'renamed'));
    await turns();
    await expectLater(
      h.cycle.confirm(old, SyncMergeChoice.automatic),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    await h.cycle.retry();
    h.cycle.cancelPreview();
    expect(domain.state.syncState.pendingRootId, isNull);
    expect(domain.state.syncState.catalogVaultId, isNull);
    expect(h.readCloud().version, 1);
    await h.cycle.retry();
    final fresh = h.cycle.view.preview!;
    await h.cycle.confirm(fresh, SyncMergeChoice.automatic);
    expect(h.readCloud().catalog.payload, domain.state.catalog!.payload);
    expect(
      domain.state.syncState.catalogVaultId,
      h.apply.fence.identity.vaultId,
    );
    expect(h.server.publications, 2);
  });

  test('FR-924 fresh first export compares catalog contents even with matching counts', () async {
    emptyDevice();
    final domain = h.apply.feature.repository;
    await editCatalog(domain, syncCatalog(tag: 'first'));
    await h.cycle.resume();
    final preview = h.cycle.view.preview!;
    domain.state.settings.dataRevision++;
    domain.state.catalog!.payload = syncCatalog(tag: 'second').payload;
    await h.cycle.confirm(preview, SyncMergeChoice.automatic);
    expect(h.server.leases, isEmpty);
    expect(domain.state.syncState.pendingRootId, isNull);
  });

  test('a lost catalog-only commit response is recovered from the original pending intent', () async {
    emptyDevice();
    final domain = h.apply.feature.repository;
    await editCatalog(domain, syncCatalog(tag: 'one'));
    h.server.loseResponses = 1;
    await h.cycle.resume();
    await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
    expect(h.cycle.view.phase, SyncCyclePhase.offlinePending);
    expect(domain.state.syncState.catalogVaultId, isNull);
    expect(domain.state.syncState.pendingRootId, isNotNull);
    expect(h.readCloud().catalog.payload, syncCatalog(tag: 'one').payload);
    await editCatalog(domain, syncCatalog(tag: 'two'));
    h.apply.feature.clock.advance(const Duration(seconds: 5));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(
      domain.state.syncState.catalogVaultId,
      h.apply.fence.identity.vaultId,
    );
    expect(h.readCloud().catalog.payload, syncCatalog(tag: 'two').payload);
    expect(h.server.publications, 2);
  });

  for (final (device, desktop) in ['windows', 'macos', 'ubuntu'].indexed) {
    test(
      'synthetic $desktop and Android devices share a project, move, tag and deletion',
      () async {
        emptyDevice();
        final domain = h.apply.feature.repository;
        final identity = h.apply.fence.identity;
        final peer = SyncCrypto(
          identity: SyncIdentity(
            serviceOrigin: identity.serviceOrigin,
            accountId: identity.accountId,
            vaultId: identity.vaultId,
            deviceId: featureId(9001 + device),
          ),
          rootKey: Uint8List(32),
        );
        addTearDown(peer.dispose);
        final id = mergeId(100 + device);
        final project = syncCatalog(group: desktop, profile: id);
        await h.cloud(
          [mergeProfile(100 + device)],
          catalog: project,
          writer: peer,
        );
        await h.cycle.resume();
        expect(domain.state.catalog!.payload, project.payload);
        final mobile = syncCatalog(tag: 'android', profile: id);
        await editCatalog(domain, mobile);
        await h.cycle.retry();
        expect(h.readCloud(reader: peer).catalog.payload, mobile.payload);
        final local = syncCatalog(tag: 'renamed', profile: id);
        await editCatalog(domain, local);
        final cloud = syncCatalog(tag: 'other', profile: id);
        await h.cloud(
          [mergeProfile(100 + device)],
          catalog: cloud,
          writer: peer,
        );
        await h.cycle.retry();
        expect(h.cycle.view.phase, SyncCyclePhase.conflict);
        final old = h.cycle.view.preview!;
        h.cycle.cancelPreview();
        expect(domain.state.catalog!.payload, local.payload);
        expect(h.readCloud(reader: peer).catalog.payload, cloud.payload);
        await expectLater(
          h.cycle.confirm(old, SyncMergeChoice.server),
          throwsA(featureFailure(FailureCode.conflict)),
        );
        await h.cycle.retry();
        await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.server);
        expect(domain.state.catalog!.payload, cloud.payload);
        await h.cloud(
          [],
          catalog: syncCatalog(tag: 'other'),
          writer: peer,
        );
        await h.cycle.retry();
        expect(domain.state.profiles, isEmpty);
        expect(
          domain.state.catalog!.payload,
          syncCatalog(tag: 'other').payload,
        );
      },
    );
  }

  for (final localEdit in [false, true]) {
    test(
      'first download rechecks changed state (local edit: $localEdit) before commit',
      () async {
        emptyDevice();
        await h.cloud([mergeProfile(10)]);
        var reads = 0;
        h.server.beforeHead = () async {
          if (++reads != 3) return;
          if (localEdit) {
            await h.apply.feature.create(host: 'new.invalid');
          } else {
            await h.cloud([mergeProfile(20)]);
          }
        };
        await h.cycle.resume();
        expect(reads, 3);
        final current = h.apply.feature.repository.state;
        expect(current.profiles.containsKey(mergeId(10)), isFalse);
        expect(current.syncState.baseRevision, 0);
        expect(h.server.publications, 0);
        h.apply.feature.clock.advance(const Duration(seconds: 5));
        await turns();
        expect(
          h.cycle.view.phase,
          localEdit ? SyncCyclePhase.consent : SyncCyclePhase.synced,
        );
        if (localEdit) {
          expect(h.cycle.view.preview!.local.profiles, 1);
        } else {
          expect(h.apply.feature.repository.state.profiles.keys, [mergeId(20)]);
        }
        expect(h.server.publications, 0);
      },
    );
  }

  test('unlock on an empty device receives all 90 records without confirmation or publication', () async {
    emptyDevice();
    await h.cloud([
      for (var i = 0; i < 7; i++) mergeProfile(100 + i, credential: 200 + i),
      for (var i = 0; i < 83; i++) mergeCard(300 + i, 100 + i % 7),
    ]);
    await h.cycle.resume();
    expect(
      h.cycle.view.phase,
      SyncCyclePhase.synced,
      reason: h.cycle.view.errorCode,
    );
    expect(h.cycle.view.preview, isNull);
    expect(h.cycle.view.pendingChanges, 0);
    final domain = h.apply.feature.repository.state;
    expect(domain.profiles, hasLength(7));
    expect(domain.credentials, hasLength(7));
    expect(domain.softwareCards, hasLength(83));
    for (var i = 0; i < 7; i++) {
      final profile = domain.profiles[mergeId(100 + i)]!;
      expect(profile.syncAutoBlocked, isTrue);
      expect(
        domain.credentials[profile.credentialId]!.profileId,
        profile.profileId,
      );
    }
    for (var i = 0; i < 83; i++) {
      expect(
        domain.softwareCards[mergeId(300 + i)]!.profileId,
        mergeId(100 + i % 7),
      );
    }
    expect(domain.syncState.baseRevision, 1);
    expect(domain.syncState.pendingRootId, isNull);
    final revision = domain.settings.dataRevision;
    await h.cycle.retry();
    expect(h.apply.feature.repository.state.settings.dataRevision, revision);
    expect(h.server.publications, 0);
    expect(h.server.leases, isEmpty);
  });

  test('key loss during first download keeps the empty store intact', () async {
    emptyDevice();
    await h.cloud([mergeProfile(10)]);
    h.apply.secrets.hold = Completer<void>();
    final active = h.cycle.resume();
    await turns();
    h.keyReady = false;
    h.apply.secrets.hold!.complete();
    await active;
    expect(h.cycle.view.phase, SyncCyclePhase.waitingForKey);
    final domain = h.apply.feature.repository.state;
    expect(domain.profiles, isEmpty);
    expect(domain.credentials, isEmpty);
    expect(domain.syncState.baseRevision, 0);
    expect(h.server.publications, 0);
  });

  test('real snapshot builder captures legacy boundary card into synthetic encrypted cycle', () async {
    final domain = h.apply.feature.repository.state;
    final card = legacyMaxCard(
      domain.profiles[h.localId]!,
      h.apply.feature.newId(),
    );
    domain.softwareCards[card.softwareId] = card;
    await h.cycle.resume();
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(
      h
          .apply
          .feature
          .repository
          .state
          .softwareCards[card.softwareId]!
          .configPaths,
      card.configPaths,
    );
    expect(h.server.publications, greaterThan(0));
    final after = h.apply.feature.repository.state;
    final base = after.syncRoots[after.syncState.baseRootId]!;
    final manifest = h.server.head.manifest!;
    final root = h.apply.crypto.decryptRoot(
      envelope: Uint8List.fromList(base.manifestCiphertext),
      root: manifest.root,
      objects: manifest.objects,
      snapshotId: manifest.snapshotId,
      revision: h.server.head.revision,
    );
    expect(
      root.entries.where((entry) => entry.kind == 'software').single.id,
      card.softwareId,
    );
  });
  test('normal foreground cycle publishes durable pending and schedules one idle poll', () async {
    await h.cycle.resume();
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.publications, 1);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
    expect(h.apply.feature.repository.state.syncState.pendingRootId, isNull);
    expect(h.cycle.view.pendingChanges, 0);
    expect(h.cycle.view.pendingBytes, isNull);
    expect(h.timerCount, 1);
    expect(h.nextDelay, const Duration(seconds: 60));
  });

  test('idle poll downloads authenticated remote additions and deletions then applies once', () async {
    await h.cycle.resume();
    await h.cloud([mergeProfile(10), mergeCard(11, 10)]);
    h.apply.feature.clock.advance(const Duration(seconds: 60));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    final domain = h.apply.feature.repository.state;
    expect(domain.profiles.keys, [mergeId(10)]);
    expect(domain.softwareCards.keys, [mergeId(11)]);
    expect(domain.softwareEvents, isEmpty);
    expect(domain.profiles[mergeId(10)]!.syncAutoBlocked, isTrue);
    expect(domain.syncState.baseRevision, 3);
    expect(h.server.downloads.length, 3);
    expect(h.server.downloadedBuffers.expand((b) => b), everyElement(0));
    expect(h.server.publications, 1);
    expect(h.timerCount, 1);
  });

  test(
    'first publication with seven servers, 83 cards and 449 local edits',
    () async {
      h.freshCloud();
      final feature = h.apply.feature;
      for (var i = 1; i < 7; i++) {
        await feature.create(host: 'host$i.invalid');
      }
      final domain = feature.repository.state;
      final profiles = domain.profiles.values.toList();
      for (var i = 0; i < 83; i++) {
        final card = legacyMaxCard(profiles[i % 7], feature.newId())
          ..dataPaths = []
          ..configPaths = []
          ..name = 'Card $i';
        domain.softwareCards[card.softwareId] = card;
      }
      domain.syncState.syncGeneration = 449;
      await h.cycle.resume();
      final preview = h.cycle.view.preview!;
      expect(preview.local.profiles, 7);
      expect(preview.local.cards, 83);
      expect(h.server.publications, 0);
      await h.cycle.confirm(preview, SyncMergeChoice.automatic);
      expect(
        h.cycle.view.phase,
        SyncCyclePhase.synced,
        reason: h.cycle.view.errorCode,
      );
      expect(h.server.head.manifest!.objects, hasLength(90));
      expect(h.cycle.view.pendingChanges, 0);
    },
  );

  test('first empty cloud requires explicit composition consent before declaration', () async {
    h.freshCloud();
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.server.publications, 0);
    expect(h.server.leases, isEmpty);
    await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.publications, 1);
    expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
  });

  test('three-way disjoint offline changes merge, apply remote and publish complete target', () async {
    await h.cycle.resume();
    final changed = await h.apply.feature.profiles.updateProfile(
      h.apply.feature.actors.ui,
      h.localId,
      const ProfilePatch(displayName: 'local renamed'),
      expectedRevision: 1,
      mutationId: 'offline',
    );
    expect(changed.ok, isTrue);
    // Cloud keeps the original local object by decrypting its published cache.
    final base = h
        .apply
        .feature
        .repository
        .state
        .syncRoots[h.apply.feature.repository.state.syncState.baseRootId]!;
    final manifest = h.server.head.manifest!;
    final root = h.apply.crypto.decryptRoot(
      envelope: Uint8List.fromList(base.manifestCiphertext),
      root: manifest.root,
      objects: manifest.objects,
      snapshotId: manifest.snapshotId,
      revision: manifest.revision,
    );
    final entry = root.entries.single;
    final content = h.apply.crypto.decryptContent(
      envelope: Uint8List.fromList(
        h.apply.repository.readObject(h.apply.fence, entry.sha256).cipherBytes,
      ),
      expected: entry,
    );
    await h.cloud([content, mergeProfile(10)]);
    await h.cycle.retry();
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.apply.feature.repository.state.profiles.length, 2);
    expect(
      h.apply.feature.repository.state.profiles[h.localId]!.displayName,
      'local renamed',
    );
    expect(h.apply.feature.repository.state.syncState.baseRevision, 4);
    expect(h.server.publications, 2);
  });

  test(
    'edit/edit conflict publishes nothing until whole-set server choice',
    () async {
      await h.cycle.resume();
      final changed = await h.apply.feature.profiles.updateProfile(
        h.apply.feature.actors.ui,
        h.localId,
        const ProfilePatch(displayName: 'local choice'),
        expectedRevision: 1,
        mutationId: 'conflict-local',
      );
      expect(changed.ok, isTrue);
      await h.cloud([h.apply.stored(h.localId, name: 'remote choice')]);
      await h.cycle.retry();
      expect(h.cycle.view.phase, SyncCyclePhase.conflict);
      expect(h.server.publications, 1);
      await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.server);
      expect(h.cycle.view.phase, SyncCyclePhase.synced);
      expect(
        h.apply.feature.repository.state.profiles[h.localId]!.displayName,
        'remote choice',
      );
      expect(h.server.publications, 1);
    },
  );

  test('retryable network failure has one 5 then 10 second timer and manual retry coalesces', () async {
    final pending = h.pending;
    final expectedBytes = pending.objectLengths.fold<int>(
      pending.manifestLength,
      (sum, n) => sum + n,
    );
    h.server.beforeHead = () async =>
        throw const OperationFailure(FailureCode.networkError, retryable: true);
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.offlinePending);
    expect(h.cycle.view.pendingBytes, expectedBytes);
    expect(h.nextDelay, const Duration(seconds: 5));
    final count = h.server.calls.length;
    await h.cycle.retry();
    await h.cycle.retry();
    expect(h.server.calls.length, count);
    expect(h.timerCount, 1);
    h.apply.feature.clock.advance(const Duration(seconds: 5));
    await turns();
    expect(h.nextDelay, const Duration(seconds: 10));
    h.server.beforeHead = null;
    h.apply.feature.clock.advance(const Duration(seconds: 10));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.timerCount, 1);
  });

  test(
    'pause during download cancels late body and suppresses writes and timers',
    () async {
      await h.cycle.resume();
      await h.cloud([mergeProfile(10)]);
      final entered = Completer<void>(), release = Completer<void>();
      h.server.beforeRead = (_, _) async {
        entered.complete();
        await release.future;
      };
      final active = h.cycle.retry();
      await entered.future;
      final previous = h.apply.feature.repository.state.syncState.baseRevision;
      h.cycle.pause();
      expect(h.timerCount, 0);
      release.complete();
      await active;
      expect(h.cycle.view.phase, SyncCyclePhase.paused);
      expect(h.apply.feature.repository.state.syncState.baseRevision, previous);
      expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
      h.server.beforeRead = null;
      await h.cycle.resume();
      expect(h.cycle.view.phase, SyncCyclePhase.synced);
      expect(h.apply.feature.repository.state.profiles.keys, [mergeId(10)]);
    },
  );
  test('Retry-After above backoff is respected by explicit retry and chunked timers', () async {
    h.server.beforeHead = () async => throw SyncRemoteFailure.parse(429, {
      'error': 'rate_limited',
      'request_id': featureId(990010),
      'retry_after_seconds': 9007199254740991,
    }, '9007199254740991');
    await h.cycle.resume();
    expect(h.cycle.view.retryAfterSeconds, 9007199254740991);
    expect(h.nextDelay, const Duration(seconds: 300));
    final calls = h.server.calls.length;
    h.apply.feature.clock.advance(const Duration(seconds: 300));
    await turns();
    await h.cycle.retry();
    expect(h.server.calls.length, calls);
    expect(h.timerCount, 1);
    expect(h.nextDelay, const Duration(seconds: 300));
    h.cycle.pause();
    await h.cycle.resume();
    expect(h.server.calls.length, calls);
    expect(h.timerCount, 1);
  });

  test(
    'backoff doubles to 300 seconds and stays bounded with one timer',
    () async {
      h.server.beforeHead = () async => throw const OperationFailure(
        FailureCode.networkError,
        retryable: true,
      );
      await h.cycle.resume();
      for (final seconds in [5, 10, 20, 40, 80, 160, 300, 300]) {
        expect(h.nextDelay, Duration(seconds: seconds));
        expect(h.timerCount, 1);
        h.apply.feature.clock.advance(Duration(seconds: seconds));
        await turns();
      }
      expect(h.nextDelay, const Duration(seconds: 300));
    },
  );

  test('revision change during download retains domain and reconciles latest head after bounded wait', () async {
    await h.cycle.resume();
    await h.cloud([mergeProfile(10)]);
    var changed = false;
    h.server.beforeRead = (_, _) async {
      if (!changed) {
        changed = true;
        await h.cloud([mergeProfile(20)]);
      }
    };
    await h.cycle.retry();
    expect(h.cycle.view.errorCode, 'revision_changed');
    expect(h.nextDelay, const Duration(seconds: 5));
    expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
    expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
    h.apply.feature.clock.advance(const Duration(seconds: 5));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 4);
    expect(h.apply.feature.repository.state.profiles.keys, [mergeId(20)]);
  });

  test(
    'tampered root is refused before candidate admission or domain effects',
    () async {
      await h.cycle.resume();
      final manifest = await h.cloud([mergeProfile(10)]);
      h.server.blobs[manifest.root.sha256]![0] ^= 1;
      await h.cycle.retry();
      expect(h.cycle.view.phase, SyncCyclePhase.error);
      expect(
        h.apply.feature.repository.state.syncState.candidateRootId,
        isNull,
      );
      expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
      expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
      expect(h.timerCount, 0);
      expect(h.server.downloadedBuffers.expand((b) => b), everyElement(0));
    },
  );

  test(
    'tampered data object retains previous base and local credentials',
    () async {
      await h.cycle.resume();
      final manifest = await h.cloud([mergeProfile(10)]);
      h.server.blobs[manifest.objects.single.sha256]![0] ^= 1;
      final before = h
          .apply
          .feature
          .repository
          .state
          .credentials
          .values
          .single
          .protectedBytes
          .toList();
      await h.cycle.retry();
      expect(h.cycle.view.phase, SyncCyclePhase.error);
      expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
      expect(
        h
            .apply
            .feature
            .repository
            .state
            .credentials
            .values
            .single
            .protectedBytes,
        before,
      );
      expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
      expect(h.server.downloadedBuffers.expand((b) => b), everyElement(0));
    },
  );

  test('missing retained base requires explicit fresh composition instead of blind publication', () async {
    await h.cycle.resume();
    final domain = h.apply.feature.repository.state;
    domain.syncRoots.remove(domain.syncState.baseRootId);
    await h.cloud([mergeProfile(10)]);
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.cycle.view.preview!.baseUnavailable, isTrue);
    expect(h.server.publications, 1);
    expect(domain.profiles.keys, [h.localId]);
    await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.server);
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.apply.feature.repository.state.profiles.keys, [mergeId(10)]);
  });

  test(
    'local edit during older upload is exported by a later immutable intent',
    () async {
      var edited = false;
      h.server.afterUpload = (_, _) async {
        if (!edited) {
          edited = true;
          final result = await h.apply.feature.profiles.updateProfile(
            h.apply.feature.actors.ui,
            h.localId,
            const ProfilePatch(displayName: 'during upload'),
            expectedRevision: 1,
            mutationId: 'during-upload',
          );
          expect(result.ok, isTrue);
        }
      };
      await h.cycle.resume();
      await turns();
      expect(h.cycle.view.phase, SyncCyclePhase.synced);
      final domain = h.apply.feature.repository.state;
      expect(domain.syncState.ackGeneration, domain.syncState.syncGeneration);
      expect(domain.syncState.baseRevision, 3);
      expect(domain.profiles[h.localId]!.displayName, 'during upload');
      expect(h.server.publications, 2);
    },
  );

  test('lost commit response recovers receipt before applying a subsequently advanced head', () async {
    h.server.loseResponses = 1;
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.offlinePending);
    expect(h.apply.feature.repository.state.syncState.pendingRootId, isNotNull);
    await h.cloud([mergeProfile(10)]);
    h.apply.feature.clock.advance(const Duration(seconds: 5));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 3);
    expect(h.apply.feature.repository.state.profiles.keys, [mergeId(10)]);
    expect(h.server.publications, 1);
  });

  for (final change in ['local-only', 'record', 'cloud', 'generation']) {
    test(
      'first approval revalidates after unrelated revision bump: $change',
      () async {
        h.freshCloud();
        await h.cycle.resume();
        final preview = h.cycle.view.preview!;
        final domain = h.apply.feature.repository.state;
        domain.settings.dataRevision++;
        if (change == 'record')
          domain.profiles[h.localId]!.displayName = 'Different';
        if (change == 'generation') domain.syncState.syncGeneration++;
        if (change == 'cloud') await h.cloud([mergeProfile(31)]);
        await h.cycle.confirm(preview, SyncMergeChoice.automatic);
        expect(h.server.publications, change == 'local-only' ? 1 : 0);
        if (change == 'local-only')
          expect(h.cycle.view.phase, SyncCyclePhase.synced);
        else
          expect(h.server.leases, isEmpty);
      },
    );
  }
  test('local edit invalidates consent before any declaration', () async {
    h.freshCloud();
    await h.cycle.resume();
    final preview = h.cycle.view.preview!;
    final result = await h.apply.feature.profiles.updateProfile(
      h.apply.feature.actors.ui,
      h.localId,
      const ProfilePatch(displayName: 'after preview'),
      expectedRevision: 1,
      mutationId: 'after-preview',
    );
    expect(result.ok, isTrue);
    await turns();
    await expectLater(
      h.cycle.confirm(preview, SyncMergeChoice.automatic),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(h.server.publications, 0);
    expect(h.server.leases, isEmpty);
  });

  test('retiring intent demands fresh explicit choice and is never revived by idle poll', () async {
    h.apply.feature.repository.state.syncState.pendingUploadRetiring = true;
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.server.publications, 0);
    h.cycle.cancelPreview();
    h.apply.feature.clock.advance(const Duration(seconds: 60));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.server.publications, 0);
    await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.publications, 1);
    expect(
      h.apply.feature.repository.state.syncState.pendingUploadRetiring,
      isFalse,
    );
  });

  test('key loss during native protection denies late cache/apply and schedules nothing', () async {
    await h.cycle.resume();
    await h.cloud([mergeProfile(10)]);
    h.apply.secrets.hold = Completer<void>();
    final oldProtects = h.apply.secrets.protects;
    final active = h.cycle.retry();
    await turns();
    expect(h.apply.secrets.protects, greaterThan(oldProtects));
    h.keyReady = false;
    h.apply.secrets.hold!.complete();
    await active;
    expect(h.cycle.view.phase, SyncCyclePhase.waitingForKey);
    expect(h.timerCount, 0);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
    expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
    expect(h.apply.secrets.inputs.last, everyElement(0));
  });

  test('concurrent explicit retries share a single native cycle', () async {
    await h.cycle.resume();
    await h.cloud([mergeProfile(10)]);
    final entered = Completer<void>(), release = Completer<void>();
    h.server.beforeRead = (_, _) async {
      if (!entered.isCompleted) {
        entered.complete();
        await release.future;
      }
    };
    final first = h.cycle.retry();
    await entered.future;
    expect(identical(h.cycle.retry(), first), isTrue);
    expect(h.timerCount, 0);
    release.complete();
    await first;
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.downloads.length, 2);
    expect(h.timerCount, 1);
  });
  test('CAS head advance retires the old live upload before publishing merged target', () async {
    var moved = false;
    h.server.beforeCommit = (_) async {
      if (!moved && h.server.leases.isNotEmpty) {
        moved = true;
        await h.cloud([mergeProfile(10)], revision: 2);
      }
    };
    final old = h.apply.feature.repository.state.syncState.pendingUploadId;
    await h.cycle.resume();
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.cancels, [old]);
    expect(h.server.leases[old]!.expired, isTrue);
    expect(h.server.leases.length, 2);
    expect(h.server.publications, 1);
    expect(h.apply.feature.repository.state.profiles.length, 2);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 3);
  });

  test('uncertain cancellation in automatic merge requires explicit fresh recovery choice', () async {
    var moved = false;
    h.server.beforeCommit = (_) async {
      if (!moved && h.server.leases.isNotEmpty) {
        moved = true;
        await h.cloud([mergeProfile(10)], revision: 2);
      }
    };
    h.server.afterCancel = (_) async =>
        throw const OperationFailure(FailureCode.networkError, retryable: true);
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.offlinePending);
    expect(
      h.apply.feature.repository.state.syncState.pendingUploadRetiring,
      isTrue,
    );
    expect(h.server.publications, 0);
    h.server.afterCancel = null;
    h.apply.feature.clock.advance(const Duration(seconds: 5));
    await turns();
    expect(h.cycle.view.phase, SyncCyclePhase.consent);
    expect(h.server.publications, 0);
    await h.cycle.confirm(h.cycle.view.preview!, SyncMergeChoice.automatic);
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.cancels.length, 2);
    expect(h.server.publications, 1);
    expect(h.apply.feature.repository.state.profiles.length, 2);
  });

  test('paused and locked cycles send no requests or timers until explicitly resumed ready', () async {
    h.keyReady = false;
    final calls = h.server.calls.length;
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.waitingForKey);
    expect(h.server.calls.length, calls);
    expect(h.timerCount, 0);
    h.cycle.pause();
    await expectLater(h.cycle.retry(), throwsA(isA<SyncTransportCancelled>()));
    expect(h.server.calls.length, calls);
    h.keyReady = true;
    await h.cycle.resume();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.timerCount, 1);
  });

  test('missing cached base object is reconstructed from current authenticated head', () async {
    await h.cycle.resume();
    final domain = h.apply.feature.repository.state;
    final base = domain.syncRoots[domain.syncState.baseRootId]!;
    final key = h.apply.fence.identity.objectKey(base.objectHashes.single);
    domain.syncObjects[key]!
      ..cipherBytes = []
      ..cipherLength = 0;
    await h.cycle.retry();
    expect(h.cycle.view.phase, SyncCyclePhase.synced);
    expect(h.server.downloads, [base.objectHashes.single]);
    expect(h.server.publications, 1);
    expect(h.apply.feature.repository.state.syncState.baseRevision, 2);
  });
  test('auth owner configures exactly one same-repository cycle and owns its stop boundary', () async {
    final owner = SyncOwner(
      repository: h.apply.repository,
      secrets: h.apply.secrets,
      browser: auth.Browser(),
      transport: (origin) => SyncTransport(
        origin: origin,
        http: wire.FakeHttp(
          (_, _) async => throw StateError('no auth HTTP expected'),
        ),
      ),
    );
    final transfer = SyncCredentialTransfer(
      repository: h.apply.feature.repository,
      secrets: h.apply.secrets,
      inspector: Inspector(),
      access: owner,
    );
    final apply = SyncApply(
      repository: h.apply.repository,
      transfer: transfer,
      gate: h.apply.feature.gate,
      actor: h.apply.feature.actors.owner,
      connections: h.apply.batches,
      newId: h.apply.feature.newId,
      utcNow: h.apply.feature.clock.now,
    );
    final cycle = owner.configureCycle(
      transfer: transfer,
      apply: apply,
      newId: h.apply.feature.newId,
      utcNow: h.apply.feature.clock.now,
      schedule: h.apply.feature.clock.schedule,
    );
    expect(identical(owner.cycle, cycle), isTrue);
    expect(cycle.view.phase, SyncCyclePhase.paused);
    expect(
      () => owner.configureCycle(
        transfer: transfer,
        apply: apply,
        newId: h.apply.feature.newId,
        utcNow: h.apply.feature.clock.now,
      ),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    await cycle.resume();
    expect(cycle.view.phase, SyncCyclePhase.waitingForKey);
    owner.pause();
    expect(cycle.view.phase, SyncCyclePhase.paused);
    expect(h.timerCount, 0);
    await cycle.dispose();
    owner.dispose();
  });

  test(
    'unsupported content requires update with no retry, reset or domain loss',
    () async {
      h.server.beforeHead = () async =>
          throw const SyncUnsupportedContentVersion();
      await h.cycle.resume();
      expect(h.cycle.view.phase, SyncCyclePhase.error);
      expect(h.cycle.view.errorCode, 'CONTENT_UPDATE_REQUIRED');
      expect(h.timerCount, 0);
      expect(h.apply.feature.repository.state.profiles.keys, [h.localId]);
      expect(
        h.apply.feature.repository.state.syncState.pendingRootId,
        isNotNull,
      );
    },
  );
}
