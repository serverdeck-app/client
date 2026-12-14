import 'dart:typed_data';

import 'package:serverdeck/operations/change_feed.dart';
import 'package:serverdeck/runtime/owned_work.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/operations/operation_store.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/domain_repository.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';

void main() {
  late MemoryDomainRepository db;
  final p = featureId(1),
      c = featureId(2),
      client = featureId(3),
      id = featureId(4);
  const now = 1700000000000;
  late int observations, domain;
  Future<void> start({bool os = false}) => db.write((r) {
    final record = CheckRecord()
      ..checkId = os ? featureId(5) : id
      ..clientId = client
      ..profileId = p
      ..cardId = os ? null : c
      ..expectedRevision = os ? null : 1
      ..createdAt = now - 10;
    r.appendCheck(
      record,
      CheckStage()
        ..state = 'checking'
        ..at = record.createdAt
        ..protectedFacts = [1, 2, 3],
    );
  });
  setUp(() async {
    db = MemoryDomainRepository()..now = () => now;
    db.state.profiles[p] = Profile()
      ..profileId = p
      ..endpointId = 'address';
    db.state.endpoints['address'] = EndpointTrust()
      ..endpointId = 'address'
      ..acceptedFingerprint = 'old';
    db.state.softwareCards[c] = SoftwareCardRecord()
      ..profileId = p
      ..softwareId = c;
    db.state.grants[client] = McpGrant()..clientId = client;
    db.state.settings.mcpEnabled = true;
    observations = domain = 0;
    db.observationChanges.listen((_) {
      observations++;
    });
    db.domainChanges.listen((_) {
      domain++;
    });
  });
  tearDown(() => db.disposeNotifications());
  Future<Uint8List> mask(Uint8List data, String _) async =>
      Uint8List.fromList(data);
  int clock = now;
  OperationStore store() => OperationStore(
    repository: db,
    utcNow: () => clock,
    newId: () => featureId(88),
    protect: mask,
    unprotect: mask,
  );
  test(
    'startup, sweep and history retention use exact terminal boundaries',
    () async {
      clock = now;
      db.state.grants[client]!.expiresAt = now + 10000000;
      final initial = store();
      await initial.initialize();
      await start();
      initial.dispose();
      clock = now - 10 + 7200000 - 1;
      final reopened = store();
      addTearDown(reopened.dispose);
      await reopened.initialize();
      expect(db.read((r) => r.updateCheck(id)!.endedAt), isNull);
      clock++;
      await reopened.sweepChecks();
      expect(
        db.read((r) => r.updateCheck(id)!.stages.last.blockedReason),
        'REPORT_TIMEOUT',
      );
      await start(os: true);
      reopened.dispose();
      final restarted = store();
      addTearDown(restarted.dispose);
      await restarted.initialize();
      expect(db.read((r) => r.updateCheck(featureId(5))!.endedAt), clock);
      clock += OperationStore.retentionMs;
      await restarted.prune();
      expect(db.read((r) => r.checkCount()), 0);
      expect(db.read((r) => r.observationCount()), 2);
      db.state.security = SecurityState();
      final lost = store();
      addTearDown(lost.dispose);
      await expectLater(lost.initialize(), throwsA(isA<OperationException>()));
      expect(db.state.security.operationKeyId, isNull);
    },
  );
  test('grant expiry closes checks even after pipe EOF', () async {
    final h = FeatureHarness();
    addTearDown(h.dispose);
    final target = await h.create();
    final grant = await issueOperationGrant(h);
    await h.repository.write((r) {
      final check = CheckRecord()
        ..profileId = target
        ..clientId = grant
        ..checkId = id
        ..createdAt = h.clock.now();
      r.appendCheck(
        check,
        CheckStage()
          ..state = 'checking'
          ..at = h.clock.now()
          ..protectedFacts = [1],
      );
    });
    h.clock.utc = h.repository.state.grants[grant]!.expiresAt;
    await h.grants.expireClient(grant, 1);
    await featureTurns();
    expect(
      h.repository.read((r) => r.updateCheck(id)!.stages.last.blockedReason),
      'CANCELLED',
    );
  });
  test('stale security writes do not roll back history cursors', () async {
    await start();
    await db.write((r) {
      final prior = r.security;
      r.blockCheck(r.updateCheck(id)!, 'CANCELLED', at: now);
      r.putSecurity(prior..operationSequence = 2);
    });
    expect(db.read((r) => r.security.checkSequence), 2);
    expect(db.read((r) => r.security.operationSequence), 2);
  });
  test(
    'observation-only commit publishes once, rollback leaves no check or event',
    () async {
      db.failCommit = true;
      await expectLater(start(), throwsStateError);
      await featureTurns();
      expect(db.read((r) => r.checkCount()), 0);
      expect(db.read((r) => r.latestObservation(p, c)), isNull);
      expect(observations, 0);
      await start();
      await featureTurns();
      expect(domain, 0);
      expect(observations, 1);
      expect(db.read((r) => r.security.checkSequence), 1);
      db.read((r) => r.updateCheck(id)!).stages.single.protectedFacts[0] = 42;
      expect(db.read((r) => r.latestObservation(p, c)!.protectedFacts), [
        1,
        2,
        3,
      ]);
      expect(db.read((r) => r.updateCheck(id)!.stages.single.protectedFacts), [
        1,
        2,
        3,
      ]);
    },
  );
  for (final change in ['address', 'revision', 'key']) {
    test(
      '$change invalidates card and OS atomically without erasing history',
      () async {
        await start();
        await start(os: true);
        Future<void> changeTarget() => db.write((r) {
          if (change == 'key') {
            r.putEndpoint(r.endpoint('address')!..acceptedFingerprint = 'new');
          } else {
            final profile = r.profile(p)!;
            if (change == 'address') {
              profile.username = 'other';
            } else {
              profile.connectionRevision++;
            }
            r.putProfile(profile);
          }
        });
        db.failCommit = true;
        await expectLater(changeTarget(), throwsStateError);
        expect(db.read((r) => r.updateChecks(activeOnly: true)), hasLength(2));
        await changeTarget();
        await featureTurns();
        expect(observations, 3);
        final snapshots = db.read((r) => r.observations(p));
        if (change == 'revision') {
          expect(snapshots, hasLength(2));
          expect(
            snapshots.map((s) => s.blockedReason),
            everyElement('TARGET_CHANGED'),
          );
        } else {
          expect(snapshots, isEmpty);
        }
        final checks = db.read((r) => r.updateChecks(profileId: p));
        expect(checks, hasLength(2));
        for (final check in checks) {
          expect(check.endedAt, now);
          expect(check.stages.last.blockedReason, 'TARGET_CHANGED');
          expect(check.stages.first.state, 'checking');
        }
      },
    );
  }
  test('password rotation keeps a completed card snapshot after history expiry and stops the live OS check', () async {
    final h = FeatureHarness();
    addTearDown(h.dispose);
    final target = await h.create();
    h.repository.state.softwareCards[c] = SoftwareCardRecord()
      ..profileId = target
      ..softwareId = c;
    await h.repository.write((r) {
      final old = CheckRecord()
        ..profileId = target
        ..clientId = client
        ..checkId = id
        ..cardId = c
        ..expectedRevision = 1
        ..createdAt = now - OperationStore.retentionMs - 1;
      r.appendCheck(
        old,
        CheckStage()
          ..state = 'checking'
          ..at = old.createdAt
          ..protectedFacts = [1],
      );
      r.appendCheck(
        old,
        CheckStage()
          ..state = 'unchanged'
          ..at = old.createdAt + 1
          ..protectedFacts = [2],
      );
      r.pruneChecks(now - OperationStore.retentionMs);
      r.appendCheck(
        CheckRecord()
          ..checkId = featureId(9)
          ..profileId = target
          ..clientId = client
          ..createdAt = now,
        CheckStage()
          ..state = 'checking'
          ..at = now
          ..protectedFacts = [3],
      );
    });
    final updated = await h.profiles.updateProfile(
      h.actors.ui,
      target,
      ProfilePatch(authentication: PasswordInput('synthetic-new')),
      expectedRevision: 1,
      mutationId: h.newId(),
    );
    expect(updated.ok, isTrue);
    h.repository.read((r) {
      expect(r.updateCheck(id), isNull);
      expect(r.latestObservation(target, c)!.state, 'unchanged');
      expect(r.latestObservation(target, c)!.protectedFacts, [2]);
      expect(
        r.latestObservation(target, null)!.blockedReason,
        'TARGET_CHANGED',
      );
      expect(r.updateChecks(activeOnly: true), isEmpty);
    });
  });
  for (final action in ['rotate', 'revoke', 'disable', 'rollback']) {
    test(
      '$action closes live reports, keeps the final observation past history expiry',
      () async {
        await start();
        await db.write((r) {
          switch (action) {
            case 'rotate':
              r.putGrant(r.grant(client)!..grantVersion = 2);
            case 'revoke':
              r.putGrant(r.grant(client)!..revokedAt = now);
            case 'disable':
              r.putSettings(r.settings..mcpEnabled = false);
            default:
              r.putSecurity(r.security..authorizationEpoch = 2);
          }
        });
        expect(
          db.read((r) => r.updateCheck(id)!.stages.last.blockedReason),
          'CANCELLED',
        );
        expect(db.read((r) => r.security.checkSequence), 2);
        expect(await db.write((r) => r.pruneChecks(now - 1)), 0);
        expect(await db.write((r) => r.pruneChecks(now)), 1);
        expect(
          db.read((r) => r.latestObservation(p, c)!.blockedReason),
          'CANCELLED',
        );
        await db.write((r) => r.deleteProfile(p));
        expect(db.read((r) => r.observations(p)), isEmpty);
      },
    );
  }
  test('an expired check UUID reused on OS is independent of the old card snapshot', () async {
    await start();
    await db.write((r) {
      r.blockCheck(r.updateCheck(id)!, 'OFFLINE', at: now);
      r.pruneChecks(now);
    });
    await db.write((r) {
      r.appendCheck(
        CheckRecord()
          ..profileId = p
          ..clientId = client
          ..checkId = id
          ..createdAt = now + OperationStore.retentionMs,
        CheckStage()
          ..state = 'checking'
          ..at = now + OperationStore.retentionMs
          ..protectedFacts = [4],
      );
    });
    await db.write((r) => r.deleteSoftwareCard(c));
    expect(db.read((r) => r.latestObservation(p, c)), isNull);
    expect(db.read((r) => r.updateCheck(id)!.endedAt), isNull);
    expect(db.read((r) => r.latestObservation(p, null)!.state), 'checking');
  });
  test('active card check prevents deletion before SSH close', () async {
    final h = FeatureHarness();
    addTearDown(h.dispose);
    final target = await h.create();
    final connection = await h.connect(target);
    h.repository.state.softwareCards[c] = SoftwareCardRecord()
      ..softwareId = c
      ..profileId = target;
    await h.repository.write(
      (r) => r.appendCheck(
        CheckRecord()
          ..profileId = target
          ..cardId = c
          ..checkId = id
          ..clientId = client
          ..expectedRevision = 1,
        CheckStage()
          ..state = 'checking'
          ..protectedFacts = [1],
      ),
    );
    final result = await h.profiles.deleteProfile(
      h.actors.ui,
      target,
      expectedRevision: 1,
      confirmed: true,
    );
    expect(result.error?.code, FailureCode.conflict);
    expect(connection.closeCalls, 0);
    expect(h.repository.read((r) => r.latestObservation(target, c)), isNotNull);
  });
  for (final delete in [false, true]) {
    test(
      'external card mutation removes only its observation and stops its check ($delete)',
      () async {
        await start();
        await start(os: true);
        await db.write((r) {
          if (delete) {
            r.deleteSoftwareCard(c);
          } else {
            r.putSoftwareCard(r.softwareCard(c)!..revision = 2);
          }
        });
        expect(
          db.read((r) => r.updateCheck(id)!.stages.last.blockedReason),
          delete ? 'CARD_DELETED' : 'CONFLICT',
        );
        expect(db.read((r) => r.latestObservation(p, c)), isNull);
        expect(db.read((r) => r.latestObservation(p, null)), isNotNull);
        expect(db.read((r) => r.updateChecks(activeOnly: true)), hasLength(1));
        await expectLater(
          db.write((r) => r.deleteProfile(p)),
          throwsA(featureFailure(FailureCode.conflict)),
        );
        expect(db.read((r) => r.profile(p)), isNotNull);
        expect(db.read((r) => r.checkCount()), 2);
        await db.write((r) => r.cancelChecks(at: now));
        await db.write((r) => r.deleteProfile(p));
        expect(db.read((r) => r.checkCount()), 0);
      },
    );
  }

  test('projection deltas carry explicit reset, filter exit, replacement and insertion', () async {
    final s = store();
    await s.initialize();
    addTearDown(s.dispose);
    final timer = FeatureClock();
    final feed = ChangeFeed(s, 'epoch', timer.monotonic, timer.schedule, []);
    addTearDown(feed.dispose);
    const view = {'view': 'software'};
    final grant = (client, 1);
    final rows = [
      {
        'profileId': p,
        'cardId': c,
        'name': 'A',
        'version': '1',
        'observation': {'healthStatus': 'unknown'},
      },
      {'profileId': p, 'cardId': id, 'name': 'B'},
    ];
    final rev = feed.publish(grant, view, rows);
    expect(feed.diff(grant, view, rev, rows), isEmpty);
    feed.changed();
    final result = feed.diff(grant, view, rev, [
      {
        ...rows.first,
        'version': null,
        'observation': {'healthStatus': 'healthy'},
      },
      {'profileId': p, 'cardId': client, 'name': 'new'},
    ]);
    expect(result.first, {
      'profileId': p,
      'cardId': c,
      'version': null,
      'observation': {'healthStatus': 'healthy'},
    });
    expect(result.last, {'profileId': p, 'cardId': id, 'deleted': true});
    expect(result[1], {'profileId': p, 'cardId': client, 'name': 'new'});
    expect(
      () => feed.diff((client, 2), view, rev, rows),
      throwsA(
        isA<OperationException>().having(
          (e) => e.code,
          'code',
          'INVALID_CURSOR',
        ),
      ),
    );
    for (int n = 0; n < 4096; n++) {
      feed.changed();
    }
    expect(
      () => feed.diff(grant, view, rev, rows),
      throwsA(
        isA<OperationException>().having((e) => e.code, 'code', 'HISTORY_GAP'),
      ),
    );
    final current = feed.publish(grant, view, rows);
    timer.advance(const Duration(minutes: 10));
    expect(
      () => feed.diff(grant, view, current, rows),
      throwsA(isA<OperationException>()),
    );
  });
  test('wait subscribes at position and releases on cancellation, revoke and deadline', () async {
    final s = store();
    await s.initialize();
    addTearDown(s.dispose);
    final timer = FeatureClock();
    final feed = ChangeFeed(s, 'epoch', timer.monotonic, timer.schedule, []);
    addTearDown(feed.dispose);
    final signal = WorkCancellation();
    Future<void> wait(int position) =>
        feed.wait(client, position, const Duration(seconds: 1), signal);
    feed.changed();
    await wait(0);
    final pending = wait(1);
    expect(feed.waiters, 1);
    feed.invalidate(client);
    await pending;
    expect(feed.waiters, 0);
    final timeout = wait(1);
    timer.advance(const Duration(seconds: 1));
    await timeout;
    final cancelled = wait(1);
    signal.cancel();
    await cancelled;
    expect(feed.waiters, 0);
  });
}
