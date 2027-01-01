import 'dart:async';

import 'package:flutter/material.dart';
import 'package:serverdeck/profiles/import_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';

import 'dart:typed_data';

import 'package:serverdeck/profiles/credential_input.dart';
import 'package:serverdeck/runtime/platform_ports.dart';
import 'package:serverdeck/runtime/owned_work.dart';

import '../profiles/import_formats_test.dart' show session;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/mcp/catalog_tools.dart';
import 'package:serverdeck/mcp/tool_schemas.dart';
import 'package:serverdeck/profiles/catalog_owner.dart';
import 'package:serverdeck/sync/sync_cycle.dart';

import '../fixtures/feature_harness.dart';
import '../fixtures/catalog.dart';
import '../fixtures/domain_repository.dart' show copyProfile, copyCredential;

import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/storage/records.dart';

class ImportPort implements PlatformCatalogImportPort, PlatformImportKeyPort {
  @override
  Future<Uint8List?> pickImportKey(WorkCancellation signal) async =>
      throw StateError('private-path');
  @override
  bool get supportsPutty => true;
  Uint8List bytes = CatalogFixture().csv(2);
  Completer<void>? read;
  bool failure = false;
  @override
  Future<CatalogImportInput?> readCatalogImport(
    CatalogImportSource source,
    WorkCancellation signal,
  ) async {
    await read?.future;
    if (failure) throw StateError('secret-path');
    if (source == CatalogImportSource.putty)
      return CatalogPuttyInput([session(user: 'ops')]);
    if (source == CatalogImportSource.openSsh)
      return CatalogImportFile(
        utf8.encode(
          'Host example\n HostName example.test\n User ops\n IdentityFile /private/secret-key\n IdentitiesOnly yes\n',
        ),
      );
    return CatalogImportFile(Uint8List.fromList(bytes));
  }
}

class _Protector implements SecretProtector {
  int count = 0;
  bool failure = false;
  Completer<void>? pause;
  final entered = Completer<void>();
  @override
  Future<Uint8List> protect(Uint8List bytes, String purpose) async {
    if (failure) throw StateError('synthetic-secret');
    if (++count == 2) {
      entered.complete();
      await pause?.future;
    }
    return Uint8List.fromList(bytes);
  }
}

