import 'dart:async';

import 'package:isar_community/isar.dart';

import '../domain/models.dart';
import '../monitoring/monitoring_history.dart';
import '../profiles/catalog.dart';
import 'payload_blocks.dart';
import 'records.dart';
import 'workspace_store.dart';
part 'check_records.dart';
part 'catalog_storage.dart';
part 'history_rotation.dart';

/// Root/owners only. Returned records are detached; none is a public projection.
abstract interface class DomainRead {
  CatalogRecord? get catalogRecord;
  bool get hasHistoryGuards;
  HistoryGuard? historyGuard(String identity);
  int checkCount();
  int observationCount();
  CheckRecord? updateCheck(String id);
  List<CheckRecord> updateChecks({String? profileId, bool activeOnly = false});
  ObservationRecord? latestObservation(String profileId, String? cardId);
  List<ObservationRecord> observations(String profileId);
  int operationCount();
  OperationRecord? operation(String id);
  OperationRecord? operationByKey(String profileId, String digest);
  List<OperationRecord> operations({
    String? profileId,
    bool activeOnly = false,
  });
  SyncStateRecord get syncState;
  SyncSecretRecord get syncSecrets;
  SyncRootRecord? syncRoot(String rootId);
  List<SyncRootRecord> syncRoots();
  int syncRootCount();
  SyncObjectRecord? syncObject(String objectKey);
  int? syncObjectLength(String objectKey);
  int? syncObjectReservedLength(String objectKey);
  int syncObjectPreparedLength(String objectKey);
  List<String> syncObjectKeys({
    int offset = 0,
    int limit = 100,
    String? afterKey,
  });
  int syncCipherByteCount();
  int syncPreparedByteCount();
  int syncReservedByteCount();
  int syncMissingByteCount();
  SoftwareCardRecord? softwareCard(String softwareId);
  int softwareCardCount({String? profileId});
  List<SoftwareCardRecord> softwareCards(
    String profileId, {
    int offset = 0,
    int limit = 100,
  });
  List<SoftwareEventRecord> softwareEvents(
    String profileId, {
    String? softwareId,
    int offset = 0,
    int limit = 100,
  });
  int softwareEventCount();
  List<JournalSource> journalSources();
  JournalSource? journalSource(String sourceId);
  AppSettings get settings;
  SecurityState get security;
  List<Profile> profiles();
  Profile? profile(String profileId);
  Credential? credential(String credentialId);
  EndpointTrust? endpoint(String endpointId);
  McpGrant? grant(String clientId);
  List<McpGrant> grants();
  MutationReceipt? receipt(String clientId, String mutationId);
  List<MutationReceipt> receipts();
  int unexpiredReceiptCount(int utcNow);
  MonitoringHistoryRecord? history(String profileId);
}

abstract interface class DomainTransaction implements DomainRead {
  void putCatalog(CatalogRecord value);
  void pruneHistoryGuards(int through);
  void invalidateOperationGuards(String profileId);
  CheckRecord? oldestTerminalCheck();
  OperationRecord? oldestEvictableOperation();
  void retireCheck(CheckRecord row, HistoryGuard guard);
  void retireOperation(OperationRecord row, HistoryGuard guard);
  int get checkNow;
  void putCheck(CheckRecord value);
  int pruneChecks(int through);
  void putObservation(ObservationRecord value);
  void deleteObservation(String key);
  void putOperation(OperationRecord value);
  int pruneOperations(int through);
  void putSyncState(SyncStateRecord value);
  void putSyncSecrets(SyncSecretRecord value);
  void putSyncRoot(SyncRootRecord value);
  void putSyncObject(SyncObjectRecord value);
  void deleteSyncRoot(String rootId);
  void deleteSyncObject(String objectKey);
  void putSoftwareCard(SoftwareCardRecord value, {bool fromCheck = false});
  void deleteSoftwareCard(String softwareId);
  void putSoftwareEvent(SoftwareEventRecord value);
  void pruneSoftwareEvents(int keep);
  void putJournalSource(JournalSource value);
  void deleteJournalSource(String sourceId);
  void putSettings(AppSettings value);
  void putSecurity(SecurityState value);
  void putProfile(Profile value);
  void putCredential(Credential value);
  void putEndpoint(EndpointTrust value);
  void putGrant(McpGrant value);
  void putReceipt(MutationReceipt value);
  void deleteProfile(String profileId, {bool replacingCatalog = false});
  void deleteCredential(String credentialId);
  void deleteEndpoint(String endpointId);
  void deleteReceipt(String clientId, String mutationId);
  int pruneExpiredReceipts(int utcNow);
  void putHistory(MonitoringHistoryRecord value);
}

