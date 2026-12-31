import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/sync/sync_http.dart';
import 'package:serverdeck/sync/sync_apply.dart';
import 'package:serverdeck/sync/sync_atomic_apply.dart';
import 'package:serverdeck/sync/sync_cycle.dart';
import 'package:serverdeck/sync/sync_recovery.dart';
import 'package:serverdeck/sync/sync_models.dart';
import 'package:serverdeck/sync/sync_owner.dart';
import 'package:serverdeck/sync/sync_repository.dart';
import 'package:serverdeck/sync/sync_transport.dart';
import 'package:serverdeck/sync/sync_wire.dart';

import '../fixtures/feature_harness.dart';
import '../fixtures/sync_lifecycle.dart';
import '../fixtures/sync_catalog.dart';
import 'transport_test.dart' as wire;

void main() {
  late LifecycleHarness h;
  setUp(() async {
    h = LifecycleHarness();
    await h.setup();
  });
  tearDown(() => h.dispose());
  for (final damage in ['payload', 'wrong id', 'extra row']) {
    for (final revoke in [false, true]) {
      test(
        'unreadable catalog ($damage) forbids clear but keeps data on ${revoke ? 'self-revocation' : 'logout'}',
        () async {
          final domain = h.local.feature.repository;
          final id = await h.local.feature.create();
          final catalog = syncCatalog(group: 'private', profile: id);
          await h.local.run(
            await h.local.remote([h.local.stored(id)], catalog: catalog),
          );
          final before = domain.state;
          final reservations = h.local.batches.reservations;
          switch (damage) {
            case 'payload':
              before.catalog!.payload = '{';
            case 'wrong id':
              before.catalog!.id = 2;
            case 'extra row':
              before.extraCatalog = CatalogRecord()
                ..id = 2
                ..catalogRevision = 10
                ..payload = syncCatalog(tag: 'private-tag').payload;
          }
          final preview = await h.lifecycle.preview();
          expect(preview.catalogAvailable, isFalse);
          expect(preview.groupCount, isNull);
          expect(preview.tagCount, isNull);
          expect(preview.memberCount, isNull);
          await expectLater(
            h.lifecycle.disconnect(
              preview,
              choice: SyncLocalDataChoice.clear,
              revokeSelf: revoke,
            ),
            throwsA(featureFailure(FailureCode.storageUnavailable)),
          );
          expect(h.local.batches.reservations, reservations);
          expect(domain.state.syncState.enabled, isTrue);
          expect(domain.state.syncSecrets.protectedAccess, isNotNull);
          expect(h.http.requests, isEmpty);
          final result = await h.lifecycle.disconnect(
            await h.lifecycle.preview(),
            revokeSelf: revoke,
          );
          expect(result.remoteConfirmed, isTrue);
          expect(
            h.count(
              revoke
                  ? '/v1/devices/${h.local.fence.identity.deviceId}/revoke'
                  : '/v1/logout',
            ),
            1,
          );
          final after = domain.state;
          expect(after.syncState.enabled, isFalse);
          expect(after.syncState.accountId, isNull);
          expect(after.syncState.catalogVaultId, isNull);
          expect(after.syncSecrets.protectedAccess, isNull);
          expect(after.syncSecrets.protectedRefresh, isNull);
          expect(after.syncSecrets.protectedVaultRootKey, isNull);
          expect(after.profiles.keys, [id]);
          expect(after.catalog!.id, before.catalog!.id);
          expect(
            after.catalog!.catalogRevision,
            before.catalog!.catalogRevision,
          );
          expect(after.catalog!.payload, before.catalog!.payload);
          expect(after.extraCatalog?.id, before.extraCatalog?.id);
          expect(
            after.extraCatalog?.catalogRevision,
            before.extraCatalog?.catalogRevision,
          );
          expect(after.extraCatalog?.payload, before.extraCatalog?.payload);
          expect(after.settings.dataRevision, before.settings.dataRevision);
        },
      );
    }
  }

  test(
    'cloud deletion can be confirmed without decoding a damaged local catalog',
    () async {
      final domain = h.local.feature.repository;
      domain.state.catalog = CatalogRecord()
        ..catalogRevision = 1
        ..payload = '{';
      final preview = await h.lifecycle.preview();
      expect(preview.catalogAvailable, isFalse);
      final origin = SyncServiceOrigin(preview.identity.serviceOrigin);
      final proof = AccountDeletionProof.parse(
        '${preview.identity.accountId}.${wire.token(8)}',
      );
      h.handler = (request) async =>
          SyncHttpResponse(204, const {}, const Stream.empty());
      await h.lifecycle.eraseAccount(
        origin,
        proof,
        preview: preview,
        cancel: SyncCancellation(),
      );
      expect(h.count('/v1/account/delete'), 1);
      expect(domain.state.syncState.enabled, isFalse);
      expect(domain.state.catalog!.payload, '{');
    },
  );

  for (final choice in SyncLocalDataChoice.values) {
    test(
      'logout with only an empty group, then bind another vault: ${choice.name}',
      () async {
        final domain = h.local.feature.repository;
        final catalog = syncCatalog(group: 'private');
        await h.local.run(await h.local.remote([], catalog: catalog));
        final before = domain.state;
        expect(before.syncState.catalogVaultId, h.local.fence.identity.vaultId);
        final preview = await h.lifecycle.preview();
        expect(preview.groupCount, 1);
        expect(preview.tagCount, 0);
        expect(preview.memberCount, 0);
        await h.lifecycle.disconnect(preview, choice: choice);
        final clear = choice == SyncLocalDataChoice.clear;
        expect(domain.state.syncState.catalogVaultId, isNull);
        expect(
          domain.state.catalog!.payload,
          clear ? syncCatalog().payload : catalog.payload,
        );
        expect(domain.state.catalog!.catalogRevision, clear ? 2 : 1);
        expect(
          domain.state.settings.dataRevision,
          before.settings.dataRevision + (clear ? 1 : 0),
        );
        expect(
          domain.state.settings.profilesListRevision,
          before.settings.profilesListRevision,
        );
        await h.login(
          account: featureId(8200),
          vault: featureId(8201),
          device: featureId(8202),
        );
        expect(domain.state.syncState.catalogVaultId, isNull);
        expect(domain.state.syncState.pendingRootId, isNull);
        expect(domain.state.syncState.baseRevision, 0);
        expect(
          domain.state.catalog!.payload,
          clear ? syncCatalog().payload : catalog.payload,
        );
      },
    );
  }

  test('clear authorization is bound to the exact catalog revision', () async {
    final domain = h.local.feature.repository;
    await editCatalog(domain, syncCatalog(tag: 'before'));
    final preview = await h.lifecycle.preview();
    domain.state.catalog!
      ..payload = syncCatalog(tag: 'after').payload
      ..catalogRevision = 2;
    await expectLater(
      h.lifecycle.disconnect(preview, choice: SyncLocalDataChoice.clear),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(domain.state.syncState.enabled, isTrue);
    expect(domain.state.catalog!.payload, syncCatalog(tag: 'after').payload);
  });

  test('check arriving before clear reservation keeps SSH open', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    h.local.batches.beforeReserve = () {
      h.local.feature.repository.state.checks['check'] = CheckRecord()
        ..profileId = id
        ..checkId = 'check'
        ..stages = [CheckStage()..state = 'checking'];
    };
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(h.local.batches.reservations, 1);
    expect(session.closeCalls, 0);
    expect(h.local.feature.repository.state.profiles.containsKey(id), isTrue);
  });

  test('account deletion fences sync before POST, keeps local records and sends no logout', () async {
    final id = await h.local.feature.create();
    final preview = await h.lifecycle.preview();
    final origin = SyncServiceOrigin(preview.identity.serviceOrigin);
    final proof = AccountDeletionProof.parse(
      '${preview.identity.accountId}.${wire.token(8)}',
    );
    h.handler = (request) async {
      expect(request.uri.path, '/v1/account/delete');
      expect(
        h.local.feature.repository.state.syncState.errorCode,
        syncErasurePending,
      );
      expect(
        h.local.feature.repository.state.syncSecrets.protectedAccess,
        isNull,
      );
      return SyncHttpResponse(204, const {}, const Stream.empty());
    };
    await h.lifecycle.eraseAccount(
      origin,
      proof,
      preview: preview,
      cancel: SyncCancellation(),
    );
    expect(h.local.feature.repository.state.profiles.containsKey(id), isTrue);
    expect(h.local.feature.repository.state.syncState.accountId, isNull);
    expect(h.count('/v1/account/delete'), 1);
    expect(h.count('/v1/logout'), 0);
  });

  test('foreign proof cannot stop sync; unknown result leaves the binding fenced for replay', () async {
    final preview = await h.lifecycle.preview();
    final origin = SyncServiceOrigin(preview.identity.serviceOrigin);
    final foreign = AccountDeletionProof.parse(
      '${wire.id(999)}.${wire.token(9)}',
    );
    await expectLater(
      h.lifecycle.eraseAccount(
        origin,
        foreign,
        preview: preview,
        cancel: SyncCancellation(),
      ),
      throwsA(isA<OperationFailure>()),
    );
    expect(h.count('/v1/account/delete'), 0);
    expect(
      h.local.feature.repository.state.syncState.errorCode,
      isNot(syncErasurePending),
    );
    final proof = AccountDeletionProof.parse(
      '${preview.identity.accountId}.${wire.token(9)}',
    );
    h.handler = (_) async => throw const SyncTransportCancelled();
    await expectLater(
      h.lifecycle.eraseAccount(
        origin,
        proof,
        preview: preview,
        cancel: SyncCancellation(),
      ),
      throwsA(anything),
    );
    expect(
      h.local.feature.repository.state.syncState.errorCode,
      syncErasurePending,
    );
    h.handler = (_) async =>
        SyncHttpResponse(204, const {}, const Stream.empty());
    await h.lifecycle.eraseAccount(
      origin,
      proof,
      preview: await h.lifecycle.preview(),
      cancel: SyncCancellation(),
    );
    expect(h.local.feature.repository.state.syncState.accountId, isNull);
  });

  test('confirmed erasure survives local failure and restart; cleanup sends no POST', () async {
    final profile = await h.local.feature.create();
    final preview = await h.lifecycle.preview();
    final origin = SyncServiceOrigin(preview.identity.serviceOrigin);
    final proof = AccountDeletionProof.parse(
      '${preview.identity.accountId}.${wire.token(12)}',
    );
    final repo = h.local.feature.repository;
    h.handler = (_) async {
      repo.beforeWrite = () async {
        if (repo.state.syncState.errorCode == syncErasureConfirmed)
          repo.failCommit = true;
      };
      return SyncHttpResponse(204, const {}, const Stream.empty());
    };
    await expectLater(
      h.lifecycle.eraseAccount(
        origin,
        proof,
        preview: preview,
        cancel: SyncCancellation(),
      ),
      throwsA(isA<AccountDeletedCleanupPending>()),
    );
    repo.beforeWrite = null;
    expect(repo.state.syncState.errorCode, syncErasureConfirmed);
    await h.recreate();
    expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
    await expectLater(
      h.lifecycle.eraseAccount(
        origin,
        proof,
        preview: await h.lifecycle.preview(),
        cancel: SyncCancellation(),
      ),
      throwsA(isA<OperationFailure>()),
    );
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    expect(repo.state.profiles.containsKey(profile), isTrue);
    expect(h.count('/v1/account/delete'), 1);
  });

  for (final response in [(401, 'unauthenticated'), (404, 'not_found')]) {
    test(
      'erasure HTTP ${response.$1} preserves local data and pending barrier after restart',
      () async {
        final preview = await h.lifecycle.preview();
        final proof = AccountDeletionProof.parse(
          '${preview.identity.accountId}.${wire.token(9)}',
        );
        h.handler = (_) async => wire.jsonResponse({
          'error': response.$2,
          'request_id': wire.id(7),
        }, status: response.$1);
        await expectLater(
          h.lifecycle.eraseAccount(
            SyncServiceOrigin(preview.identity.serviceOrigin),
            proof,
            preview: preview,
            cancel: SyncCancellation(),
          ),
          throwsA(isA<SyncRemoteFailure>()),
        );
        await h.recreate();
        expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
        expect(
          h.local.feature.repository.state.syncState.errorCode,
          syncErasurePending,
        );
      },
    );
  }

  test('cancel before barrier commit retains the active session and sends no deletion', () async {
    final preview = await h.lifecycle.preview();
    final origin = SyncServiceOrigin(preview.identity.serviceOrigin);
    final proof = AccountDeletionProof.parse(
      '${preview.identity.accountId}.${wire.token(10)}',
    );
    final cancel = SyncCancellation();
    final repo = h.local.feature.repository;
    repo.beforeWrite = () async {
      repo.beforeWrite = null;
      cancel.cancel();
    };
    await expectLater(
      h.lifecycle.eraseAccount(origin, proof, preview: preview, cancel: cancel),
      throwsA(isA<SyncTransportCancelled>()),
    );
    expect(repo.state.syncState.errorCode, isNull);
    expect(repo.state.syncSecrets.protectedAccess, isNotNull);
    expect(h.count('/v1/account/delete'), 0);
    expect(h.owner.view.phase, SyncAuthPhase.signedIn);
  });
  test('ordinary pending detach at max-1 cannot spend last generation on account deletion', () async {
    await h.local.feature.repository.write((r) {
      final state = r.syncState;
      state.identityGeneration = syncMaxInteger - 1;
      state.errorCode = syncDisconnectPending;
      r.putSyncState(state);
    });
    final preview = await h.lifecycle.preview();
    await expectLater(
      h.lifecycle.eraseAccount(
        SyncServiceOrigin(preview.identity.serviceOrigin),
        AccountDeletionProof.parse(
          '${preview.identity.accountId}.${wire.token(4)}',
        ),
        preview: preview,
        cancel: SyncCancellation(),
      ),
      throwsA(
        isA<OperationFailure>().having(
          (e) => e.code,
          'code',
          FailureCode.resourceExhausted,
        ),
      ),
    );
    expect(
      h.local.feature.repository.state.syncState.identityGeneration,
      syncMaxInteger - 1,
    );
    expect(h.count('/v1/account/delete'), 0);
  });
  test(
    'default keep logout retains local SSH, trust and pending encrypted roots',
    () async {
      final id = await h.local.feature.create(),
          session = await h.local.connected(id);
      final pending = await h.local.remote([h.local.stored(id)], pending: true);
      final before = h.local.feature.repository.state;
      final data = before.settings.dataRevision, profile = before.profiles[id]!;
      final secret = before.credentials[profile.credentialId]!.protectedBytes
          .toList();
      final preview = await h.lifecycle.preview();
      expect(preview.profileCount, 1);
      expect(preview.activeRoots, 1);
      final result = await h.lifecycle.disconnect(preview);
      final domain = h.local.feature.repository.state;
      expect(result.localCompleted, isTrue);
      expect(result.remoteConfirmed, isTrue);
      expect(domain.syncState.enabled, isFalse);
      expect(domain.syncState.accountId, isNull);
      expect(domain.syncSecrets.protectedAccess, isNull);
      expect(domain.syncSecrets.protectedRefresh, isNull);
      expect(domain.syncSecrets.protectedStatusProof, isNull);
      expect(domain.syncSecrets.protectedVaultRootKey, isNull);
      expect(domain.syncRoots[pending.rootId]!.role, 'detached');
      expect(domain.profiles[id]!.profileRevision, profile.profileRevision);
      expect(domain.credentials[profile.credentialId]!.protectedBytes, secret);
      expect(domain.settings.dataRevision, data);
      expect(domain.endpoints[profile.endpointId]!.acceptedKeyBytes, isNotNull);
      expect(session.closeCalls, 0);
      expect(h.owner.view.phase, SyncAuthPhase.disabled);
      expect(h.count('/v1/logout'), 1);
      expect(h.count('/v1/token/refresh'), 0);
    },
  );

  test(
    'clear logout refuses active checks before logout and SSH close',
    () async {
      final id = await h.local.feature.create(),
          session = await h.local.connected(id);
      h.local.feature.repository.state.checks['check'] = CheckRecord()
        ..profileId = id
        ..checkId = 'check'
        ..stages = [CheckStage()..state = 'checking'];
      await expectLater(
        h.lifecycle.disconnect(
          await h.lifecycle.preview(),
          choice: SyncLocalDataChoice.clear,
        ),
        throwsA(featureFailure(FailureCode.conflict)),
      );
      expect(h.owner.view.phase, SyncAuthPhase.signedIn);
      expect(session.closeCalls, 0);
      expect(h.http.requests, isEmpty);
    },
  );
  test('clear logout closes SSH then atomically deletes portable domain and sync copies', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    await h.local.remote([h.local.stored(id)], pending: true);
    final revision = h.local.feature.repository.state.settings.dataRevision;
    final result = await h.lifecycle.disconnect(
      await h.lifecycle.preview(),
      choice: SyncLocalDataChoice.clear,
    );
    final domain = h.local.feature.repository.state;
    expect(result.localCompleted, isTrue);
    expect(result.cacheReclaimed, isTrue);
    expect(session.closeCalls, 1);
    expect(domain.profiles, isEmpty);
    expect(domain.credentials, isEmpty);
    expect(domain.endpoints, isEmpty);
    expect(domain.syncRoots, isEmpty);
    expect(domain.syncObjects, isEmpty);
    expect(domain.settings.dataRevision, revision + 1);
    expect(domain.syncState.syncGeneration, 0);
  });

  test('offline server does not prevent local logout and reports no remote confirmation', () async {
    await h.local.feature.create();
    h.handler = (request) async {
      if (request.uri.path == '/v1/logout')
        throw StateError('synthetic offline');
      return null;
    };
    final result = await h.lifecycle.disconnect(await h.lifecycle.preview());
    expect(result.localCompleted, isTrue);
    expect(result.remoteConfirmed, isFalse);
    expect(h.local.feature.repository.state.syncState.enabled, isFalse);
    expect(h.local.feature.repository.state.profiles.length, 1);
    expect(h.count('/v1/logout'), 1);
  });

  test('stale preview rejects before stopping auth', () async {
    final id = await h.local.feature.create();
    final preview = await h.lifecycle.preview();
    final changed = await h.local.feature.profiles.updateProfile(
      h.local.feature.actors.ui,
      id,
      const ProfilePatch(displayName: 'later'),
      expectedRevision: 1,
      mutationId: 'later-preview',
    );
    expect(changed.ok, isTrue);
    await expectLater(
      h.lifecycle.disconnect(preview),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(h.owner.view.phase, SyncAuthPhase.signedIn);
    expect(
      h.local.feature.repository.state.syncSecrets.protectedAccess,
      isNotNull,
    );
    expect(h.http.requests, isEmpty);
  });

  test('final write failure preserves data and durable disconnect blocks restart restoration', () async {
    final id = await h.local.feature.create();
    await h.local.connected(id);
    final pending = await h.local.remote([h.local.stored(id)], pending: true);
    h.local.batches.afterClose = () async {
      h.local.feature.repository.failCommit = true;
    };
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(isA<OperationFailure>()),
    );
    final domain = h.local.feature.repository.state;
    expect(domain.profiles.keys, [id]);
    expect(domain.syncState.pendingRootId, pending.rootId);
    expect(domain.syncState.errorCode, syncDisconnectPending);
    expect(domain.syncSecrets.protectedAccess, isNull);
    expect(domain.syncSecrets.protectedVaultRootKey, isNull);
    expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
    expect(h.count('/v1/logout'), 0);
    h.local.batches.afterClose = null;
    await h.recreate();
    expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
    await expectLater(h.owner.accessToken(), throwsA(isA<OperationFailure>()));
    final result = await h.lifecycle.disconnect(await h.lifecycle.preview());
    expect(result.localCompleted, isTrue);
    expect(h.local.feature.repository.state.profiles.keys, [id]);
    expect(
      h.local.feature.repository.state.syncRoots[pending.rootId]!.role,
      'detached',
    );
  });

  test('lost local barrier write is fail-closed in memory and fresh preview can retry', () async {
    await h.local.feature.create();
    h.local.feature.repository.failCommit = true;
    await expectLater(
      h.lifecycle.disconnect(await h.lifecycle.preview()),
      throwsA(isA<OperationFailure>()),
    );
    expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
    await expectLater(h.owner.accessToken(), throwsA(isA<OperationFailure>()));
    expect(h.http.requests, isEmpty);
    final result = await h.lifecycle.disconnect(await h.lifecycle.preview());
    expect(result.localCompleted, isTrue);
  });

  test('status proof after login block distinguishes reset without access or refresh', () async {
    await h.local.feature.create();
    final pending = await h.local.remote([
      h.local.stored(h.local.feature.repository.state.profiles.keys.single),
    ], pending: true);
    await h.local.repository.blockAuthorization(
      h.local.repository.capture(),
      syncLoginRequired,
    );
    await h.recreate();
    h.status = 'vault_reset';
    expect(await h.owner.checkDeviceStatus(), SyncDeviceStatus.vaultReset);
    expect(h.owner.view.phase, SyncAuthPhase.vaultReset);
    expect(h.count('/v1/device-status'), 1);
    expect(h.count('/v1/token/refresh'), 0);
    expect(
      h.local.feature.repository.state.syncState.pendingRootId,
      pending.rootId,
    );
    expect(
      h.local.feature.repository.state.syncSecrets.protectedVaultRootKey,
      isNull,
    );
    expect(h.local.feature.repository.state.profiles.length, 1);
  });

  test(
    'proof active cannot silently restore revoked native data authority',
    () async {
      await h.local.repository.blockAuthorization(
        h.local.repository.capture(),
        syncDeviceRevoked,
      );
      await h.recreate();
      h.status = 'active';
      expect(await h.owner.checkDeviceStatus(), SyncDeviceStatus.active);
      expect(h.owner.view.phase, SyncAuthPhase.revoked);
      await expectLater(
        h.owner.accessToken(),
        throwsA(isA<OperationFailure>()),
      );
      expect(h.count('/v1/token/refresh'), 0);
    },
  );

  test('browser management carries only origin/devices and device list uses vetted projection', () async {
    h.devices.add({
      'id': h.local.fence.identity.deviceId,
      'name': 'My Windows',
      'platform': 'windows',
      'last_seen_at': 10,
    });
    final devices = await h.owner.listDevices();
    expect(devices.single.name, 'My Windows');
    await h.owner.openDeviceManagement();
    expect(
      h.browser.pages.single.$2.toString(),
      '${h.local.fence.identity.serviceOrigin}/devices',
    );
    expect(h.browser.pages.single.$2.hasQuery, isFalse);
    expect(
      h.browser.pages.single.$1.toString(),
      h.local.fence.identity.serviceOrigin,
    );
  });

  test('new account B rejects late A response and keeps old encrypted namespace detached', () async {
    final id = await h.local.feature.create();
    final pending = await h.local.remote([h.local.stored(id)], pending: true);
    final response = Completer<SyncHttpResponse>();
    h.handler = (request) async =>
        request.uri.path == '/v1/devices' ? response.future : null;
    final old = h.owner.listDevices();
    final failed = expectLater(old, throwsA(isA<SyncTransportCancelled>()));
    await featureTurns();
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    h.handler = null;
    await h.login(
      account: featureId(8200),
      vault: featureId(8201),
      device: featureId(8202),
    );
    response.complete(wire.jsonResponse({'devices': <Object?>[]}));
    await failed;
    final domain = h.local.feature.repository.state;
    expect(domain.syncState.accountId, h.nextAccount);
    expect(domain.syncState.vaultId, h.nextVault);
    expect(domain.syncRoots[pending.rootId]!.role, 'detached');
    expect(
      domain.syncRoots[pending.rootId]!.accountId,
      h.local.fence.identity.accountId,
    );
    expect(domain.profiles.keys, [id]);
  });

  test('service rebind saves new origin only after auth stop and never forwards old credentials there', () async {
    final next = SyncServiceOrigin('https://new-sync.example.test');
    await h.lifecycle.disconnect(await h.lifecycle.preview(nextOrigin: next));
    expect(
      h.local.feature.repository.state.syncState.serviceOrigin,
      next.value,
    );
    expect(h.http.requests.where((r) => r.uri.origin == next.value), isEmpty);
    expect(
      h.http.requests.single.uri.origin,
      h.local.fence.identity.serviceOrigin,
    );
    expect(h.http.requests.single.uri.path, '/v1/logout');
    expect(
      h.local.feature.repository.state.syncSecrets.protectedAccess,
      isNull,
    );
  });

  test('a previous detached set requires explicit resolution before detaching another set', () async {
    final id = await h.local.feature.create();
    final old = await h.local.remote([h.local.stored(id)], pending: true);
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    await h.login(
      account: featureId(8300),
      vault: featureId(8301),
      device: featureId(8302),
    );
    final fence = h.local.repository.capture(), root = featureId(8310);
    // Opaque reachability fixture: logout does not require decrypting old keys.
    await h.local.repository.stageRoot(
      fence,
      rootId: root,
      snapshotId: featureId(8311),
      revision: 1,
      sourceGeneration:
          h.local.feature.repository.state.syncState.syncGeneration,
      rootCiphertext: Uint8List(28),
      objects: const [],
      pending: true,
      commitId: featureId(8312),
    );
    final preview = await h.lifecycle.preview();
    expect(preview.requiresPreviousResolution, isTrue);
    await expectLater(
      h.lifecycle.disconnect(preview),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(h.owner.view.phase, SyncAuthPhase.signedIn);
    expect(
      h.local.feature.repository.state.syncRoots[old.rootId]!.role,
      'detached',
    );
    await h.lifecycle.disconnect(
      await h.lifecycle.preview(),
      discardPreviousDetached: true,
    );
    expect(h.local.feature.repository.state.syncRoots.keys, [root]);
    expect(h.local.feature.repository.state.syncRoots[root]!.role, 'detached');
    expect(h.local.feature.repository.state.profiles.keys, [id]);
  });

  test('explicit detached discard removes only old encrypted history and can reclaim while unbound', () async {
    final id = await h.local.feature.create();
    await h.local.remote([h.local.stored(id)], pending: true);
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    final preview = await h.lifecycle.previewDetached();
    expect(preview.count, 1);
    expect(preview.accountId, h.local.fence.identity.accountId);
    expect(await h.lifecycle.discardDetached(preview), isTrue);
    final domain = h.local.feature.repository.state;
    expect(domain.syncRoots, isEmpty);
    expect(domain.syncObjects, isEmpty);
    expect(domain.profiles.keys, [id]);
    expect(domain.credentials.length, 1);
    expect(await h.lifecycle.reclaimCache(), isTrue);
  });

  test(
    'late status proof response from A cannot reset newly bound B',
    () async {
      final response = Completer<SyncHttpResponse>();
      h.handler = (request) async =>
          request.uri.path == '/v1/device-status' ? response.future : null;
      final old = h.owner.checkDeviceStatus();
      final cancelled = expectLater(
        old,
        throwsA(isA<SyncTransportCancelled>()),
      );
      await featureTurns();
      await h.lifecycle.disconnect(await h.lifecycle.preview());
      h.handler = null;
      await h.login(
        account: featureId(8400),
        vault: featureId(8401),
        device: featureId(8402),
      );
      final before = h
          .local
          .feature
          .repository
          .state
          .syncSecrets
          .protectedAccess!
          .toList();
      response.complete(wire.jsonResponse({'status': 'vault_reset'}));
      await cancelled;
      expect(h.owner.view.phase, SyncAuthPhase.signedIn);
      expect(
        h.local.feature.repository.state.syncState.accountId,
        featureId(8400),
      );
      expect(
        h.local.feature.repository.state.syncSecrets.protectedAccess,
        before,
      );
    },
  );

  test(
    'late rotating refresh cannot restore secrets after confirmed logout',
    () async {
      final response = Completer<SyncHttpResponse>();
      h.handler = (request) async =>
          request.uri.path == '/v1/token/refresh' ? response.future : null;
      final refresh = h.owner.accessToken();
      final cancelled = expectLater(
        refresh,
        throwsA(isA<SyncTransportCancelled>()),
      );
      await featureTurns();
      expect(
        h.local.feature.repository.state.syncState.errorCode,
        syncRefreshInFlight,
      );
      await h.lifecycle.disconnect(await h.lifecycle.preview());
      response.complete(
        wire.jsonResponse({
          'access_token': wire.token(5),
          'refresh_token': wire.token(6),
          'expires_in': 900,
        }),
      );
      await cancelled;
      expect(h.local.feature.repository.state.syncState.enabled, isFalse);
      expect(
        h.local.feature.repository.state.syncSecrets.protectedAccess,
        isNull,
      );
      expect(
        h.local.feature.repository.state.syncSecrets.protectedRefresh,
        isNull,
      );
    },
  );

  test(
    'pause at barrier write prevents mutation and retry remains explicit',
    () async {
      await h.local.feature.create();
      h.local.feature.repository.beforeWrite = () async => h.owner.pause();
      await expectLater(
        h.lifecycle.disconnect(await h.lifecycle.preview()),
        throwsA(isA<OperationFailure>()),
      );
      expect(
        h.local.feature.repository.state.syncSecrets.protectedAccess,
        isNotNull,
      );
      expect(h.local.feature.repository.state.profiles.length, 1);
      h.local.feature.repository.beforeWrite = null;
      await h.owner.resume();
      expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
      expect(h.http.requests, isEmpty);
      expect(
        (await h.lifecycle.disconnect(await h.lifecycle.preview()))
            .localCompleted,
        isTrue,
      );
    },
  );

  test('partial final transaction rolls back roots trust credentials and domain together', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    final root = await h.local.remote([h.local.stored(id)], pending: true);
    h.local.batches.afterClose = () async =>
        h.local.feature.repository.failAfterWrite = 3;
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(isA<OperationFailure>()),
    );
    final domain = h.local.feature.repository.state;
    expect(domain.profiles.keys, [id]);
    expect(domain.credentials.length, 1);
    expect(domain.endpoints.length, 1);
    expect(domain.syncState.pendingRootId, root.rootId);
    expect(domain.syncRoots[root.rootId]!.role, 'pending');
    expect(domain.syncState.errorCode, syncDisconnectPending);
    expect(session.closeCalls, 1);
    h.local.feature.repository.failAfterWrite = null;
  });

  test('new local profile after SSH close aborts clear without dropping either profile', () async {
    final id = await h.local.feature.create();
    await h.local.connected(id);
    String? second;
    h.local.batches.afterClose = () async =>
        second = await h.local.feature.create(host: 'new.invalid');
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(h.local.feature.repository.state.profiles.keys.toSet(), {
      id,
      second,
    });
    expect(
      h.local.feature.repository.state.syncState.errorCode,
      syncDisconnectPending,
    );
  });

  test('counter preflight rejects clear before stopping auth but keep logout still works', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    h.local.feature.repository.state.settings.dataRevision = syncMaxInteger;
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(featureFailure(FailureCode.resourceExhausted)),
    );
    expect(h.owner.view.phase, SyncAuthPhase.signedIn);
    expect(session.closeCalls, 0);
    expect(
      (await h.lifecycle.disconnect(await h.lifecycle.preview()))
          .localCompleted,
      isTrue,
    );
    expect(h.local.feature.repository.state.profiles.keys, [id]);
  });

  test('close failure quarantines and preserves saved state, keep decision remains possible', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    session.failClose = true;
    await expectLater(
      h.lifecycle.disconnect(
        await h.lifecycle.preview(),
        choice: SyncLocalDataChoice.clear,
      ),
      throwsA(featureFailure(FailureCode.cleanupRequired)),
    );
    expect(h.local.feature.repository.state.profiles.keys, [id]);
    expect(
      h.local.feature.connections.isQuarantined(
        h.local.feature.repository.state.profiles[id]!.endpointId,
      ),
      isTrue,
    );
    expect(
      (await h.lifecycle.disconnect(await h.lifecycle.preview()))
          .localCompleted,
      isTrue,
    );
    expect(h.local.feature.repository.state.profiles.keys, [id]);
  });

  test('logout is single flight while owned SSH cleanup is waiting', () async {
    final id = await h.local.feature.create(),
        session = await h.local.connected(id);
    session.holdClose = Completer<void>();
    final preview = await h.lifecycle.preview();
    final active = h.lifecycle.disconnect(
      preview,
      choice: SyncLocalDataChoice.clear,
    );
    await featureTurns();
    expect(h.lifecycle.busy, isTrue);
    expect(
      h.local.feature.repository.state.syncSecrets.protectedAccess,
      isNull,
    );
    await expectLater(
      h.lifecycle.disconnect(preview),
      throwsA(featureFailure(FailureCode.resourceExhausted)),
    );
    expect(h.count('/v1/logout'), 0);
    session.holdClose!.complete();
    expect((await active).localCompleted, isTrue);
    expect(h.count('/v1/logout'), 1);
  });

  test('own revoke uses captured device endpoint without refreshing or deleting kept local data', () async {
    final id = await h.local.feature.create();
    final result = await h.lifecycle.disconnect(
      await h.lifecycle.preview(),
      revokeSelf: true,
    );
    expect(result.remoteConfirmed, isTrue);
    expect(h.count('/v1/devices/${h.local.fence.identity.deviceId}/revoke'), 1);
    expect(h.count('/v1/logout'), 0);
    expect(h.count('/v1/token/refresh'), 0);
    expect(h.local.feature.repository.state.profiles.keys, [id]);
  });

  test('cache failure after local commit is reported and unbound cleanup can be retried', () async {
    final id = await h.local.feature.create();
    await h.local.remote([h.local.stored(id)], pending: true);
    h.local.feature.repository.beforeWrite = () async {
      if (!h.local.feature.repository.state.syncState.enabled)
        throw StateError('synthetic GC refusal');
    };
    final result = await h.lifecycle.disconnect(
      await h.lifecycle.preview(),
      choice: SyncLocalDataChoice.clear,
    );
    expect(result.localCompleted, isTrue);
    expect(result.cacheReclaimed, isFalse);
    expect(h.local.feature.repository.state.profiles, isEmpty);
    expect(h.local.feature.repository.state.syncObjects, isNotEmpty);
    h.local.feature.repository.beforeWrite = null;
    expect(await h.lifecycle.reclaimCache(), isTrue);
    expect(h.local.feature.repository.state.syncObjects, isEmpty);
  });

  test(
    'new service login sends no old bearer or proof to its origin',
    () async {
      final next = SyncServiceOrigin('https://new-sync.example.test');
      await h.lifecycle.disconnect(await h.lifecycle.preview(nextOrigin: next));
      await h.login(
        origin: next,
        account: featureId(8500),
        vault: featureId(8501),
        device: featureId(8502),
      );
      final requests = h.http.requests
          .where((r) => r.uri.origin == next.value)
          .toList();
      expect(requests.map((r) => r.uri.path), [
        '/v1/device-authorizations',
        '/v1/device-token',
      ]);
      for (final request in requests) {
        expect(
          request.headers.keys.map((key) => key.toLowerCase()),
          isNot(contains('authorization')),
        );
      }
      expect(
        h.local.feature.repository.state.syncState.serviceOrigin,
        next.value,
      );
      expect(
        h.local.feature.repository.state.syncSecrets.protectedVaultRootKey,
        isNull,
      );
    },
  );
  test('restored disconnect marker cannot be cleared by a proof-only status action', () async {
    await h.local.repository.blockAuthorization(
      h.local.repository.capture(),
      syncDisconnectPending,
    );
    await h.recreate();
    h.status = 'revoked';
    await expectLater(
      h.owner.checkDeviceStatus(),
      throwsA(featureFailure(FailureCode.conflict)),
    );
    expect(
      h.local.feature.repository.state.syncState.errorCode,
      syncDisconnectPending,
    );
    expect(h.owner.view.phase, SyncAuthPhase.disconnectRequired);
    expect(h.count('/v1/device-status'), 0);
  });

  test('metadata-only logout never relies on a free-space probe', () async {
    await h.local.feature.create();
    var probes = 0;
    h.local.probe = () async {
      probes++;
      throw StateError('synthetic unknown free space');
    };
    expect(
      (await h.lifecycle.disconnect(await h.lifecycle.preview()))
          .localCompleted,
      isTrue,
    );
    expect(probes, 0);
  });

  test('management of an unconfirmed former device can open its old service after rebind', () async {
    final old = SyncServiceOrigin(h.local.fence.identity.serviceOrigin);
    final next = SyncServiceOrigin('https://new-sync.example.test');
    await h.lifecycle.disconnect(await h.lifecycle.preview(nextOrigin: next));
    await h.owner.openDeviceManagement(service: old);
    expect(h.browser.pages.single.$1.toString(), old.value);
    expect(h.browser.pages.single.$2.toString(), '${old.value}/devices');
    expect(
      h.local.feature.repository.state.syncState.serviceOrigin,
      next.value,
    );
  });
  test('reset recovery uses a new vault key and still requires explicit local import consent', () async {
    final id = await h.local.feature.create();
    final old = await h.local.remote([h.local.stored(id)], pending: true);
    h.status = 'vault_reset';
    await h.owner.checkDeviceStatus();
    expect(h.owner.view.phase, SyncAuthPhase.vaultReset);
    await h.lifecycle.disconnect(await h.lifecycle.preview());
    await h.login(vault: featureId(8601), device: featureId(8602));
    expect(
      h.local.feature.repository.state.syncSecrets.protectedVaultRootKey,
      isNull,
    );
    final transfer = SyncCredentialTransfer(
      repository: h.local.feature.repository,
      secrets: h.local.secrets,
      inspector: h.local.transfer.inspector,
      access: h.owner,
    );
    final apply = SyncApply(
      repository: h.local.repository,
      transfer: transfer,
      gate: h.local.feature.gate,
      actor: h.local.feature.actors.owner,
      connections: h.local.batches,
      newId: h.local.feature.newId,
      utcNow: h.local.feature.clock.now,
    );
    final cycle = h.owner.configureCycle(
      transfer: transfer,
      apply: apply,
      newId: h.local.feature.newId,
      utcNow: h.local.feature.clock.now,
      schedule: h.local.feature.clock.schedule,
      monotonicMicros: () => h.local.feature.clock.elapsed.inMicroseconds,
    );
    await h.owner.vault.inspect();
    await featureTurns(100);
    expect(h.owner.vault.view.phase, SyncVaultPhase.ready);
    expect(cycle.view.phase, SyncCyclePhase.consent);
    expect(
      h.local.feature.repository.state.syncRoots[old.rootId]!.role,
      'detached',
    );
    expect(
      h.local.feature.repository.state.syncRoots[old.rootId]!.vaultId,
      h.local.fence.identity.vaultId,
    );
    expect(h.local.feature.repository.state.syncState.vaultId, featureId(8601));
    expect(h.local.feature.repository.state.profiles.keys, [id]);
    expect(h.count('/v1/vault/uploads'), 0);
  });

  test('response invalidation after committed clear does not report a rolled-back logout', () async {
    await h.local.feature.create();
    final subscription = h.local.feature.repository.domainChanges.listen((_) {
      if (!h.local.feature.repository.state.syncState.enabled)
        h.local.feature.running = false;
    });
    addTearDown(subscription.cancel);
    final result = await h.lifecycle.disconnect(
      await h.lifecycle.preview(),
      choice: SyncLocalDataChoice.clear,
    );
    expect(result.localCompleted, isTrue);
    expect(result.remoteConfirmed, isFalse);
    expect(h.local.feature.repository.state.syncState.enabled, isFalse);
    expect(h.local.feature.repository.state.profiles, isEmpty);
    expect(
      h.local.feature.repository.state.syncSecrets.protectedAccess,
      isNull,
    );
    expect(h.owner.view.phase, SyncAuthPhase.disabled);
  });
  test('public device page acknowledgement survives ordinary pause but rejects changed identity', () async {
    h.browser.onOpen = () => h.owner.pause();
    await h.owner.openDeviceManagement();
    expect(h.owner.view.phase, SyncAuthPhase.paused);
    expect(h.browser.pages.single.$2.path, '/devices');
    await h.owner.resume();
    h.browser.onOpen = () async {
      await h.lifecycle.disconnect(await h.lifecycle.preview());
    };
    await expectLater(
      h.owner.openDeviceManagement(),
      throwsA(isA<SyncTransportCancelled>()),
    );
    expect(h.local.feature.repository.state.syncState.enabled, isFalse);
  });
}