void main() {
  final schemas = ToolSchemas(
    jsonDecode(File('assets/mcp/tools.json').readAsStringSync()),
  );
  late FeatureHarness h;
  late _Protector protector;
  late CatalogTools tools;
  late ImportPort port;
  late bool live;
  String? notice;
  late int now, approvals, picks;
  Completer<bool>? wait;
  ImportController? prompt;
  Object? authFault;
  Completer<void>? committed, release;
  setUp(() async {
    h = FeatureHarness(protector: protector = _Protector());
    final grant = await h.grants.issue(h.actors.ui, 'Fixture', confirmed: true);
    await h.grants.setEnabled(h.actors.ui, true);
    final actor = h.actors.mcp(clientId: grant.clientId, grantVersion: 1);
    live = true;
    notice = null;
    now = approvals = picks = 0;
    wait = null;
    prompt = null;
    authFault = null;
    committed = release = null;
    port = ImportPort();
    tools = CatalogTools(
      CatalogOwner(h.profiles, importPort: port),
      h.repository,
      actor,
      () {
        if (authFault case final error?) throw error;
        return live && h.state.isAuthorizedNow(actor);
      },
      h.newId,
      (id, w, source, active) async {
        expect(id, grant.clientId);
        if (source != null) {
          picks++;
          return true;
        }
        approvals++;
        prompt = w;
        if (wait != null && !await wait!.future) return false;
        if (!active()) return false;
        if (committed != null) {
          unawaited(w.commit(PasswordInput('synthetic-only')));
          await committed!.future;
          return false;
        }
        await w.commit(PasswordInput('synthetic-only'));
        return true;
      },
      () => null,
      clock: () => now,
      notice: (message) => notice = message,
    );
  });
  tearDown(() async {
    tools.close();
    await h.dispose();
  });
  Future<Map<String, dynamic>> run(
    String method, [
    Map<String, dynamic> args = const {},
  ]) async {
    final name = 'catalog.$method';
    final result = await tools.call(
      name,
      schemas.arguments(name, args),
      (guard) => guard(),
    );
    schemas.output(name, {
      'ok': true,
      'value': result,
      'meta': {
        'ownerEpoch': h.actors.ownerEpoch,
        'dataRevision': h.repository.state.settings.dataRevision,
      },
    });
    expect(jsonEncode(result), isNot(contains('synthetic-only')));
    return result;
  }

  Future<Map<String, dynamic>> plan(
    String action,
    Map<String, dynamic> body,
  ) async => run('plan', {
    'snapshotId': (await run('read'))['snapshotId'],
    'action': action,
    ...body,
  });
  Future<Map<String, dynamic>> commit(Map p) =>
      run('commit', {'planId': p['planId'], 'confirmed': true});
  Future<Map<String, dynamic>> poll(Map p) async {
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(Duration.zero);
      final status = await run('status', {'planId': p['planId']});
      if (!['selecting', 'approval', 'running'].contains(status['phase']))
        return status;
    }
    throw StateError('no progress');
  }

  for (final failure in [
    'IMPORT_READ',
    'PROTECTION_UNAVAILABLE',
    'IMPORT_UNCONFIRMED',
  ]) {
    test('safe local recovery and public status for $failure', () async {
      port.failure = failure == 'IMPORT_READ';
      final page = await poll(
        await run('import', {'requestId': h.newId(), 'source': 'csv'}),
      );
      Map result = page;
      if (!port.failure) {
        protector.failure = failure == 'PROTECTION_UNAVAILABLE';
        final batch = await run('select', {
          'planId': page['planId'],
          'rows': [
            {'sourceIndex': page['items'].first['sourceIndex']},
          ],
        });
        h.repository.failProfileCommit = failure == 'IMPORT_UNCONFIRMED';
        await commit(batch);
        result = await poll(batch);
      }
      expect(result['phase'], 'failed');
      expect(result['code'], failure);
      expect(notice, isNotEmpty);
      expect('$result $notice', isNot(contains('secret')));
      expect(h.repository.state.profiles, isEmpty);
    });
  }
  test('failed catalog write retains cause without a change count or a second write', () async {
    final tag = await plan('saveTag', {'name': 'not saved'});
    expect(tag, isNot(contains('changedCount')));
    h.repository.failAfterWrite = 2;
    await expectLater(
      commit(tag),
      throwsA(
        isA<OperationFailure>().having(
          (e) => e.code,
          'cause',
          FailureCode.storageUnavailable,
        ),
      ),
    );
    h.repository.failAfterWrite = null;
    final ref = {'planId': tag['planId']};
    final failed = await run('status', ref);
    expect(failed['phase'], 'failed');
    expect(failed['code'], 'STORAGE_UNAVAILABLE');
    expect(failed, isNot(contains('changedCount')));
    expect(await run('cancel', ref), failed);
    expect(await commit(tag), failed);
    expect((await run('read'))['tags'], isEmpty);
  });
  for (final mode in ['create', 'import', 'password', 'key', 'cancel']) {
    testWidgets('MCP confirmation for $mode', (tester) async {
      final importing = mode == 'import';
      late Map batch;
      await tester.runAsync(() async {
        wait = Completer();
        final group = await commit(
          await plan('saveGroup', {'name': 'parent', 'username': 'deploy'}),
        );
        final child = await commit(
          await plan('saveGroup', {
            'name': 'child',
            'parentId': group['groupId'],
          }),
        );

        if (importing) {
          final initial = await run('import', {
            'requestId': h.newId(),
            'source': 'csv',
          });
          await Future<void>.delayed(Duration.zero);
          final preview = await run('status', {'planId': initial['planId']});
          batch = await run('select', {
            'planId': initial['planId'],
            'rows': [
              {'sourceIndex': preview['items'].first['sourceIndex']},
            ],
          });
        } else {
          batch = await plan('createWithAssignment', {
            'displayName': 'One',
            'host': 'web.test',
            'groupId': child['groupId'],
          });
          expect(batch['usernameSource'], 'group');
          expect(batch['portSource'], 'fallback');
        }
        await commit(batch);
        await Future<void>.delayed(Duration.zero);
      });
      final w = prompt!;
      if (mode == 'key') w.confirmation(AuthKind.privateKey);
      await tester.pumpWidget(
        MaterialApp(
          theme: BrandTheme.dark,
          home: Scaffold(body: ImportView(controller: w)),
        ),
      );
      await tester.pumpAndSettle();
      if (importing) {
        expect(
          find.textContaining('только после ручного входа'),
          findsOneWidget,
        );
      } else {
        expect(find.textContaining('до первого ручного входа'), findsOneWidget);
        expect(find.text('Стандартный порт SSH'), findsOneWidget);
        expect(find.text('parent'), findsOneWidget);
        expect(find.text('deploy@web.test:22'), findsOneWidget);
      }
      if (mode == 'password' || mode == 'key') {
        final action = find.text(
          mode == 'password' ? 'Добавить сервер' : 'Выбрать файл ключа',
        );
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pump();
      }
      if (mode == 'cancel') w.abort();
      await tester.pumpWidget(const SizedBox.shrink());
      final save = mode == 'create' || importing;
      final result = (await tester.runAsync(() async {
        wait!.complete(save);
        return poll(batch);
      }))!;
      if (save) {
        expect(result['phase'], 'done');
        expect(
          h.repository.state.profiles.values.single.syncAutoBlocked,
          importing,
        );
      } else if (mode == 'cancel') {
        expect(result['phase'], 'cancelled');
        expect(notice, isNull);
      } else {
        expect(result['phase'], 'failed');
        expect(
          result['code'],
          mode == 'key' ? 'UNSUPPORTED_KEY' : 'INVALID_ARGUMENT',
        );
        expect(notice, contains(mode == 'key' ? 'файл ключа' : 'пароль'));
        expect(notice, isNot(contains('private-path')));
      }
      if (importing) {
        expect(w.closed, isFalse);
        await tester.runAsync(
          () => run('cancel', {'planId': result['nextPreviewId']}),
        );
      }
      expect(w.closed, isTrue);
    });
  }
  test(
    'dialog closes after commit while response authorization is pending',
    () async {
      final initial = await poll(
        await run('import', {'requestId': h.newId(), 'source': 'csv'}),
      );
      final batch = await run('select', {
        'planId': initial['planId'],
        'rows': [
          {'sourceIndex': initial['items'].first['sourceIndex']},
        ],
      });
      committed = Completer();
      release = Completer();
      h.repository.beforeWrite = () async {
        if (h.repository.state.profiles.isNotEmpty && !committed!.isCompleted) {
          committed!.complete();
          await release!.future;
        }
      };
      await commit(batch);
      await committed!.future;
      await Future<void>.delayed(Duration.zero);
      final open = prompt!.busy && !prompt!.closed;
      release!.complete();
      expect(open, isTrue);
      final result = await poll(batch);
      expect(result['phase'], 'done');
      expect(await commit(batch), result);
      expect(h.repository.state.profiles, hasLength(1));
    },
  );
  for (final failure in [
    const OperationFailure(FailureCode.grantExpired),
    StateError('storage'),
  ]) {
    test(
      'background probe clears pending approval on ${failure.runtimeType}',
      () async {
        wait = Completer();
        final p = await plan('createWithAssignment', {
          'displayName': 'One',
          'host': 'test.invalid',
          'username': 'user',
        });
        await commit(p);
        await Future<void>.delayed(Duration.zero);
        expect(prompt!.closed, isFalse);
        authFault = failure;
        expect(tools.expire, returnsNormally);
        expect(prompt!.closed, isTrue);
        wait!.complete(true);
        await Future<void>.delayed(Duration.zero);
        expect(h.repository.state.profiles, isEmpty);
      },
    );
  }
  test('simultaneous commits return one running or completed effect', () async {
    final p = await plan('saveTag', {'name': 'one'});
    final outcomes = await Future.wait([commit(p), commit(p)]);
    expect(outcomes.first['phase'], 'done');
    expect(outcomes.last['phase'], anyOf('running', 'done'));
    expect((await run('read'))['tags'], hasLength(1));
  });
  for (final field in ['username', 'port']) {
    test('a duplicate with missing $field can be resolved in the same import', () async {
      final user = field == 'username';
      final suffix = user ? '22,' : ',alice';
      port.bytes = utf8.encode(
        'displayName,host,port,username\nA,same.test,$suffix\nB,same.test,$suffix',
      );
      final preview = await poll(
        await run('import', {'requestId': h.newId(), 'source': 'csv'}),
      );
      Future<Map> save(Map page, Object value) async {
        final batch = await run('select', {
          'planId': page['planId'],
          field: value,
          'rows': [
            {'sourceIndex': page['items'].first['sourceIndex']},
          ],
        });
        await commit(batch);
        final result = await poll(batch);
        expect(result['changedCount'], 1);
        return result;
      }

      final first = await save(preview, user ? 'alice' : 22);
      final next = await run('status', {'planId': first['nextPreviewId']});
      expect(next['items'].single['status'], 'duplicate');
      final second = await save(next, user ? 'bob' : 2222);
      expect(second['nextPreviewId'], isNull);
      expect((picks, approvals), (1, 2));
      final rows = (await run('read'))['items'] as List;
      expect(
        rows.map((r) => r[field]),
        unorderedEquals(user ? ['alice', 'bob'] : [22, 2222]),
      );
    });
  }
  for (final source in ['openssh', 'putty']) {
    test('local $source selection and approval', () async {
      final preview = await poll(
        await run('import', {'requestId': h.newId(), 'source': source}),
      );
      final row = preview['items'].single;
      expect(row['warnings'], [
        source == 'putty' ? 'DIRECT_ONLY' : 'CHOOSE_LOGIN',
      ]);
      expect(jsonEncode(preview), isNot(contains('secret-key')));
      expect(jsonEncode(preview), isNot(contains('IdentityFile')));
      final batch = await run('select', {
        'planId': preview['planId'],
        'rows': [
          {'sourceIndex': row['sourceIndex']},
        ],
      });
      await commit(batch);
      expect((await poll(batch))['changedCount'], 1);
      expect((picks, approvals), (1, 1));
    });
  }
  test(
    'three batches cannot reuse a committed index with new defaults',
    () async {
      port.bytes = utf8.encode(
        'displayName,host,port,username\nA,a.test,22,\nB,b.test,22,\nC,c.test,22,',
      );
      var page = await poll(
        await run('import', {'requestId': h.newId(), 'source': 'csv'}),
      );
      final first = page['items'].first['sourceIndex'];
      for (var i = 0; i < 3; i++) {
        final args = {'planId': page['planId'], 'username': 'user$i'};
        if (i > 0)
          await expectLater(
            run('select', {
              ...args,
              'rows': [
                {'sourceIndex': first},
              ],
            }),
            throwsA(isA<OperationFailure>()),
          );
        expect(page['items'], hasLength(3 - i));
        final batch = await run('select', {
          ...args,
          'rows': [
            {'sourceIndex': page['items'].first['sourceIndex']},
          ],
        });
        await commit(batch);
        final done = await poll(batch);
        if (i < 2)
          page = await run('status', {'planId': done['nextPreviewId']});
      }
      expect(approvals, 3);
    },
  );
  for (final revoke in [true, false]) {
    test(
      'interrupt second credential before atomic write, revoke=$revoke',
      () async {
        protector.pause = Completer();
        addTearDown(() {
          if (!protector.pause!.isCompleted) protector.pause!.complete();
        });
        final preview = await poll(
          await run('import', {'requestId': h.newId(), 'source': 'csv'}),
        );
        final batch = await run('select', {
          'planId': preview['planId'],
          'rows': [
            for (final row in preview['items'])
              {'sourceIndex': row['sourceIndex']},
          ],
        });
        await commit(batch);
        await protector.entered.future;
        if (revoke) {
          live = false;
          tools.expire();
        } else {
          expect(
            (await run('cancel', {'planId': batch['planId']}))['phase'],
            'cancelled',
          );
        }
        protector.pause!.complete();
        await Future<void>.delayed(Duration.zero);
        expect(h.repository.state.profiles, isEmpty);
      },
    );
  }
  test('revocation while local picker waits discards late selection', () async {
    port.read = Completer();
    final p = await run('import', {'requestId': h.newId(), 'source': 'csv'});
    await Future<void>.delayed(Duration.zero);
    expect(picks, 1);
    live = false;
    tools.expire();
    port.read!.complete();
    await expectLater(poll(p), throwsA(isA<OperationFailure>()));
    expect(h.repository.state.profiles, isEmpty);
  });
  test('1000 profiles, 256 filter IDs, 16 assigned and stale cursor', () async {
    final first = await h.create();
    final db = h.repository.state;
    final p = db.profiles[first]!, credential = db.credentials[p.credentialId]!;
    for (var i = 1; i < 1000; i++) {
      final id = h.newId(), secret = h.newId();
      db.profiles[id] = copyProfile(p)
        ..profileId = id
        ..credentialId = secret
        ..displayName = 'Host $i';
      db.credentials[secret] = copyCredential(credential)
        ..profileId = id
        ..credentialId = secret;
    }
    final tags = List.generate(
      256,
      (i) => CatalogTag(id: h.newId(), name: 'tag-$i'),
    );
    final ids = tags.map((t) => t.id).toList();
    final catalog = ServerCatalog(
      groups: [],
      tags: tags,
      profileIds: db.profiles.keys.toSet(),
      members: [CatalogMember(profileId: first, tagIds: ids.take(16).toSet())],
    );
    db.catalog = CatalogRecord()..payload = catalog.payload;
    var page = await run('read');
    final cursor = page['nextCursor'];
    final seen = <String>{};
    while (true) {
      for (final row in page['items']) {
        seen.add(row['profileId']);
      }
      if (page['nextCursor'] == null) break;
      page = await run('read', {'cursor': page['nextCursor']});
    }
    expect(seen, db.profiles.keys.toSet());
    h.repository.state.settings.profilesListRevision++;
    await expectLater(
      run('read', {'cursor': cursor}),
      throwsA(isA<OperationFailure>()),
    );
    for (final n in [16, 17, 256]) {
      final result = await run('read', {'tagIds': ids.take(n).toList()});
      expect(result['items'], hasLength(n == 16 ? 1 : 0));
    }
    expect(
      () => schemas.arguments('catalog.plan', {
        'snapshotId': h.newId(),
        'action': 'createWithAssignment',
        'displayName': 'new',
        'host': 'example.com',
        'tagIds': ids.take(17).toList(),
      }),
      throwsA(isA<SchemaFailure>()),
    );
  });
  test(
    'assignment, inherited create, replay and deletion share catalog',
    () async {
      final id = await h.create();
      final group = await commit(
        await plan('saveGroup', {
          'name': 'Web',
          'username': 'deploy',
          'port': 2222,
        }),
      );
      final tag = await commit(await plan('saveTag', {'name': 'prod'}));
      final place = {
        'groupId': group['groupId'],
        'tagIds': [tag['tagId']],
      };
      final read = await run('read');
      final row = read['items'].single;
      expect(row['groupId'], isNull);
      final assign = await plan('assign', {
        'profiles': [
          {'profileId': id, 'profileRevision': row['profileRevision']},
        ],
        'groupMode': 'set',
        'groupId': group['groupId'],
        'addTagIds': place['tagIds'],
        'removeTagIds': [],
      });
      expect((await commit(assign))['changedCount'], 1);
      final create = await plan('createWithAssignment', {
        'displayName': 'Two',
        'host': 'second.invalid',
        ...place,
      });
      expect(create['port'], 2222);
      await commit(create);
      final done = await poll(create);
      expect(done['phase'], 'done', reason: done.toString());
      expect(done['profileRevision'], 1);
      expect(await commit(create), done);
      expect(approvals, 1);
      expect((await run('read', place))['items'], hasLength(2));
      expect(
        (await run('read', {
          ...place,
          'query': 'DEPLOY',
        }))['items'].single['profileId'],
        done['profileId'],
      );
      await commit(await plan('removeTag', {'tagId': tag['tagId']}));
      expect((await run('read'))['tags'], isEmpty);
      expect((await commit(assign))['phase'], 'done');
    },
  );
  test(
    'import resumes selected batch and retries without duplicate effects',
    () async {
      port.bytes = CatalogFixture().csv(33);
      final input = {'requestId': h.newId(), 'source': 'csv'};
      final preview = await poll(await run('import', input));
      expect(preview['nextOffset'], 32);
      final selection = {
        'planId': preview['planId'],
        'rows': [
          for (final row in preview['items'])
            {'sourceIndex': row['sourceIndex']},
        ],
      };
      final first = run('select', selection), second = run('select', selection);
      final different = expectLater(
        run('select', {
          ...selection,
          'rows': [selection['rows'].first],
        }),
        throwsA(
          isA<OperationFailure>().having(
            (e) => e.code,
            'cause',
            FailureCode.conflict,
          ),
        ),
      );
      final batch = await first;
      expect(await second, batch);
      await different;
      expect(await run('select', selection), batch);
      await expectLater(
        run('select', {
          ...selection,
          'rows': [selection['rows'].first],
        }),
        throwsA(isA<OperationFailure>()),
      );
      expect(await run('import', input), batch);
      await expectLater(
        run('import', {...input, 'source': 'openssh'}),
        throwsA(isA<OperationFailure>()),
      );
      await commit(batch);
      final done = await poll(batch);
      expect(done['changedCount'], 32, reason: done.toString());
      expect(await commit(batch), done);
      final next = await run('status', {
        'planId': done['nextPreviewId'],
        'offset': 0,
      });
      final tail = await run('select', {
        'planId': next['planId'],
        'rows': [
          {'sourceIndex': next['items'].single['sourceIndex']},
        ],
      });
      await commit(tail);
      expect((await poll(tail))['changedCount'], 1);
      expect((approvals, picks), (2, 1));
      expect((await run('read'))['items'], hasLength(33));
    },
  );
  test('declining next batch never returns the first receipt', () async {
    final initial = await poll(
      await run('import', {'requestId': h.newId(), 'source': 'csv'}),
    );
    Future<Map> save(dynamic id, int index) async {
      final p = await run('select', {
        'planId': id,
        'rows': [
          {'sourceIndex': index},
        ],
      });
      await commit(p);
      return poll(p);
    }

    final first = await save(
      initial['planId'],
      initial['items'][0]['sourceIndex'],
    );
    wait = Completer<bool>()..complete(false);
    final second = await save(
      first['nextPreviewId'],
      initial['items'][1]['sourceIndex'],
    );
    expect(second['phase'], 'cancelled');
    expect(second['items'], isNull);
    expect((await run('read'))['items'], hasLength(1));
  });
  test('revocation and deadline invalidate pending approvals', () async {
    wait = Completer();
    final create = await plan('createWithAssignment', {
      'displayName': 'Two',
      'host': 'new.invalid',
      'username': 'deploy',
    });
    await commit(create);
    await Future<void>.delayed(Duration.zero);
    now = 600000;
    tools.expire();
    wait!.complete(true);
    await expectLater(commit(create), throwsA(isA<OperationFailure>()));
    expect((await run('read'))['items'], isEmpty);
    live = false;
    await expectLater(run('read'), throwsA(isA<OperationFailure>()));
  });
  test('sync reports only consent, conflict and generation state', () {
    String read(SyncCyclePhase phase, {int ack = 2, String? code}) =>
        catalogSyncState(true, 2, ack, SyncCycleView(phase, errorCode: code));
    expect(catalogSyncState(false, 0, 0, null), 'disabled');
    expect(read(SyncCyclePhase.consent), 'consent');
    expect(read(SyncCyclePhase.consent, code: 'CONSENT_CANCELLED'), 'declined');
    expect(read(SyncCyclePhase.conflict), 'conflict');
    expect(read(SyncCyclePhase.synced, ack: 1), 'pending');
    expect(read(SyncCyclePhase.synced), 'acknowledged');
  });
}