extension OperationDeletion on DomainRead {
  void checkOperationDeletion(String profileId) {
    if (operations(profileId: profileId, activeOnly: true).isNotEmpty ||
        updateChecks(profileId: profileId, activeOnly: true).isNotEmpty) {
      throw const OperationFailure(FailureCode.conflict);
    }
  }
}

extension OperationTargets on DomainTransaction {
  void invalidateOperationTarget(String profileId) {
    invalidateChecks(profileId, targetChanged: true);
    invalidateOperationGuards(profileId);
    for (final record in operations(profileId: profileId)) {
      if (!record.targetChanged) putOperation(record..targetChanged = true);
    }
  }

  void beforeProfileUpdate(Profile? old, Profile value) {
    if (old != null &&
        (old.normalizedHost != value.normalizedHost ||
            old.port != value.port ||
            old.username != value.username ||
            old.endpointId != value.endpointId)) {
      invalidateOperationTarget(value.profileId);
    } else if (old != null &&
        old.connectionRevision != value.connectionRevision) {
      invalidateChecks(value.profileId, targetChanged: false);
    }
  }

  void beforeTrustUpdate(EndpointTrust? old, EndpointTrust value) {
    if (old?.acceptedFingerprint != null &&
        old!.acceptedFingerprint != value.acceptedFingerprint) {
      for (final profile in profiles().where(
        (p) => p.endpointId == value.endpointId,
      )) {
        invalidateOperationTarget(profile.profileId);
      }
    }
  }
}

abstract interface class DomainRepository implements MonitoringHistoryStore {
  /// One asynchronous invalidation after a committed profile/card/event write.
  /// No record values or credentials; rollback and metadata-only writes emit none.
  Stream<void> get domainChanges;

  /// Local checks are independent of sync and the software card revision.
  Stream<void> get observationChanges;
  void disposeNotifications();
  Future<OperationRecord> settleOperation(
    String id,
    void Function(OperationRecord) change,
  );
  T read<T>(T Function(DomainRead records) body);
  Future<T> write<T>(T Function(DomainTransaction records) body);
}

