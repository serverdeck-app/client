import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/profiles/catalog_commands.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/profiles/credential_input.dart';
import 'package:serverdeck/runtime/owned_work.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/sync/sync_json.dart';

import '../fixtures/catalog.dart';
import '../fixtures/profile_harness.dart';

final class ImportPort
    implements PlatformCatalogImportPort, PlatformImportKeyPort {
  final keyResult = Completer<Uint8List?>();
  WorkCancellation? keyRequest;
  @override
  Future<Uint8List?> pickImportKey(WorkCancellation cancellation) {
    keyRequest = cancellation;
    return keyResult.future;
  }

  Completer<CatalogImportInput?>? delayed;
  Uint8List bytes = CatalogFixture().csv(2);
  @override
  bool get supportsPutty => false;
  @override
  Future<CatalogImportInput?> readCatalogImport(
    CatalogImportSource source,
    WorkCancellation cancellation,
  ) async {
    if (delayed case final pending?) return pending.future;
    return CatalogImportFile(Uint8List.fromList(bytes));
  }

  void setRows(String text) =>
      bytes = utf8.encode('displayName,host,port,username\n$text');
}

void main() {
  late ProfileHarness h;
  late ImportPort port;
  late CatalogOwner owner;
  late ImportController wizard;
  setUp(() {
    h = ProfileHarness();
    port = ImportPort();
    owner = CatalogOwner(h.owner, importPort: port);
    addTearDown(h.dispose);
    addTearDown(owner.dispose);
  });
  Future<void> start() async {
    wizard = await owner.openImport(h.actors.ui);
    await wizard.load(CatalogImportSource.csv);
  }

  test('cancel returns while drain waits for physical cleanup of a late picker result', () async {
    final lateResult = port.delayed = Completer<CatalogImportInput?>();
    wizard = await owner.openImport(h.actors.ui);
    final load = wizard.load(CatalogImportSource.csv);
    await Future<void>.delayed(Duration.zero);
    await owner.stopAdmission();
    await owner.cancelPending();
    await load;
    var drained = false;
    final waiting = owner.drain().whenComplete(() => drained = true);
    await Future<void>.delayed(Duration.zero);
    expect(drained, isFalse);
    lateResult.complete(CatalogImportFile(port.bytes));
    await waiting;
    expect(port.bytes.every((v) => v == 0), isTrue);
    expect(wizard.rows, isEmpty);
    expect(h.repository.state.profiles, isEmpty);
  });

  Future<void> save() async {
    wizard.confirmation(AuthKind.password);
    await wizard.commit(PasswordInput('synthetic-only'));
  }

  test(
    'rejected inputs never acquire login defaults from a group or the form',
    () async {
      port.setRows(
        'invalidPort,box,0,ops\ninvalidUser,box,22,bad user\nblank,box,,',
      );
      final actor = h.actors.ui;
      final group = await owner.changeCatalog(
        actor,
        (await owner.readCatalog(actor)).request(),
        const SaveGroup(name: 'project', username: 'deploy', port: 2200),
      );
      await start();
      wizard.place(group.value!.entityId, {});
      expect(wizard.rows[0].address, 'ops@box:…');
      expect(wizard.rows[1].address, '…@box:22');
      expect(wizard.rows[2].address, 'deploy@box:2200');
      wizard.editDefaults(username: 'operator', port: '2022');
      expect(wizard.rows[0].port, isNull);
      expect(wizard.rows[1].username, isNull);
      expect(wizard.rows[2].address, 'operator@box:2022');
    },
  );

  test('normalize address and port but preserve user case; resolve missing fields only', () async {
    await h.create(host: 'SERVER.test.');
    port.setRows(
      'old,server.test,,Root\nother,server.test,,root\nnew,[2001:db8::1],,\ntwin,2001:0db8::1,22,deploy\ninvalid,server.test,0,ops',
    );
    await start();
    expect(wizard.rows.map((r) => r.state), [
      RowState.duplicate,
      RowState.ready,
      RowState.missing,
      RowState.ready,
      RowState.invalid,
    ]);
    wizard.select(4, true);
    wizard.editDefaults(username: 'deploy', port: '');
    expect(wizard.rows[2].username, 'deploy');
    expect(wizard.rows[3].state, RowState.duplicate);
    expect(wizard.selected, isEmpty);
    expect(wizard.message, isNotNull);
    wizard.editRow(3, username: 'Root', port: '2222');
    expect(wizard.rows[2].port, 2222);
    expect(wizard.rows[3].state, RowState.ready);
  });

  test(
    '32 of 500 with an explicit placement commit once and remain blocked',
    () async {
      port.bytes = CatalogFixture().csv(500);
      final actor = h.actors.ui;
      final created = await owner.changeCatalog(
        actor,
        (await owner.readCatalog(actor)).request(),
        const SaveGroup(name: 'project'),
      );
      final group = created.value!.entityId;
      await start();
      expect(wizard.rows.length, 500);
      expect(wizard.selected, isEmpty);
      expect(wizard.canConfirm, isFalse);
      wizard.place(group, {});
      for (var i = 1; i <= 33; i++) {
        wizard.select(i, true);
      }
      expect(wizard.selected.length, 32);
      final count = h.repository.committedWrites;
      final generation = h.repository.state.syncState.syncGeneration;
      wizard.confirmation(AuthKind.password);
      final first = wizard.commit(PasswordInput('synthetic-only'));
      final extra = PasswordInput('unused');
      await wizard.commit(extra);
      expect(() => extra.password, throwsStateError);
      await first;
      expect(wizard.imported.length, 32);
      expect(h.repository.committedWrites, count + 1);
      expect(h.repository.state.syncState.syncGeneration, generation + 1);
      expect(
        h.repository.state.profiles.values.every(
          (p) => p.syncAutoBlocked && !p.allowClassicalSsh,
        ),
        isTrue,
      );
      expect(
        h.repository.state.endpoints.values.every(
          (e) => e.acceptedFingerprint == null,
        ),
        isTrue,
      );
      expect(h.protector.purposes.toSet().length, 32);
      expect(
        (await owner.readCatalog(actor)).catalog.members.values
            .every((m) => m.groupId == group),
        isTrue,
      );
      expect(
        wizard.rows.where((r) => r.state == RowState.duplicate).length,
        32,
      );
      expect(wizard.selected, isEmpty);
      expect(h.connections.views, isEmpty);
    },
  );

  test(
    'shared endpoint uses distinct credentials and a single trust reference',
    () async {
      port.setRows('one,host.test,22,ops\ntwo,HOST.TEST.,22,deploy');
      await start();
      wizard.select(1, true);
      wizard.select(2, true);
      await save();
      expect(h.repository.state.endpoints.values.single.profileRefCount, 2);
      expect(h.repository.state.credentials.length, 2);
      expect(h.repository.state.profiles.length, 2);
    },
  );

  for (final existing in [968, 969]) {
    test('1000-profile quota with $existing existing records', () async {
      for (int i = 0; i < existing; i++) {
        final id = fixtureId(i + 5000);
        h.repository.state.profiles[id] = Profile()
          ..profileId = id
          ..normalizedHost = 'host-$i.test'
          ..username = 'deploy';
      }
      port.bytes = CatalogFixture().csv(32);
      await start();
      for (int i = 1; i <= 32; i++) {
        wizard.select(i, true);
      }
      expect(wizard.selected.length, 1000 - existing);
      await save();
      expect(h.repository.state.profiles.length, 1000);
      expect(wizard.canConfirm, isFalse);
    });
  }

  for (final failure in [
    'protect',
    'cancel',
    'cancelBeforeCommit',
    'shutdown',
    'epoch',
    'write',
    'quarantine',
    'stale',
  ]) {
    test(
      '$failure cannot leave partial writes or disclose the secret',
      () async {
        await start();
        wizard.select(1, true);
        wizard.select(2, true);
        wizard.confirmation(AuthKind.password);
        switch (failure) {
          case 'protect':
            h.protector.beforeReturn = () async {
              h.protector.fail = h.protector.calls == 2;
            };
          case 'cancel':
            h.protector.beforeReturn = () async {
              wizard.abort();
            };
          case 'cancelBeforeCommit':
            h.repository.beforeWrite = () async {
              wizard.abort();
            };
          case 'shutdown':
            h.protector.beforeReturn = () async {
              await h.owner.stopAdmission();
            };
          case 'epoch':
            h.repository.beforeWrite = () async {
              h.repository.state.syncState.identityGeneration++;
            };
          case 'write':
            h.repository.failAfterWrite = 4;
          case 'quarantine':
            h.connections.quarantine.add(
              validateProfileValues(
                displayName: 'x',
                host: 'web-1.example.test',
                username: 'deploy',
              ).endpointId,
            );
          case 'stale':
            h.repository.state.settings.profilesListRevision++;
        }
        final input = PasswordInput('synthetic-only');
        await wizard.commit(input);
        expect(() => input.password, throwsStateError);
        expect(wizard.plan, isNull);
        expect(wizard.message, isNot(contains('synthetic-only')));
        if (failure == 'cancel' || failure == 'cancelBeforeCommit') {
          expect(wizard.message, 'Отменено');
          expect(wizard.stale, isFalse);
        }
        if (failure == 'shutdown')
          expect(wizard.message, contains('завершает работу'));
        if (failure == 'protect')
          expect(wizard.message, isNot(contains('Windows')));
        if (failure == 'write') expect(wizard.message, contains('хранилище'));
        if (failure == 'epoch' || failure == 'stale')
          expect(wizard.message, contains('изменил'));
        expect(h.repository.state.profiles, isEmpty);
        expect(h.repository.state.credentials, isEmpty);
        expect(h.repository.state.endpoints, isEmpty);
        expect(h.repository.state.syncState.syncGeneration, 0);
      },
    );
  }

  test(
    'response lost after commit requires a fresh preview, not a resubmit',
    () async {
      await start();
      wizard.selectBatch();
      final writes = h.repository.committedWrites;
      h.state.beforeAuthorize = (point) async {
        if (point == AuthorizationPoint.response &&
            h.repository.committedWrites > writes) {
          h.state.beforeAuthorize = null;
          throw const OperationFailure(FailureCode.storageUnavailable);
        }
      };
      await save();
      expect(wizard.stale, isTrue);
      expect(wizard.message, contains('подтвердить результат'));
      expect(wizard.imported, isEmpty);
      expect(h.repository.state.profiles.length, 2);
      expect(wizard.canConfirm, isFalse);
      await wizard.refresh();
      expect(wizard.stale, isFalse);
      expect(
        wizard.rows.every((row) => row.state == RowState.duplicate),
        isTrue,
      );
      wizard.selectBatch();
      expect(wizard.selected, isEmpty);
      expect(h.protector.calls, 2);
      expect(h.repository.committedWrites, writes + 1);
    },
  );

  test(
    'catalog byte limit rejects new links before the first secret',
    () async {
      final profiles = h.repository.state.profiles;
      for (int i = 0; i < 968; i++) {
        final id = CatalogFixture.id(i);
        profiles[id] = Profile()
          ..profileId = id
          ..normalizedHost = 'host-$i.test'
          ..username = 'ops';
      }
      final groups = [
        for (var i = 0; i < 128; i++)
          <String, Object?>{
            'name': 'g$i',
            'username': 'a',
            'id': fixtureId(i),
            'parentId': null,
            'port': null,
          },
      ];
      final tags = [
        for (var i = 0; i < 256; i++)
          {'name': 't$i${'📦' * 22}', 'id': fixtureId(i)},
      ];
      final raw = {
        'groups': groups,
        'tags': tags,
        'members': [
          for (final id in profiles.keys)
            [
              id,
              0,
              [for (var i = 240; i < 256; i++) i],
            ],
        ],
      };
      var left = 262144 - canonicalSyncJson(raw).length;
      for (final group in groups) {
        final n = (left ~/ 4).clamp(0, 254);
        group['username'] = 'a${'👤' * n}';
        left -= 4 * n;
      }
      expect(left, inInclusiveRange(0, 3));
      groups.last['name'] = 'last${'x' * left}';
      h.repository.state.catalog = CatalogRecord()
        ..payload = utf8.decode(canonicalSyncJson(raw));
      await start();
      wizard.place(fixtureId(1), {});
      wizard.selectBatch();
      await save();
      expect(wizard.imported, isEmpty);
      expect(h.protector.calls, 0);
      expect(h.repository.state.profiles, hasLength(968));
    },
  );

  test('failure protecting final key rolls back the complete batch', () async {
    await start();
    wizard.selectBatch();
    wizard.confirmation(AuthKind.privateKey);
    h.protector.beforeReturn = () async {
      h.protector.fail = h.protector.calls == 2;
    };
    final input = PrivateKeyInput(
      File('test/fixtures/ssh/rsa2048.txt').readAsBytesSync(),
    );
    await wizard.commit(input);
    expect(h.protector.calls, 2);
    expect(h.repository.state.profiles, isEmpty);
    expect(h.repository.state.credentials, isEmpty);
    expect(h.repository.state.endpoints, isEmpty);
    expect(h.repository.state.syncState.syncGeneration, 0);
    expect(() => input.bytes, throwsStateError);
  });

  for (final event in ['close', 'abort', 'change', 'exit']) {
    test(
      'key picker $event cancels the exact request and drains late bytes',
      () async {
        await start();
        wizard.select(1, true);
        wizard.confirmation(AuthKind.privateKey);
        final result = wizard.pickKey(wizard.plan!);
        switch (event) {
          case 'close':
            wizard.close();
          case 'abort':
            wizard.abort();
          case 'change':
            wizard.select(2, true);
          case 'exit':
            await owner.stopAdmission();
            await owner.cancelPending();
        }
        expect(port.keyRequest!.isCancelled, isTrue);
        var done = false;
        final drained = owner.drain().whenComplete(() => done = true);
        await Future<void>.delayed(Duration.zero);
        expect(done, isFalse);
        final lateBytes = Uint8List.fromList([1, 2, 3]);
        port.keyResult.complete(lateBytes);
        expect(await result, isNull);
        await drained;
        expect(lateBytes, [0, 0, 0]);
        expect(wizard.plan, isNull);
        expect(h.protector.calls, 0);
      },
    );
  }

  test('explicit key is protected separately, no material survives', () async {
    await start();
    wizard.select(1, true);
    wizard.select(2, true);
    wizard.confirmation(AuthKind.privateKey);
    final input = PrivateKeyInput(
      File('test/fixtures/ssh/rsa2048.txt').readAsBytesSync(),
    );
    await wizard.commit(input);
    expect(() => input.bytes, throwsStateError);
    expect(h.protector.purposes.toSet().length, 2);
    expect(
      h.repository.state.credentials.values.every(
        (c) => c.kind == 'privateKey',
      ),
      isTrue,
    );
  });

  test(
    'shutdown cancels uncommitted preparation and drains before exit',
    () async {
      await start();
      final work = Completer<void>(), release = Completer<void>();
      h.protector.beforeReturn = () async {
        work.complete();
        await release.future;
      };
      wizard.select(1, true);
      final action = save();
      await work.future;
      await owner.stopAdmission();
      await owner.cancelPending();
      release.complete();
      await action;
      await owner.drain();
      expect(h.repository.state.profiles, isEmpty);
    },
  );
}
