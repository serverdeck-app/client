import 'dart:io';

import 'package:isar_community/isar.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/storage/records.dart';
import 'package:serverdeck/storage/store_manifest.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/storage/workspace_store.dart';

import '../fixtures/fake_store_backend.dart';
import '../fixtures/domain_repository.dart'
    show copySoftwareCard, copyObservation, copyCheck;

// Models only individual collection/transaction calls; no native Isar engine.
class _Cards implements IsarCollection<SoftwareCardRecord> {
  Map<String, SoftwareCardRecord> values = {};
  @override
  SoftwareCardRecord? getByIndexSync(String indexName, List<Object?> key) {
    final value = values[key.single];
    return value == null ? null : copySoftwareCard(value);
  }

  @override
  Id putSync(SoftwareCardRecord object, {bool saveLinks = true}) {
    values[object.softwareId] = copySoftwareCard(object);
    return object.id;
  }

  @override
  bool deleteByIndexSync(String indexName, List<Object?> key) =>
      values.remove(key.single) != null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected card call');
}

class _LocalRecords<T> implements IsarCollection<T> {
  _LocalRecords(this.copy, this.index);
  final T Function(T) copy;
  final String Function(T) index;
  Map<String, T> values = {};
  @override
  T? getByIndexSync(String indexName, List<Object?> key) {
    final value = values[key.single];
    return value == null ? null : copy(value);
  }

  @override
  int countSync() => values.length;
  @override
  Id putSync(T value, {bool saveLinks = true}) {
    values[index(value)] = copy(value);
    return 1;
  }

  @override
  bool deleteByIndexSync(String indexName, List<Object?> key) =>
      values.remove(key.single) != null;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Unexpected local record call');
}

class _SignalDatabase extends FakeDatabase {
  final checks = _LocalRecords<CheckRecord>(copyCheck, (v) => v.checkId);
  final observations = _LocalRecords<ObservationRecord>(
    copyObservation,
    (v) => v.targetKey,
  );
  final cards = _Cards();
  @override
  IsarCollection<T> collection<T>() => T == SoftwareCardRecord
      ? cards as IsarCollection<T>
      : T == CheckRecord
      ? checks as IsarCollection<T>
      : T == ObservationRecord
      ? observations as IsarCollection<T>
      : super.collection<T>();
  @override
  T writeTxnSync<T>(T Function() callback, {bool silent = false}) {
    final previousChecks = Map.of(checks.values),
        previousObservations = Map.of(observations.values);
    final previous = cards.values.map(
      (id, value) => MapEntry(id, copySoftwareCard(value)),
    );
    try {
      return super.writeTxnSync(callback, silent: silent);
    } catch (_) {
      cards.values = previous;
      checks.values = previousChecks;
      observations.values = previousObservations;
      rethrow;
    }
  }
}