/// Uses the existing single WorkspaceStore; no cache, second DB or direct open.
final class WorkspaceDomainRepository
    implements DomainRepository, PointHistoryStore {
  WorkspaceDomainRepository(this.store);
  final WorkspaceStore store;
  @override
  Future<OperationRecord> settleOperation(
    String id,
    void Function(OperationRecord) change,
  ) => store.settleOperation(id, change);
  final _changes = StreamController<void>.broadcast();
  final _observations = StreamController<void>.broadcast();
  @override
  Stream<void> get observationChanges => _observations.stream;
  @override
  Stream<void> get domainChanges => _changes.stream;
  @override
  void disposeNotifications() {
    unawaited(_changes.close());
    unawaited(_observations.close());
  }

  @override
  String? loadHistory(String id, int revision) => read((records) {
    final value = records.history(id);
    return value?.connectionRevision == revision ? value!.payload : null;
  });

  @override
  StoredHistory? loadPoints(String id, int revision) => store.readSync((db) {
    final record = db.monitoringHistoryRecords.getByProfileIdSync(id);
    if (record == null || record.connectionRevision != revision) return null;
    final layout = <BlockSpan>[];
    final payload = _IsarRecords(db)
        ._blocks('h:$id', 'points')
        .expand(record.payload, layout: layout);
    return (header: record.payload, payload: payload, layout: layout);
  });

  @override
  Future<String?> commitPoints(
    String id,
    int revision,
    String? expected,
    BlockDelta delta,
    bool Function() canCommit,
  ) => store.write((db) {
    final r = _IsarRecords(db);
    if (!canCommit() || r.profile(id)?.connectionRevision != revision)
      return null;
    final previous = db.monitoringHistoryRecords.getByProfileIdSync(id);
    if (previous?.payload != expected ||
        (previous != null && previous.connectionRevision != revision)) {
      throw StateError('History changed during preparation');
    }
    final value = previous ?? MonitoringHistoryRecord();
    value
      ..profileId = id
      ..connectionRevision = revision
      ..payload = r._blocks('h:$id', 'points').commit(delta);
    db.monitoringHistoryRecords.putSync(value);
    return value.payload;
  });

  @override
  Future<void> saveHistory(
    String id,
    int revision,
    String payload,
    bool Function() canCommit,
  ) => write((records) {
    if (!canCommit() || records.profile(id)?.connectionRevision != revision) {
      return;
    }
    final value = records.history(id) ?? MonitoringHistoryRecord();
    if (value.connectionRevision == revision && value.payload == payload)
      return;
    value
      ..profileId = id
      ..connectionRevision = revision
      ..payload = payload;
    records.putHistory(value);
  });
  @override
  T read<T>(T Function(DomainRead records) body) =>
      store.readSync((db) => body(_IsarRecords(db)));
  @override
  Future<T> write<T>(T Function(DomainTransaction records) body) async {
    _IsarRecords? transaction;
    final result = await store.write((db) {
      transaction = _IsarRecords(db);
      return body(transaction!);
    });
    if (transaction!.observationsChanged && !_observations.isClosed)
      _observations.add(null);
    if (transaction!.domainChanged && !_changes.isClosed) _changes.add(null);
    return result;
  }
}

abstract interface class BlockRecords {
  List<JournalSource> journalHeaders();
  JournalSource? journalHeader(String id);
  List<PayloadBlock> blocksFor(String owner);
  void commitJournal(JournalSource source, BlockDelta delta);
}

final class _IsarRecords implements DomainTransaction, BlockRecords {
  @override
  List<JournalSource> journalHeaders() =>
      db.journalSources.where().findAllSync();
  @override
  JournalSource? journalHeader(String id) =>
      db.journalSources.getBySourceIdSync(id);
  @override
  List<PayloadBlock> blocksFor(String owner) =>
      db.payloadBlocks.where().ownerEqualTo(owner).findAllSync();
  @override
  void commitJournal(JournalSource source, BlockDelta delta) {
    source.payload = _blocks('j:${source.sourceId}', 'entries').commit(delta);
    db.journalSources.putSync(source);
  }

  _IsarRecords(this.db);
  final Isar db;
  @override
  int get checkNow => DateTime.now().toUtc().millisecondsSinceEpoch;
  bool observationsChanged = false;
  @override
  bool get hasHistoryGuards => db.historyGuards.countSync() != 0;
  @override
  HistoryGuard? historyGuard(String identity) =>
      db.historyGuards.getByIdentitySync(identity);
  @override
  void pruneHistoryGuards(int through) {
    db.historyGuards
        .where()
        .endedAtLessThan(through, include: true)
        .deleteAllSync();
  }

  @override
  void invalidateOperationGuards(String profileId) {
    final ids = db.historyGuards
        .where()
        .profileIdEqualTo(profileId)
        .filter()
        .fingerprintIsNotNull()
        .targetChangedEqualTo(false)
        .idProperty()
        .findAllSync();
    for (final id in ids) {
      final guard = db.historyGuards.getSync(id)!;
      db.historyGuards.putSync(guard..targetChanged = true);
    }
  }

  @override
  CheckRecord? oldestTerminalCheck() =>
      db.checkRecords.where().endedAtIsNotNull().findFirstSync();
  @override
  OperationRecord? oldestEvictableOperation() {
    // Walk the endedAt index. Normally the very first row is eligible.
    const batch = 16;
    for (var offset = 0; ; offset += batch) {
      final rows = db.operationRecords
          .where()
          .endedAtIsNotNull()
          .offset(offset)
          .limit(batch)
          .findAllSync();
      for (final row in rows) {
        if (!isOperationPinned(row)) return row;
      }
      if (rows.length < batch) return null;
    }
  }

