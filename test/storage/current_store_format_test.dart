import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/storage/store_manifest.dart';
import 'package:serverdeck/storage/workspace_store.dart';
import 'package:serverdeck/storage/records.dart';

import '../fixtures/fake_store_backend.dart';

void main() {
  test('fresh publication matches Android bytes and retains format 2', () {
    const id = '00000000-0000-4000-8000-000000000001';
    const manifest = StoreManifest(id);
    expect(
      manifest.encode(),
      utf8.encode(
        '{"publicationVersion":4,"formatVersion":2,"storeId":"$id",'
        '"relativeDirectory":"stores/$id"}',
      ),
    );
    expect(AppSettings().logicalFormat, 2);
    expect(
      workspaceSchemas.map((schema) => schema.name),
      containsAll(['MonitoringHistoryRecord', 'JournalSource', 'HistoryGuard']),
    );
    expect(StoreManifest.decode(manifest.encode()).storeId, manifest.storeId);
  });
  for (final (field, version) in [
    for (final value in [1, currentStorageFormat + 1, 2147483647])
      ('formatVersion', value),
    for (final value in [null, 0, '4', 4.0, 5, 2147483647])
      ('publicationVersion', value),
    ('truncated', null),
  ]) {
    test(
      '$field $version is rejected before backend initialize/open or any write',
      () async {
        final root = Directory.systemTemp.createTempSync(
          'current-format-unit-',
        );
        addTearDown(() => root.deleteSync(recursive: true));
        final manifest = StoreManifest(newStoreId());
        final current = File('${root.path}/data/CURRENT.json');
        current.parent.createSync(recursive: true);
        final fields =
            jsonDecode(utf8.decode(manifest.encode())) as Map<String, dynamic>;
        if (field != 'truncated') fields[field] = version;
        final encoded = jsonEncode(fields);
        final original = utf8.encode(
          field == 'truncated'
              ? encoded.substring(0, encoded.length - 1)
              : encoded,
        );
        current.writeAsBytesSync(original);
        final backend = FakeStoreBackend();
        var writes = 0;
        final store = WorkspaceStore(
          dataRoot: root.path,
          libraryPath: '${root.path}/unused-library',
          backend: backend,
          flushAtomic: (_, _) async {
            writes++;
          },
        );
        await expectLater(
          store.open(),
          throwsA(
            isA<StoreFailure>().having(
              (e) => e.code,
              'code',
              'INCOMPATIBLE_STORE',
            ),
          ),
        );
        expect(backend.openedPaths, isEmpty);
        expect(backend.initialized, isEmpty);
        expect(writes, 0);
        expect(current.readAsBytesSync(), original);
        await store.close();
      },
    );
  }

  test('additive schema opens existing format2 without replacement or metadata rewrite', () async {
    final root = Directory.systemTemp.createTempSync('compatible-format-unit-');
    addTearDown(() => root.deleteSync(recursive: true));
    final manifest = StoreManifest(newStoreId());
    final data = Directory('${root.path}/data/${manifest.relativeDirectory}')
      ..createSync(recursive: true);
    File('${data.path}/serverdeck.isar').writeAsStringSync('synthetic fixture');
    final current = File('${root.path}/data/CURRENT.json')
      ..writeAsBytesSync(manifest.encode());
    final original = current.readAsBytesSync();
    final library = File('${root.path}/synthetic-library')
      ..writeAsStringSync('unit');
    final backend = FakeStoreBackend();
    final database = FakeDatabase();
    database.settings.value = AppSettings()
      ..logicalFormat = currentStorageFormat
      ..theme = 'light'
      ..settingsRevision = 12
      ..dataRevision = 27
      ..profilesListRevision = 9;
    database.security.value = SecurityState()
      ..protectedReceiptHmacKey = [17, 23]
      ..authorizationEpoch = 5;
    backend.databases[manifest.storeId] = database;
    var publications = 0;
    final store = WorkspaceStore(
      dataRoot: root.path,
      libraryPath: library.path,
      backend: backend,
      flushAtomic: (_, _) async {
        publications++;
      },
    );
    await store.open();
    expect(store.isOpen, isTrue);
    expect(backend.openedPaths, [data.path]);
    expect(publications, 0);
    expect(current.readAsBytesSync(), original);
    expect(StoreManifest.decode(original).encode(), original);
    expect(database.settings.value!.logicalFormat, currentStorageFormat);
    expect(database.settings.value!.theme, 'light');
    expect(database.settings.value!.dataRevision, 27);
    expect(database.settings.value!.profilesListRevision, 9);
    expect(database.security.value!.protectedReceiptHmacKey, [17, 23]);
    expect(database.security.value!.authorizationEpoch, 5);
    await store.close();
  });
  for (final version in [1, 2, 3]) {
    group('publication $version to 4', () {
      late Directory root, folder;
      late StoreManifest manifest;
      late File current;
      late List<int> legacy;
      late FakeStoreBackend backend;
      late FakeDatabase database;
      setUp(() {
        root = Directory.systemTemp.createTempSync('publication-guard-');
        addTearDown(() => root.deleteSync(recursive: true));
        manifest = StoreManifest(newStoreId());
        folder = Directory('${root.path}/data/${manifest.relativeDirectory}')
          ..createSync(recursive: true);
        File('${folder.path}/serverdeck.isar')
            .writeAsStringSync('synthetic fixture');
        final fields = jsonDecode(utf8.decode(manifest.encode())) as Map;
        fields['publicationVersion'] = version;
        legacy = utf8.encode(jsonEncode(fields));
        current = File('${root.path}/data/CURRENT.json')
          ..writeAsBytesSync(legacy);
        backend = FakeStoreBackend();
        database = FakeDatabase();
        database.settings.value = AppSettings()
          ..theme = 'light'
          ..dataRevision = 27
          ..lastSuccessfulOpenAt = 123;
        database.security.value = SecurityState()
          ..authorizationEpoch = 5
          ..protectedReceiptHmacKey = [1]
          ..operationKeyId = newStoreId()
          ..protectedOperationKey = [2, 3]
          ..operationSequence = 41
          ..checkSequence = 73;
        backend.databases[manifest.storeId] = database;
      });

      for (final invalid in ['settings', 'security']) {
        test('invalid $invalid prevents metadata replacement', () async {
          if (invalid == 'settings') {
            database.settings.value!.logicalFormat = 1;
          } else {
            database.security.value!.protectedReceiptHmacKey = [];
          }
          final store = WorkspaceStore.bundled(
            dataRoot: root.path,
            backend: backend,
            flushAtomic: (_, _) async => fail('unexpected publication'),
          );
          await expectLater(store.open(), throwsA(isA<StoreFailure>()));
          expect(database.closes, 1);
          expect(store.isOpen, isFalse);
          expect(current.readAsBytesSync(), legacy);
        });
      }

      for (final replaced in [false, true]) {
        test(
          'failed flush (replaced=$replaced) keeps writers out and retries from disk',
          () async {
            var attempts = 0;
            final keyId = database.security.value!.operationKeyId;
            expect(
              StoreManifest.decode(legacy).requiresPublicationGuard,
              isTrue,
            );
            late WorkspaceStore store;
            store = WorkspaceStore.bundled(
              dataRoot: root.path,
              backend: backend,
              flushAtomic: (path, bytes) async {
                expect(path, 'data/CURRENT.json');
                expect(bytes, manifest.encode());
                expect(database.settings.value!.lastSuccessfulOpenAt, 123);
                await expectLater(
                  store.write((_) => 1),
                  throwsA(isA<StoreFailure>()),
                );
                attempts++;
                if (attempts > 1 || replaced) await current.writeAsBytes(bytes);
                if (attempts == 1) throw const StoreFailure('STORAGE_IO');
              },
            );
            addTearDown(store.close);
            await expectLater(store.open(), throwsA(isA<StoreFailure>()));
            expect(store.isOpen, isFalse);
            expect(database.closes, 1);
            expect(database.settings.value!.lastSuccessfulOpenAt, 123);
            expect(
              current.readAsBytesSync(),
              replaced ? manifest.encode() : legacy,
            );
            await store.open();
            expect(backend.openedPaths, [folder.path, folder.path]);
            final guarded = current.readAsBytesSync();
            expect(guarded, manifest.encode());
            final raw = jsonDecode(utf8.decode(guarded)) as Map;
            expect(raw['publicationVersion'], 4);
            expect(raw['formatVersion'], 2);
            expect(raw['storeId'], manifest.storeId);
            expect(raw['relativeDirectory'], manifest.relativeDirectory);
            expect(
              StoreManifest.decode(guarded).requiresPublicationGuard,
              isFalse,
            );
            expect(await store.write((_) => 1), 1);
            await store.close();
            await store.open();
            expect(attempts, replaced ? 1 : 2);
            expect(current.readAsBytesSync(), guarded);
            expect(database.settings.value!.theme, 'light');
            expect(database.settings.value!.dataRevision, 27);
            final security = database.security.value!;
            expect(security.authorizationEpoch, 5);
            expect(security.protectedReceiptHmacKey, [1]);
            expect(security.operationKeyId, keyId);
            expect(security.protectedOperationKey, [2, 3]);
            expect(security.operationSequence, 41);
            expect(security.checkSequence, 73);
          },
        );
      }
    });
  }
  test('noninteger and unknown formats remain rejected', () {
    for (final value in [null, '2', 2.0, 0, -1, currentStorageFormat + 1]) {
      expect(isCompatibleStorageFormat(value), isFalse);
    }
  });
}
