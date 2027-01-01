import 'package:isar_community/isar.dart';

import 'store_manifest.dart';

part 'records.g.dart';

@collection
class AppSettings {
  Id id = 1;
  int logicalFormat = currentStorageFormat;
  int settingsRevision = 1;
  int dataRevision = 1;
  int profilesListRevision = 1;
  String theme = 'dark';
  String? terminalConfiguration;
  bool mcpEnabled = false;
  int createdAt = DateTime.now().toUtc().millisecondsSinceEpoch;
  int lastSuccessfulOpenAt = DateTime.now().toUtc().millisecondsSinceEpoch;
}

@collection
class Profile {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String profileId = '';
  int profileRevision = 1;
  int connectionRevision = 1;
  String displayName = '';
  String normalizedHost = '';
  String originalHost = '';
  int port = 22;
  String username = '';
  String authKind = 'password';
  String credentialId = '';
  bool syncAutoBlocked = false;
  bool allowClassicalSsh = false;
  @Index()
  String endpointId = '';
  int createdAt = 0;
  int updatedAt = 0;
}

@collection
class Credential {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String credentialId = '';
  @Index(unique: true)
  String profileId = '';
  String kind = 'password';
  List<byte> protectedBytes = [];
  String? publicKeyType;
  int? publicKeyBits;
  List<byte>? publicKeyBytes;
  int secretRevision = 1;
}

@collection
class EndpointTrust {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String endpointId = '';
  @Index(unique: true, composite: [CompositeIndex('port')])
  String normalizedHost = '';
  int port = 22;
  int trustRevision = 1;
  int observationRevision = 1;
  List<byte>? acceptedKeyBytes;
  String? acceptedType;
  String? acceptedFingerprint;
  int? acceptedAt;
  bool changed = false;
  List<byte>? observedKeyBytes;
  String? observedType;
  String? observedFingerprint;
  int? detectedAt;
  int? lastSeenAt;
  int profileRefCount = 0;
}

@collection
class McpGrant {
  bool codexPlugin = false;
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String clientId = '';
  String name = '';
  int grantVersion = 1;
  int authorizationEpoch = 1;
  List<byte> protectedSecret = [];
  int createdAt = 0;
  @Index()
  int expiresAt = 0;
  int? revokedAt;
  String ownerUserSid = '';
  bool exportPending = true;
}

@collection
class MutationReceipt {
  Id id = Isar.autoIncrement;
  @Index(unique: true, composite: [CompositeIndex('mutationId')])
  String clientId = '';
  String mutationId = '';
  String method = '';
  List<byte> payloadHmac = [];
  int createdAt = 0;
  @Index()
  int expiresAt = 0;
  String resultCode = '';
  List<String> entityIds = [];
  List<int> entityRevisions = [];
  int committedDataRevision = 1;
}

@collection
class SecurityState {
  Id id = 1;
  List<byte> protectedReceiptHmacKey = [];
  String? operationKeyId;
  List<byte>? protectedOperationKey;
  int? operationSequence;
  int? checkSequence;
  int? operationRotation;
  int? checkRotation;
  int authorizationEpoch = 1;
  int lastAuthorizationUtc = 0;
  int minimumClockUtc = 0;
  int? lastClockRollbackAt;
}

@collection
class PayloadBlock {
  Id id = Isar.autoIncrement;
  @Index()
  String owner = '';
  String rows = '';
}

@collection
class MonitoringHistoryRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String profileId = '';
  int connectionRevision = 1;
  String payload = '';
}

/// Every current store open uses the complete current set.
@collection
class JournalSource {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String sourceId = '';
  @Index()
  String profileId = '';
  int connectionRevision = 1;
  String kind = 'journal';
  String target = '';
  String name = '';
  bool enabled = true;
  String payload = '{"version":1,"checkpoint":{},"entries":[],"partial":false}';
}

@collection
class SoftwareCardRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String softwareId = '';
  @Index()
  String profileId = '';
  String endpointId = '';
  String host = '';
  int port = 22;
  String username = '';
  String name = '';
  String? version;
  String? service;
  List<String> dataPaths = [];
  List<String> configPaths = [];
  String? updateInstructions;
  int revision = 1;
  @Index()
  int createdAt = 0;
  int updatedAt = 0;
}

@collection
class SoftwareEventRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String eventId = '';
  @Index()
  String profileId = '';
  String endpointId = '';
  String host = '';
  int port = 22;
  String username = '';
  @Index()
  String? softwareId;
  String? softwareName;
  String kind = 'note';
  String? action;
  String summary = '';
  String? outcome;
  List<String> changedFields = [];
  String actorKind = 'ui';
  String? clientId;
  @Index()
  int createdAt = 0;
}