  @override
  void retireCheck(CheckRecord row, HistoryGuard guard) {
    db.historyGuards.putSync(guard);
    if (!db.checkRecords.deleteSync(row.id)) throw StateError('Missing check');
    observationsChanged = true;
  }

  @override
  void retireOperation(OperationRecord row, HistoryGuard guard) {
    db.historyGuards.putSync(guard);
    if (!db.operationRecords.deleteSync(row.id))
      throw StateError('Missing operation');
  }

  @override
  int checkCount() => db.checkRecords.countSync();
  @override
  int observationCount() => db.observationRecords.countSync();
  @override
  CheckRecord? updateCheck(String id) => db.checkRecords.getByCheckIdSync(id);
  @override
  List<CheckRecord> updateChecks({String? profileId, bool activeOnly = false}) {
    if (profileId != null) {
      final query = db.checkRecords.where().profileIdEqualTo(profileId);
      return activeOnly
          ? query.filter().endedAtIsNull().findAllSync()
          : query.findAllSync();
    }
    return activeOnly
        ? db.checkRecords.where().endedAtIsNull().findAllSync()
        : db.checkRecords.where().findAllSync();
  }

  @override
  ObservationRecord? latestObservation(String profileId, String? cardId) => db
      .observationRecords
      .getByTargetKeySync(observationKey(profileId, cardId));
  @override
  List<ObservationRecord> observations(String profileId) =>
      db.observationRecords.where().profileIdEqualTo(profileId).findAllSync();
  @override
  void putCheck(CheckRecord v) {
    db.checkRecords.putSync(v);
    observationsChanged = true;
  }

  @override
  int pruneChecks(int through) {
    if (through < 0) return 0;
    final n = db.checkRecords
        .where()
        .endedAtBetween(0, through)
        .deleteAllSync();
    if (n > 0) observationsChanged = true;
    return n;
  }

  @override
  void putObservation(ObservationRecord v) {
    db.observationRecords.putSync(v);
    observationsChanged = true;
  }

  @override
  void deleteObservation(String key) {
    if (db.observationRecords.deleteByTargetKeySync(key))
      observationsChanged = true;
  }

  @override
  int operationCount() => db.operationRecords.countSync();
  @override
  OperationRecord? operation(String id) =>
      db.operationRecords.getByOperationIdSync(id);
  @override
  OperationRecord? operationByKey(String profileId, String digest) =>
      db.operationRecords.getByProfileIdKeyDigestSync(profileId, digest);
  @override
  List<OperationRecord> operations({
    String? profileId,
    bool activeOnly = false,
  }) {
    if (activeOnly) {
      final active = db.operationRecords.where().endedAtIsNull().findAllSync();
      return profileId == null
          ? active
          : active.where((v) => v.profileId == profileId).toList();
    }
    return profileId == null
        ? db.operationRecords.where().findAllSync()
        : db.operationRecords
              .where()
              .profileIdEqualToAnyKeyDigest(profileId)
              .findAllSync();
  }

  @override
  void putOperation(OperationRecord value) {
    db.operationRecords.putSync(value);
  }

  @override
  int pruneOperations(int through) => through < 0
      ? 0
      : db.operationRecords.where().endedAtBetween(0, through).deleteAllSync();

  bool domainChanged = false;
  @override
  CatalogRecord? get catalogRecord =>
      checkedCatalogRecord(db.catalogRecords.where().limit(2).findAllSync());
  @override
  void putCatalog(CatalogRecord value) {
    db.catalogRecords.putSync(value);
    domainChanged = true;
  }

  @override
  SyncStateRecord get syncState =>
      db.syncStateRecords.getSync(1) ?? SyncStateRecord();
  @override
  SyncSecretRecord get syncSecrets =>
      db.syncSecretRecords.getSync(1) ?? SyncSecretRecord();
  @override
  SyncRootRecord? syncRoot(String id) => db.syncRootRecords.getByRootIdSync(id);
  @override
  List<SyncRootRecord> syncRoots() =>
      db.syncRootRecords.where().limit(7).findAllSync();
  @override
  int syncRootCount() => db.syncRootRecords.countSync();
  @override
  SyncObjectRecord? syncObject(String key) =>
      db.syncObjectRecords.getByObjectKeySync(key);
  @override
  int? syncObjectLength(String key) {
    final length = db.syncObjectRecords
        .where()
        .objectKeyEqualTo(key)
        .cipherLengthProperty()
        .findFirstSync();
    return length == 0 ? null : length;
  }