void main() {
  late Directory root;
  late WorkspaceStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('serverdeck-isar-');
    final library = await File('${root.path}/synthetic-library')
        .writeAsString('unit');
    final backend = FakeStoreBackend();
    backend.beforeOpen = (path) async {
      final id = path.split('/').last.replaceFirst('staging-', '');
      backend.databases.putIfAbsent(id, _SignalDatabase.new);
    };
    store = WorkspaceStore(
      dataRoot: root.path,
      libraryPath: library.path,
      backend: backend,
      protectReceiptKey: fakeProtectReceiptKey,
      flushAtomic: (path, bytes) async {
        if (path.startsWith('data/flush/')) {
          expect(bytes, isEmpty);
          return;
        }
        final id = path.substring('data/publish/'.length);
        await Directory('${root.path}/data/stores').create(recursive: true);
        await Directory('${root.path}/data/staging-$id')
            .rename('${root.path}/data/stores/$id');
        await File('${root.path}/data/CURRENT.json')
            .writeAsBytes(bytes, flush: true);
      },
    );
    await store.open();
  });

  test('native adapter publishes one observation per commit and none after rollback', () async {
    final repository = WorkspaceDomainRepository(store);
    addTearDown(repository.disposeNotifications);
    final database =
        (store.backend as FakeStoreBackend).databases.values.single;
    final seen = <String>[];
    final listener = repository.observationChanges.listen((_) {
      seen.add(
        repository.read((r) => r.latestObservation('profile', null)!.state),
      );
    });
    addTearDown(listener.cancel);
    await repository.write((r) {
      r.appendCheck(
        CheckRecord()
          ..profileId = 'profile'
          ..checkId = 'check',
        CheckStage()
          ..state = 'checking'
          ..protectedFacts = [1],
      );
      expect(seen, isEmpty);
    });
    await Future<void>.delayed(Duration.zero);
    expect(seen, ['checking']);
    database.failNextTransaction = true;
    await expectLater(
      repository.write(
        (r) => r.blockCheck(r.updateCheck('check')!, 'OFFLINE', at: 10),
      ),
      throwsStateError,
    );
    await Future<void>.delayed(Duration.zero);
    expect(database.failNextTransaction, isFalse);
    expect(seen, ['checking']);
    expect(repository.read((r) => r.security.checkSequence), 1);
    expect(repository.read((r) => r.updateCheck('check')!.endedAt), isNull);
    expect(
      repository.read((r) => r.latestObservation('profile', null)!.state),
      'checking',
    );
  });

  test('production repository emits once only after a successful native-adapter transaction', () async {
    final repository = WorkspaceDomainRepository(store);
    addTearDown(repository.disposeNotifications);
    final database =
        (store.backend as FakeStoreBackend).databases.values.single
            as _SignalDatabase;
    final seen = <int>[];
    final listener = repository.domainChanges.listen(
      (_) => seen.add(database.cards.values.length),
    );
    addTearDown(listener.cancel);
    await repository.write((r) {
      r.putSoftwareCard(SoftwareCardRecord()..softwareId = 'first');
      r.putSoftwareCard(SoftwareCardRecord()..softwareId = 'second');
      expect(seen, isEmpty);
    });
    await Future<void>.delayed(Duration.zero);
    expect(seen, [2]);
    database.failNextTransaction = true;
    await expectLater(
      repository.write((r) => r.deleteSoftwareCard('first')),
      throwsStateError,
    );
    await repository.write((r) => r.putSettings(r.settings..dataRevision = 2));
    await Future<void>.delayed(Duration.zero);
    expect(seen, [2]);
    expect(database.cards.values.length, 2);
    await repository.write((r) => r.deleteSoftwareCard('first'));
    await Future<void>.delayed(Duration.zero);
    expect(seen, [2, 1]);
  });
  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  test('domain repository uses store transaction and rolls back the complete write', () async {
    final repository = WorkspaceDomainRepository(store);
    final backend = store.backend as FakeStoreBackend;
    final database = backend.databases.values.single;
    final original = repository.read(
      (r) => (r.settings.dataRevision, r.security.authorizationEpoch),
    );
    database.failNextTransaction = true;
    await expectLater(
      repository.write((records) {
        records.putSettings(records.settings..dataRevision = 2);
        records.putSecurity(records.security..authorizationEpoch = 2);
        expect(repository.read((r) => r.settings.dataRevision), 2);
        return 2;
      }),
      throwsStateError,
    );
    expect(
      repository.read(
        (r) => (r.settings.dataRevision, r.security.authorizationEpoch),
      ),
      original,
    );
    await repository.write((records) {
      records.putSettings(records.settings..dataRevision = 2);
    });
    expect(repository.read((r) => r.settings.dataRevision), 2);
    final detached = repository.read((r) => r.settings)..dataRevision = 99;
    expect(detached.dataRevision, 99);
    expect(repository.read((r) => r.settings.dataRevision), 2);
  });

  test(
    'owner reads reuse ambient transaction and see current write values',
    () async {
      final backend = store.backend as FakeStoreBackend;
      final database = backend.databases.values.single;
      expect(
        store.readSync((db) => db.appSettings.getSync(1)!.dataRevision),
        1,
      );
      expect(database.readTransactions, 1);
      await store.write((db) {
        final value = db.appSettings.getSync(1)!..dataRevision = 2;
        db.appSettings.putSync(value);
        expect(
          store.readSync((db) => db.appSettings.getSync(1)!.dataRevision),
          2,
        );
        expect(database.readTransactions, 1);
      });
      expect(
        store.readSync(
          (db) =>
              store.readSync((db) => db.appSettings.getSync(1)!.dataRevision),
        ),
        2,
      );
      expect(database.readTransactions, 2);
    },
  );

  test(
    'failed read or write releases ambient read reuse and closed reads fail',
    () async {
      expect(
        () => store.readSync<void>((_) => throw StateError('synthetic')),
        throwsStateError,
      );
      expect(
        store.readSync((db) => db.appSettings.getSync(1)!.dataRevision),
        1,
      );
      await expectLater(
        store.write<void>((_) => throw StateError('synthetic')),
        throwsStateError,
      );
      expect(
        store.readSync((db) => db.appSettings.getSync(1)!.dataRevision),
        1,
      );
      await store.close();
      expect(() => store.readSync((_) => 1), throwsA(isA<StoreFailure>()));
    },
  );

  test(
    'accepted lease commits before close and new writes are rejected',
    () async {
      final saved = store.write((db) {
        final settings = db.appSettings.getSync(1)!..theme = 'light';
        db.appSettings.putSync(settings);
        return settings.settingsRevision;
      });
      store.stopAdmission();
      await expectLater(store.write((db) => 0), throwsException);
      final closing = store.close();
      expect(await saved, 1);
      await closing;
      await store.open();
      expect(store.theme, 'light');
    },
  );

  test(
    'failed transaction rolls back all changes and does not poison next lease',
    () async {
      final failed = store.write<void>((db) {
        final settings = db.appSettings.getSync(1)!..theme = 'light';
        db.appSettings.putSync(settings);
        throw StateError('rollback');
      });
      await expectLater(failed, throwsStateError);
      expect(
        await store.write((db) => db.appSettings.getSync(1)!.theme),
        'dark',
      );
      await store.close();
      await store.open();
      expect(store.theme, 'dark');
    },
  );
}