@collection
class CatalogRecord {
  Id id = 1;
  int catalogRevision = 1;
  String payload = '';
}

@collection
class SyncStateRecord {
  Id id = 1;
  String? serviceOrigin;
  String? accountId;
  String? deviceId;
  String? vaultId;
  String? catalogVaultId;
  int identityGeneration = 1;
  int syncGeneration = 0;
  int ackGeneration = 0;
  int baseRevision = 0;
  String? baseRootId;
  String? pendingRootId;
  String? pendingCommitId;
  String? pendingUploadId;
  String? pendingUploadDeviceId;
  bool pendingUploadRetiring = false;
  String? candidateRootId;
  String? conflictLocalId;
  String? conflictRemoteId;
  int? lastSuccessUtc;
  String? errorCode;
  bool enabled = false;
}

@collection
class SyncRootRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String rootId = '';
  String serviceOrigin = '';
  String accountId = '';
  String vaultId = '';
  String snapshotId = '';
  int remoteRevision = 0;
  String role = 'candidate';
  List<byte> manifestCiphertext = [];
  int manifestLength = 0;
  List<String> objectHashes = [];
  List<int> objectLengths = [];
  int sourceGeneration = 0;
  int createdAt = 0;
}

@collection
class SyncObjectRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String objectKey = '';
  String serviceOrigin = '';
  String accountId = '';
  String vaultId = '';
  String sha256 = '';
  List<byte> cipherBytes = [];
  int cipherLength = 0;
  int reservedLength = 0;
  List<byte>? locallyPreparedCredential;
  int preparedLength = 0;
  String? preparedCredentialId;
  int? preparedAgainstGeneration;
}

@collection
class SyncSecretRecord {
  Id id = 1;
  List<byte>? protectedAccess;
  List<byte>? protectedRefresh;
  List<byte>? protectedStatusProof;
  List<byte>? protectedVaultRootKey;
}

/// A retired history entry still fences retries until its original expiry.
@collection
class HistoryGuard {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String identity = '';
  @Index()
  String profileId = '';
  @Index()
  int endedAt = 0;
  String? fingerprint;
  bool targetChanged = false;
}

/// Local receipts only. No shell text, remote output, paths or cleartext task keys.
@collection
class OperationRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String operationId = '';
  @Index(unique: true, composite: [CompositeIndex('keyDigest')])
  String profileId = '';
  String keyDigest = '';
  String fingerprint = '';
  String clientId = '';
  int grantVersion = 0;
  String? checkId;
  List<byte> protectedMetadata = [];
  String kind = 'exec';
  @Index()
  String state = 'queued';
  int sequence = 0;
  int createdAt = 0;
  int? startedAt;
  int? lastOutputAt;
  @Index()
  int? endedAt;
  int durationMs = 0;
  int? exitCode;
  String? reason;
  bool cancelRequested = false;
  bool truncated = false;
  bool targetChanged = false;
}

/// The stage index plus one is its public sequence. The workspace ordinal
/// is separate so history cursors can exclude later stages of older checks.
@embedded
class CheckStage {
  int ordinal = 0;
  int at = 0;
  String state = '';
  String? fingerprint;
  String? operationId;
  String? blockedReason;
  List<byte> protectedFacts = [];
}

@collection
class CheckRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String checkId = '';
  @Index()
  String profileId = '';
  String? cardId;
  String clientId = '';
  int grantVersion = 1;
  int connectionRevision = 1;
  int? expectedRevision;
  int createdAt = 0;
  @Index()
  int? endedAt;
  List<CheckStage> stages = [];
}

/// A self-contained, encrypted snapshot survives history pruning. The UUID
/// remains the DPAPI purpose discriminator after the parent has expired.
@collection
class ObservationRecord {
  Id id = Isar.autoIncrement;
  @Index(unique: true)
  String targetKey = '';
  @Index()
  String profileId = '';
  String? cardId;
  String checkId = '';
  int? cardRevision;
  int ordinal = 0;
  int at = 0;
  String state = '';
  String? blockedReason;
  List<byte> protectedFacts = [];
}

const workspaceSchemas = [
  CatalogRecordSchema,
  HistoryGuardSchema,
  CheckRecordSchema,
  ObservationRecordSchema,
  OperationRecordSchema,
  AppSettingsSchema,
  ProfileSchema,
  CredentialSchema,
  EndpointTrustSchema,
  McpGrantSchema,
  MutationReceiptSchema,
  SecurityStateSchema,
  PayloadBlockSchema,
  MonitoringHistoryRecordSchema,
  JournalSourceSchema,
  SoftwareCardRecordSchema,
  SoftwareEventRecordSchema,
  SyncStateRecordSchema,
  SyncRootRecordSchema,
  SyncObjectRecordSchema,
  SyncSecretRecordSchema,
];