  @override
  int? syncObjectReservedLength(String key) => db.syncObjectRecords
      .where()
      .objectKeyEqualTo(key)
      .reservedLengthProperty()
      .findFirstSync();
  @override
  int syncObjectPreparedLength(String key) =>
      db.syncObjectRecords
          .where()
          .objectKeyEqualTo(key)
          .preparedLengthProperty()
          .findFirstSync() ??
      0;
  @override
  List<String> syncObjectKeys({
    int offset = 0,
    int limit = 100,
    String? afterKey,
  }) {
    if (offset < 0 || limit < 1 || limit > 1000)
      throw ArgumentError('Invalid internal sync page');
    return db.syncObjectRecords
        .filter()
        .objectKeyGreaterThan(afterKey ?? '')
        .sortByObjectKey()
        .offset(offset)
        .limit(limit)
        .objectKeyProperty()
        .findAllSync();
  }

  @override
  int syncCipherByteCount() =>
      db.syncObjectRecords.where().cipherLengthProperty().sumSync() +
      db.syncRootRecords.where().manifestLengthProperty().sumSync();
  @override
  int syncPreparedByteCount() =>
      db.syncObjectRecords.where().preparedLengthProperty().sumSync();
  @override
  int syncReservedByteCount() =>
      db.syncObjectRecords.where().reservedLengthProperty().sumSync() +
      db.syncRootRecords.where().manifestLengthProperty().sumSync();
  @override
  int syncMissingByteCount() =>
      db.syncObjectRecords.where().reservedLengthProperty().sumSync() -
      db.syncObjectRecords.where().cipherLengthProperty().sumSync();
  @override
  void putSyncState(SyncStateRecord value) =>
      db.syncStateRecords.putSync(value);
  @override
  void putSyncSecrets(SyncSecretRecord value) =>
      db.syncSecretRecords.putSync(value);
  @override
  void putSyncRoot(SyncRootRecord value) {
    value.manifestLength = value.manifestCiphertext.length;
    db.syncRootRecords.putByRootIdSync(value);
  }

  @override
  void putSyncObject(SyncObjectRecord value) {
    value.cipherLength = value.cipherBytes.length;
    if (value.reservedLength < value.cipherLength)
      value.reservedLength = value.cipherLength;
    value.preparedLength = value.locallyPreparedCredential?.length ?? 0;
    db.syncObjectRecords.putByObjectKeySync(value);
  }

  @override
  void deleteSyncRoot(String id) => db.syncRootRecords.deleteByRootIdSync(id);
  @override
  void deleteSyncObject(String key) =>
      db.syncObjectRecords.deleteByObjectKeySync(key);
  @override
  SoftwareCardRecord? softwareCard(String id) =>
      db.softwareCardRecords.getBySoftwareIdSync(id);
  @override
  int softwareCardCount({String? profileId}) => profileId == null
      ? db.softwareCardRecords.countSync()
      : db.softwareCardRecords.where().profileIdEqualTo(profileId).countSync();
  @override
  List<SoftwareCardRecord> softwareCards(
    String profileId, {
    int offset = 0,
    int limit = 100,
  }) => db.softwareCardRecords
      .where()
      .profileIdEqualTo(profileId)
      .sortByCreatedAt()
      .thenBySoftwareId()
      .offset(offset)
      .limit(limit)
      .findAllSync();
  @override
  List<SoftwareEventRecord> softwareEvents(
    String profileId, {
    String? softwareId,
    int offset = 0,
    int limit = 100,
  }) {
    if (softwareId == null) {
      return db.softwareEventRecords
          .where()
          .profileIdEqualTo(profileId)
          .sortByCreatedAtDesc()
          .thenByEventIdDesc()
          .offset(offset)
          .limit(limit)
          .findAllSync();
    }
    return db.softwareEventRecords
        .where()
        .softwareIdEqualTo(softwareId)
        .filter()
        .profileIdEqualTo(profileId)
        .sortByCreatedAtDesc()
        .thenByEventIdDesc()
        .offset(offset)
        .limit(limit)
        .findAllSync();
  }

  @override
  int softwareEventCount() => db.softwareEventRecords.countSync();
  @override
  void putSoftwareCard(SoftwareCardRecord value, {bool fromCheck = false}) {
    if (!fromCheck)
      beforeCardChange(softwareCard(value.softwareId), deleting: false);
    db.softwareCardRecords.putSync(value);
    domainChanged = true;
  }

  @override
  void deleteSoftwareCard(String id) {
    beforeCardChange(softwareCard(id), deleting: true);
    if (db.softwareCardRecords.deleteBySoftwareIdSync(id)) domainChanged = true;
  }

  @override
  void putSoftwareEvent(SoftwareEventRecord value) {
    db.softwareEventRecords.putSync(value);
    domainChanged = true;
  }

  @override
  void pruneSoftwareEvents(int keep) {
    final excess = softwareEventCount() - keep;
    if (excess > 0) {
      db.softwareEventRecords
          .where()
          .sortByCreatedAt()
          .thenByEventId()
          .limit(excess)
          .deleteAllSync();
      domainChanged = true;
    }
  }

  PayloadBlocks _blocks(String owner, String field) => PayloadBlocks(
    owner,
    field,
    () => db.payloadBlocks.where().ownerEqualTo(owner).findAllSync(),
    (block) => db.payloadBlocks.putSync(block),
    (ids) => db.payloadBlocks.deleteAllSync(ids),
  );

  void _clearBlocks(String owner) {
    db.payloadBlocks.where().ownerEqualTo(owner).deleteAllSync();
  }

  JournalSource _expandJournal(JournalSource source) {
    try {
      source.payload = _blocks(
        'j:${source.sourceId}',
        'entries',
      ).expand(source.payload);
    } on FormatException {
      // Keep the invalid marker so the owner can isolate this source.
    }
    return source;
  }

  @override
  List<JournalSource> journalSources() =>
      db.journalSources.where().findAllSync().map(_expandJournal).toList();
  @override
  JournalSource? journalSource(String sourceId) {
    final source = db.journalSources.getBySourceIdSync(sourceId);
    return source == null ? null : _expandJournal(source);
  }

  @override
  void putJournalSource(JournalSource value) {
    final original = value.payload;
    if (original.startsWith(PayloadBlocks.marker))
      throw const FormatException('Invalid journal blocks');
    value.payload = _blocks('j:${value.sourceId}', 'entries').store(original);
    try {
      db.journalSources.putSync(value);
    } finally {
      value.payload = original;
    }
  }

  @override
  void deleteJournalSource(String sourceId) {
    _clearBlocks('j:$sourceId');
    db.journalSources.deleteBySourceIdSync(sourceId);
  }

  @override
  MonitoringHistoryRecord? history(String id) {
    final value = db.monitoringHistoryRecords.getByProfileIdSync(id);
    if (value != null)
      value.payload = _blocks('h:$id', 'points').expand(value.payload);
    return value;
  }

  @override
  void putHistory(MonitoringHistoryRecord value) {
    final original = value.payload;
    value.payload = _blocks('h:${value.profileId}', 'points').store(original);
    try {
      db.monitoringHistoryRecords.putSync(value);
    } finally {
      value.payload = original;
    }
  }

  @override
  AppSettings get settings =>
      db.appSettings.getSync(1) ??
      (throw const OperationFailure(FailureCode.storageUnavailable));
  @override
  SecurityState get security =>
      db.securityStates.getSync(1) ??
      (throw const OperationFailure(FailureCode.storageUnavailable));
  @override
  List<Profile> profiles() => db.profiles.where().findAllSync();
  @override
  Profile? profile(String id) => db.profiles.getByProfileIdSync(id);
  @override
  Credential? credential(String id) => db.credentials.getByCredentialIdSync(id);
  @override
  EndpointTrust? endpoint(String id) =>
      db.endpointTrusts.getByEndpointIdSync(id);
  @override
  McpGrant? grant(String id) => db.mcpGrants.getByClientIdSync(id);
  @override
  List<McpGrant> grants() => db.mcpGrants.where().findAllSync();
  @override
  MutationReceipt? receipt(String clientId, String mutationId) =>
      db.mutationReceipts.getByClientIdMutationIdSync(clientId, mutationId);
  @override
  List<MutationReceipt> receipts() => db.mutationReceipts.where().findAllSync();
  @override
  int unexpiredReceiptCount(int utcNow) =>
      db.mutationReceipts.where().expiresAtGreaterThan(utcNow).countSync();
  @override
  int pruneExpiredReceipts(int utcNow) => db.mutationReceipts
      .where()
      .expiresAtLessThan(utcNow, include: true)
      .deleteAllSync();
  @override
  void putSettings(AppSettings v) {
    if (!v.mcpEnabled && settings.mcpEnabled) cancelChecks(at: checkNow);
    db.appSettings.putSync(v);
  }

  @override
  void putSecurity(SecurityState v) {
    beforeSecurityChange(v);
    db.securityStates.putSync(v);
  }

  @override
  void putProfile(Profile v) {
    final old = db.profiles.getByProfileIdSync(v.profileId);
    beforeProfileUpdate(old, v);
    if (old != null && old.connectionRevision != v.connectionRevision) {
      _clearBlocks('h:${v.profileId}');
      db.monitoringHistoryRecords.deleteByProfileIdSync(v.profileId);
      for (final source
          in db.journalSources
              .where()
              .profileIdEqualTo(v.profileId)
              .findAllSync()) {
        _clearBlocks('j:${source.sourceId}');
        source.connectionRevision = v.connectionRevision;
        source.payload =
            '{"version":1,"checkpoint":{},"entries":[],"partial":true}';
        db.journalSources.putSync(source);
      }
    }
    db.profiles.putSync(v);
    domainChanged = true;
  }

  @override
  void putCredential(Credential v) {
    db.credentials.putSync(v);
  }

  @override
  void putEndpoint(EndpointTrust v) {
    beforeTrustUpdate(endpoint(v.endpointId), v);
    db.endpointTrusts.putSync(v);
  }

  @override
  void putGrant(McpGrant v) {
    beforeGrantChange(v);
    db.mcpGrants.putSync(v);
  }

  @override
  void putReceipt(MutationReceipt v) {
    db.mutationReceipts.putSync(v);
  }

  @override
  void deleteProfile(String id, {bool replacingCatalog = false}) {
    checkOperationDeletion(id);
    if (!replacingCatalog) removeCatalogMember(id);
    db.historyGuards.where().profileIdEqualTo(id).deleteAllSync();
    final checks = db.checkRecords.where().profileIdEqualTo(id).deleteAllSync();
    final snapshots = db.observationRecords
        .where()
        .profileIdEqualTo(id)
        .deleteAllSync();
    if (checks + snapshots > 0) observationsChanged = true;
    db.operationRecords
        .where()
        .profileIdEqualToAnyKeyDigest(id)
        .deleteAllSync();
    final cards = db.softwareCardRecords
        .where()
        .profileIdEqualTo(id)
        .deleteAllSync();
    final events = db.softwareEventRecords
        .where()
        .profileIdEqualTo(id)
        .deleteAllSync();
    for (final source
        in db.journalSources.where().profileIdEqualTo(id).findAllSync()) {
      deleteJournalSource(source.sourceId);
    }
    _clearBlocks('h:$id');
    db.monitoringHistoryRecords.deleteByProfileIdSync(id);
    if (db.profiles.deleteByProfileIdSync(id) || cards > 0 || events > 0)
      domainChanged = true;
  }

  @override
  void deleteCredential(String id) {
    db.credentials.deleteByCredentialIdSync(id);
  }

  @override
  void deleteEndpoint(String id) {
    db.endpointTrusts.deleteByEndpointIdSync(id);
  }

  @override
  void deleteReceipt(String clientId, String mutationId) {
    db.mutationReceipts.deleteByClientIdMutationIdSync(clientId, mutationId);
  }
}
