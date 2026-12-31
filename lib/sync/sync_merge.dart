import 'dart:async';
import 'dart:convert';

import '../domain/models.dart';
import '../profiles/catalog.dart';
import '../storage/domain_repository.dart';
import 'sync_apply.dart';
import 'sync_json.dart';
import 'sync_models.dart';
import 'sync_recovery.dart';
import 'sync_transport.dart';
import 'sync_wire.dart';

const _invalidMerge = OperationFailure(FailureCode.invalidArgument);
const _staleMerge = OperationFailure(FailureCode.conflict);
const _mergeLimit = OperationFailure(FailureCode.resourceExhausted);

enum SyncMergeChoice { automatic, local, server }

enum SyncMergeSource { local, server }

enum SyncMergeConflictKind {
  firstDifferentId,
  concurrentCreate,
  editEdit,
  deleteEdit,
  catalog,
  missingProfile,
  duplicateCredential,
  duplicateReference,
  limits,
}

final class SyncMergeConflict {
  const SyncMergeConflict(this.reason, {this.kind, this.id});
  final SyncMergeConflictKind reason;
  final String? kind, id;
}

final class SyncMergeCounts {
  const SyncMergeCounts(
    this.profiles,
    this.cards,
    this.legacyMetadataOnlyKeys, {
    this.groups = 0,
    this.tags = 0,
    this.members = 0,
  });
  final int profiles, cards, legacyMetadataOnlyKeys;
  final int groups, tags, members;
  bool get hasCatalog => groups != 0 || tags != 0 || members != 0;
  bool get isEmpty => profiles == 0 && cards == 0 && !hasCatalog;
}

final class SyncMergeChanges {
  const SyncMergeChanges(this.added, this.changed, this.removed);
  static const _zero = SyncMergeCounts(0, 0, 0);
  static const none = SyncMergeChanges(_zero, _zero, _zero);
  final SyncMergeCounts added, changed, removed;
}

// Keep only private fingerprints, UUIDs and the canonical UTF-8 byte count.
// Compare membership using UUIDs so insertions cannot turn a shifted wire
// index into a false reassignment in the consent dialog.
final class _CatalogIndex {
  _CatalogIndex(ServerCatalog catalog) {
    final canonical = utf8.encode(catalog.payload);
    try {
      digest = syncSha256(canonical);
      bytes = canonical.length;
    } finally {
      canonical.fillRange(0, canonical.length, 0);
    }
    for (final g in catalog.groups.values) {
      groups[g.id] = _fingerprint(g.toJson());
    }
    for (final t in catalog.tags.values) {
      tags[t.id] = _fingerprint(t.toJson());
    }
    for (final m in catalog.members.values) {
      members[m.profileId] = _fingerprint([
        m.groupId,
        m.tagIds.toList()..sort(),
      ]);
    }
  }
  late final String digest;
  late final int bytes;
  final groups = <String, String>{},
      tags = <String, String>{},
      members = <String, String>{};
  bool get isEmpty => groups.isEmpty && tags.isEmpty && members.isEmpty;
  static String _fingerprint(Object? value) {
    final bytes = canonicalSyncJson(value);
    try {
      return syncSha256(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}

final class _MergeRecord {
  const _MergeRecord(
    this.kind,
    this.id,
    this._semantic,
    this.bytes,
    this.profileId,
    this.credentialId,
    this.proof,
    this.cipherRef,
  );
  final String kind, id, _semantic;
  final int bytes;
  final String? profileId, credentialId;
  final SyncCredentialProof? proof;
  final SyncBlobRef? cipherRef;
  String get key => '$kind/$id';
}

/// Private native metadata index, no plaintext vault or public semantic digests.
final class SyncMergeSnapshot {
  SyncMergeSnapshot._(
    this.context,
    this.localFence,
    this.manifest,
    this.rootVersion,
    this._catalog,
    Map<String, _MergeRecord> records,
  ) : _records = Map.unmodifiable(records);
  final SyncVaultContext context;
  final SyncTransferSnapshot? localFence;
  final SyncManifest? manifest;
  final int rootVersion;
  final _CatalogIndex _catalog;
  final Map<String, _MergeRecord> _records;

  /// Rebind only an identical outgoing snapshot, never just matching counts.
  bool sameExportAs(SyncMergeSnapshot other) =>
      isLocal &&
      other.isLocal &&
      identical(context, other.context) &&
      localFence!.syncGeneration == other.localFence!.syncGeneration &&
      _catalog.digest == other._catalog.digest &&
      _sameSet(_records, other._records) &&
      _records.entries.every(
        (e) => e.value.proof == other._records[e.key]!.proof,
      );

  bool get isLocal => localFence != null;
  int get revision => manifest?.revision ?? 0;
  SyncMergeCounts get counts => _counts(_records.values, _catalog);
}

/// Caller supplies authenticated/validated remote content and T012 proof for
/// profiles. Only IDs, private semantic hashes, relationships and refs survive.
final class SyncMergeSnapshotBuilder {
  SyncMergeSnapshotBuilder.local(
    SyncTransferSnapshot source, {
    required ServerCatalog catalog,
  }) : context = source.context,
       _catalog = _CatalogIndex(catalog),
       localFence = source,
       manifest = null,
       _root = null;
  SyncMergeSnapshotBuilder.remote(
    this.context,
    PortableSyncRoot root,
    SyncManifest value,
  ) : localFence = null,
      _catalog = _CatalogIndex(root.catalog),
      manifest = value,
      _root = root {
    if (value.vaultId != context.fence.identity.vaultId) throw _invalidMerge;
    PortableSyncRoot.parse(
      root.toJson(),
      identity: context.fence.identity,
      snapshotId: value.snapshotId,
      revision: value.revision,
      publicObjects: value.objects,
      publicRoot: value.root,
    );
    for (final entry in root.entries) {
      _expected['${entry.kind}/${entry.id}'] = entry;
    }
  }
  SyncMergeSnapshotBuilder.emptyRemote(this.context)
    : localFence = null,
      _catalog = _CatalogIndex(ServerCatalog.empty()),
      manifest = null,
      _root = null;
  final SyncVaultContext context;
  final SyncTransferSnapshot? localFence;
  final SyncManifest? manifest;
  final PortableSyncRoot? _root;
  final _CatalogIndex _catalog;
  final _records = <String, _MergeRecord>{};
  final _expected = <String, SyncRootEntry>{};
  final _index = SyncContentIndex();
  bool _finished = false;
  void add(
    PortableSyncContent content, {
    SyncRootEntry? encryptedRef,
    SyncCredentialProof? proof,
  }) {
    if (_finished || localFence == null && _root == null) throw _invalidMerge;
    if (_records.length >= 11000) throw _mergeLimit;
    if (content is PortableSyncProfile) {
      if (proof == null ||
          (content.credentialKind == 'password') !=
              (proof == SyncCredentialProof.password))
        throw _invalidMerge;
    } else if (proof != null) {
      throw _invalidMerge;
    }
    final key = '${content.kind}/${content.id}';
    if (_records.containsKey(key)) throw _invalidMerge;
    if (localFence != null) {
      if (encryptedRef != null) throw _invalidMerge;
    } else {
      final expected = _expected[key];
      if (encryptedRef == null ||
          expected == null ||
          expected.kind != encryptedRef.kind ||
          expected.id != encryptedRef.id ||
          expected.sha256 != encryptedRef.sha256 ||
          expected.bytes != encryptedRef.bytes)
        throw _invalidMerge;
      _index.add(content, expected: encryptedRef);
    }
    final canonical = canonicalSyncJson(content.toJson());
    try {
      if (canonical.length + 28 > syncMaxObjectBytes) throw _mergeLimit;
      _records[key] = _MergeRecord(
        content.kind,
        content.id,
        syncSha256(canonical),
        canonical.length + 28,
        content is PortableSyncCard ? content.profileId : null,
        content is PortableSyncProfile ? content.credentialId : null,
        proof,
        encryptedRef == null
            ? null
            : SyncBlobRef(encryptedRef.sha256, encryptedRef.bytes),
      );
    } finally {
      canonical.fillRange(0, canonical.length, 0);
    }
  }

  SyncMergeSnapshot finish() {
    if (_finished) throw _invalidMerge;
    final conflicts = _graphConflicts(_records, _catalog);
    if (conflicts.isNotEmpty)
      throw conflicts.any((c) => c.reason == SyncMergeConflictKind.limits)
          ? _mergeLimit
          : _invalidMerge;
    final root = _root;
    if (root != null) _index.finish(root);
    _finished = true;
    return SyncMergeSnapshot._(
      context,
      localFence,
      manifest,
      root?.version ?? 0,
      _catalog,
      _records,
    );
  }
}

SyncMergeCounts _counts(
  Iterable<_MergeRecord> records,
  _CatalogIndex catalog, {
  _CatalogIndex? relativeTo,
  bool changed = false,
}) {
  var profiles = 0, cards = 0, legacy = 0;
  for (final record in records) {
    if (record.kind == 'profile')
      profiles++;
    else
      cards++;
    if (record.proof == SyncCredentialProof.encryptedLegacyMetadataOnly)
      legacy++;
  }
  int count(Map<String, String> values, Map<String, String>? baseline) =>
      baseline == null
      ? values.length
      : values.entries
            .where(
              (e) => changed
                  ? baseline.containsKey(e.key) && baseline[e.key] != e.value
                  : !baseline.containsKey(e.key),
            )
            .length;
  return SyncMergeCounts(
    profiles,
    cards,
    legacy,
    groups: count(catalog.groups, relativeTo?.groups),
    tags: count(catalog.tags, relativeTo?.tags),
    members: count(catalog.members, relativeTo?.members),
  );
}

bool _same(_MergeRecord? a, _MergeRecord? b) =>
    a == null ? b == null : b != null && a._semantic == b._semantic;
bool _sameSet(Map<String, _MergeRecord> a, Map<String, _MergeRecord> b) =>
    a.length == b.length &&
    a.entries.every((entry) => _same(entry.value, b[entry.key]));

List<SyncMergeConflict> _graphConflicts(
  Map<String, _MergeRecord> records,
  _CatalogIndex catalog,
) {
  final counts = _counts(records.values, catalog);
  if (counts.profiles > 1000 || counts.cards > 10000 || records.length > 11000)
    return [const SyncMergeConflict(SyncMergeConflictKind.limits)];
  final profiles = <String>{},
      credentials = <String>{},
      hashes = <String>{},
      cards = <String, int>{};
  final result = <SyncMergeConflict>[];
  var bytes = 0;
  for (final record in records.values) {
    bytes += record.bytes;
    if (record.kind == 'profile') {
      profiles.add(record.id);
      if (!credentials.add(record.credentialId!))
        result.add(
          SyncMergeConflict(
            SyncMergeConflictKind.duplicateCredential,
            kind: record.kind,
            id: record.id,
          ),
        );
    } else {
      cards.update(record.profileId!, (count) => count + 1, ifAbsent: () => 1);
    }
    if (record.cipherRef != null && !hashes.add(record.cipherRef!.sha256))
      result.add(
        SyncMergeConflict(
          SyncMergeConflictKind.duplicateReference,
          kind: record.kind,
          id: record.id,
        ),
      );
  }
  for (final record in records.values.where(
    (record) => record.kind == 'software',
  )) {
    if (!profiles.contains(record.profileId))
      result.add(
        SyncMergeConflict(
          SyncMergeConflictKind.missingProfile,
          kind: record.kind,
          id: record.id,
        ),
      );
  }
  if (catalog.members.keys.any((id) => !profiles.contains(id))) {
    result.add(
      const SyncMergeConflict(
        SyncMergeConflictKind.missingProfile,
        kind: 'catalog',
      ),
    );
  }
  if (cards.values.any((count) => count > 1000) || bytes > syncMaxHeadBytes)
    result.add(const SyncMergeConflict(SyncMergeConflictKind.limits));
  return result;
}

({bool publish, int version}) _checkTarget(
  SyncMergeSnapshot remote,
  Map<String, _MergeRecord> records,
  _CatalogIndex catalog,
) {
  final publish =
      remote.manifest == null ||
      catalog.digest != remote._catalog.digest ||
      !_sameSet(records, remote._records);
  final version = remote.rootVersion == 2 || !catalog.isEmpty ? 2 : 1;
  final revision = remote.revision + (publish ? 1 : 0);
  if (revision < 1 || revision > syncMaxInteger) throw _mergeLimit;
  final context = remote.context;
  final ordered = records.values.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  // Size calculation only: future snapshot UUID/hash fields have fixed ASCII
  // lengths. These placeholders are never encrypted, stored or sent as a root.
  final bytes = canonicalSyncJson({
    'version': version,
    'accountId': context.fence.identity.accountId,
    'vaultId': context.fence.identity.vaultId,
    'snapshotId': '00000000-0000-4000-8000-000000000000',
    'revision': revision,
    'objects': ordered
        .map(
          (record) => {
            'kind': record.kind,
            'id': record.id,
            'sha256': record.cipherRef?.sha256 ?? '0' * 64,
            'bytes': record.bytes,
          },
        )
        .toList(),
  });
  try {
    final rootBytes =
        bytes.length +
        28 +
        (version == 1 ? 0 : ',"catalog":'.length + catalog.bytes);
    if (rootBytes > syncMaxRootBytes ||
        ordered.fold(rootBytes, (sum, record) => sum + record.bytes) >
            syncMaxHeadBytes)
      throw _mergeLimit;
    return (publish: publish, version: version);
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

SyncMergeChanges _changes(
  SyncMergeSnapshot source,
  Map<String, _MergeRecord> to,
  _CatalogIndex catalog,
) {
  final from = source._records;
  return SyncMergeChanges(
    _counts(
      to.entries.where((e) => !from.containsKey(e.key)).map((e) => e.value),
      catalog,
      relativeTo: source._catalog,
    ),
    _counts(
      to.entries
          .where((e) => from.containsKey(e.key) && !_same(e.value, from[e.key]))
          .map((e) => e.value),
      catalog,
      relativeTo: source._catalog,
      changed: true,
    ),
    _counts(
      from.entries.where((e) => !to.containsKey(e.key)).map((e) => e.value),
      source._catalog,
      relativeTo: catalog,
    ),
  );
}

final class SyncMergeSelection {
  const SyncMergeSelection._(this._record, this.source);
  final _MergeRecord _record;
  final SyncMergeSource source;
  String get kind => _record.kind;
  String get id => _record.id;
  int get cipherBytes => _record.bytes;
  SyncBlobRef? get cipherRef => _record.cipherRef;
  SyncCredentialProof? get proof => _record.proof;
  bool matchesContent(PortableSyncContent content) {
    if (content.kind != kind || content.id != id) return false;
    final bytes = canonicalSyncJson(content.toJson());
    try {
      return bytes.length + 28 == cipherBytes &&
          syncSha256(bytes) == _record._semantic;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}

final class SyncMergeTarget {
  SyncMergeTarget._(
    List<SyncMergeSelection> records,
    this.needsPublication,
    this.needsLocalApply,
    this.catalogSource,
    this._catalogDigest,
    this._localDigest,
    this.rootVersion,
  ) : records = List.unmodifiable(records);
  final List<SyncMergeSelection> records;
  final bool needsPublication, needsLocalApply;
  final SyncMergeSource catalogSource;
  final String _catalogDigest, _localDigest;
  final int rootVersion;

  bool matchesCatalog(ServerCatalog catalog, {required ServerCatalog local}) =>
      _matches(local, _localDigest) &&
      (identical(catalog, local)
          ? _localDigest == _catalogDigest
          : _matches(catalog, _catalogDigest));

  static bool _matches(ServerCatalog catalog, String digest) {
    final bytes = utf8.encode(catalog.payload);
    try {
      return syncSha256(bytes) == digest;
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }
}

final class SyncMergePlan {
  SyncMergePlan._(
    this.local,
    this.remote,
    this.base,
    this._automatic,
    this._sides,
    this._catalogSource,
    List<SyncMergeConflict> conflicts,
  ) : conflicts = List.unmodifiable(conflicts);
  final SyncMergeSnapshot local, remote;
  final SyncMergeSnapshot? base;
  final Map<String, _MergeRecord> _automatic;
  final Map<String, SyncMergeSource> _sides;
  final SyncMergeSource _catalogSource;
  _CatalogIndex get _automaticCatalog => _catalogSource == SyncMergeSource.local
      ? local._catalog
      : remote._catalog;
  final List<SyncMergeConflict> conflicts;
  bool get requiresConsent =>
      base == null ||
      conflicts.isNotEmpty ||
      remote.rootVersion != 2 && !_automaticCatalog.isEmpty;

  // A local deletion with a retained base belongs to three-way merge.
  // Never infer an empty vault from a filtered UI list or a missing snapshot.
  bool get _pureInitialDownload =>
      base == null &&
      local._records.isEmpty &&
      local._catalog.isEmpty &&
      remote.revision > 0 &&
      (remote._records.isNotEmpty || !remote._catalog.isEmpty) &&
      conflicts.isEmpty &&
      _automaticCatalog.digest == remote._catalog.digest &&
      _sameSet(_automatic, remote._records);

  factory SyncMergePlan.build({
    required SyncMergeSnapshot local,
    required SyncMergeSnapshot remote,
    SyncMergeSnapshot? base,
  }) {
    if (!local.isLocal ||
        remote.isLocal ||
        base?.isLocal == true ||
        base != null && base.manifest == null)
      throw _invalidMerge;
    final identity = local.context.fence.identity;
    for (final snapshot in [remote, if (base != null) base]) {
      final other = snapshot.context.fence.identity;
      if (identity.serviceOrigin != other.serviceOrigin ||
          identity.accountId != other.accountId ||
          identity.vaultId != other.vaultId)
        throw _invalidMerge;
    }
    if (base != null && base.revision > remote.revision) throw _staleMerge;
    if (base?.rootVersion == 2 && remote.rootVersion != 2) throw _invalidMerge;
    final keys = <String>{
      ...local._records.keys,
      ...remote._records.keys,
      ...?base?._records.keys,
    }.toList()..sort();
    final merged = <String, _MergeRecord>{},
        sides = <String, SyncMergeSource>{},
        conflicts = <SyncMergeConflict>[];
    for (final key in keys) {
      final l = local._records[key],
          r = remote._records[key],
          b = base?._records[key];
      _MergeRecord? chosen;
      SyncMergeSource? side;
      if (_same(l, r)) {
        chosen = r;
        side = SyncMergeSource.server;
      } else if (base == null) {
        if (l == null) {
          chosen = r;
          side = SyncMergeSource.server;
        } else if (r == null) {
          chosen = l;
          side = SyncMergeSource.local;
        } else {
          conflicts.add(
            SyncMergeConflict(
              SyncMergeConflictKind.firstDifferentId,
              kind: l.kind,
              id: l.id,
            ),
          );
        }
      } else if (_same(l, b)) {
        chosen = r;
        side = SyncMergeSource.server;
      } else if (_same(r, b)) {
        chosen = l;
        side = SyncMergeSource.local;
      } else {
        final value = l ?? r!;
        conflicts.add(
          SyncMergeConflict(
            l == null || r == null
                ? SyncMergeConflictKind.deleteEdit
                : b == null
                ? SyncMergeConflictKind.concurrentCreate
                : SyncMergeConflictKind.editEdit,
            kind: value.kind,
            id: value.id,
          ),
        );
      }
      if (chosen != null) {
        merged[key] = chosen;
        sides[key] = side!;
      }
    }
    final left = local._catalog,
        right = remote._catalog,
        prior = base?._catalog;
    var catalogSource = SyncMergeSource.server;
    if (left.digest != right.digest && left.digest != prior?.digest) {
      if (right.digest == prior?.digest || prior == null && right.isEmpty) {
        catalogSource = SyncMergeSource.local;
      } else if (prior != null || !left.isEmpty) {
        conflicts.add(const SyncMergeConflict(SyncMergeConflictKind.catalog));
      }
    }
    final catalog = catalogSource == SyncMergeSource.local ? left : right;
    if (conflicts.isEmpty) {
      conflicts.addAll(_graphConflicts(merged, catalog));
      if (conflicts.isEmpty) {
        try {
          _checkTarget(remote, merged, catalog);
        } on OperationFailure {
          conflicts.add(const SyncMergeConflict(SyncMergeConflictKind.limits));
        }
      }
    }
    return SyncMergePlan._(
      local,
      remote,
      base,
      Map.unmodifiable(merged),
      Map.unmodifiable(sides),
      catalogSource,
      conflicts,
    );
  }

  bool get _localAvailable {
    if (conflicts.isEmpty) return true;
    try {
      _checkTarget(remote, local._records, local._catalog);
      return true;
    } on OperationFailure {
      return false;
    }
  }

  SyncMergeTarget resolve(SyncMergeChoice choice) {
    if (choice == SyncMergeChoice.automatic && conflicts.isNotEmpty)
      throw _staleMerge;
    final records = switch (choice) {
      SyncMergeChoice.local => local._records,
      SyncMergeChoice.server => remote._records,
      SyncMergeChoice.automatic => _automatic,
    };
    final catalogSource = switch (choice) {
      SyncMergeChoice.local => SyncMergeSource.local,
      SyncMergeChoice.server => SyncMergeSource.server,
      SyncMergeChoice.automatic => _catalogSource,
    };
    final catalog = catalogSource == SyncMergeSource.local
        ? local._catalog
        : remote._catalog;
    final target = _checkTarget(remote, records, catalog);
    final sorted = records.values.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return SyncMergeTarget._(
      sorted
          .map(
            (record) => SyncMergeSelection._(
              record,
              choice == SyncMergeChoice.local
                  ? SyncMergeSource.local
                  : choice == SyncMergeChoice.server
                  ? SyncMergeSource.server
                  : _sides[record.key]!,
            ),
          )
          .toList(),
      target.publish,
      catalog.digest != local._catalog.digest ||
          !_sameSet(records, local._records),
      catalogSource,
      catalog.digest,
      local._catalog.digest,
      target.version,
    );
  }
}

/// Safe UI projection: counts/IDs/reasons, no content values or semantic hashes.
final class SyncMergePreview {
  SyncMergePreview._(
    SyncMergePlan plan, {
    required this.baseUnavailable,
    required bool initialDownload,
    required bool retiring,
  }) : local = plan.local.counts,
       server = plan.remote.counts,
       merged = plan.conflicts.isEmpty
           ? _counts(plan._automatic.values, plan._automaticCatalog)
           : null,
       automaticChanges = plan.conflicts.isEmpty
           ? _changes(plan.local, plan._automatic, plan._automaticCatalog)
           : null,
       serverChanges = _changes(
         plan.local,
         plan.remote._records,
         plan.remote._catalog,
       ),
       localToService = _changes(
         plan.remote,
         plan.local._records,
         plan.local._catalog,
       ),
       automaticOnService = plan.conflicts.isEmpty
           ? _changes(plan.remote, plan._automatic, plan._automaticCatalog)
           : null,
       conflicts = plan.conflicts,
       localAvailable = plan._localAvailable,
       _remoteV2 = plan.remote.rootVersion == 2,
       remoteRevision = plan.remote.revision,
       requiresConsent = retiring || plan.requiresConsent && !initialDownload;
  final SyncMergeCounts local, server;
  final SyncMergeCounts? merged;
  final SyncMergeChanges? automaticChanges;
  final SyncMergeChanges serverChanges;
  final SyncMergeChanges localToService;
  final SyncMergeChanges? automaticOnService;
  final List<SyncMergeConflict> conflicts;
  final int remoteRevision;
  final bool requiresConsent, baseUnavailable, localAvailable;
  final bool _remoteV2;
  bool upgradesCatalog(SyncMergeChoice choice) =>
      !_remoteV2 &&
      switch (choice) {
        SyncMergeChoice.automatic => merged?.hasCatalog ?? false,
        SyncMergeChoice.local => local.hasCatalog,
        SyncMergeChoice.server => false,
      };
}

enum SyncMergePhase { idle, checking, preview, executing, stale, error }

final class SyncMergeView {
  const SyncMergeView(this.phase, {this.preview, this.errorCode});
  final SyncMergePhase phase;
  final SyncMergePreview? preview;
  final String? errorCode;
}

/// Single-use native execution scope. Check inside the actual freeze/apply write;
/// after freezing, publication uses durable immutable pending-intent fences (T013).
final class SyncMergeAuthorization {
  SyncMergeAuthorization._(
    this.source,
    this.remoteManifest,
    this.target,
    this.cancellation,
    this._guard,
  );
  final SyncTransferSnapshot source;
  final SyncManifest? remoteManifest;
  final SyncMergeTarget target;
  final SyncCancellation cancellation;
  final void Function() _guard;
  bool _active = true;
  void check() {
    if (!_active) throw const SyncTransportCancelled();
    _guard();
  }

  bool isCurrent() {
    try {
      check();
      return true;
    } catch (_) {
      return false;
    }
  }
}

final class SyncMergeController {
  SyncMergeController({
    required this.repository,
    required this.access,
    required this.keyReady,
  });
  final DomainRepository repository;
  final SyncVaultAccess access;
  final bool Function() keyReady;
  final _changes = StreamController<SyncMergeView>.broadcast();
  SyncMergeView _view = const SyncMergeView(SyncMergePhase.idle);
  SyncMergeView get view => _view;
  Stream<SyncMergeView> get changes => _changes.stream;
  SyncMergePlan? _plan;
  SyncMergePreview? _preview;
  SyncCancellation _cancel = SyncCancellation();
  int _generation = 0;
  bool _disposed = false, _consumed = false, _executing = false;
  void _emit(SyncMergePhase phase, {SyncMergePreview? preview, String? error}) {
    if (_disposed) return;
    _view = SyncMergeView(phase, preview: preview, errorCode: error);
    _changes.add(_view);
  }

  void cancel() {
    _generation++;
    _cancel.cancel();
    _cancel = SyncCancellation();
    _plan = null;
    _preview = null;
    _consumed = false;
    _emit(SyncMergePhase.idle);
  }

  void dispose() {
    if (_disposed) return;
    cancel();
    _disposed = true;
    unawaited(_changes.close());
  }

  void _ownerGuard(int generation, SyncTransferSnapshot source) {
    if (_disposed || generation != _generation || _cancel.cancelled)
      throw const SyncTransportCancelled();
    access.guardVaultContext(source.context);
  }

  void _guard(int generation, SyncTransferSnapshot source) {
    _ownerGuard(generation, source);
    if (!repository.read(
      (r) =>
          r.settings.dataRevision == source.dataRevision &&
          r.syncState.syncGeneration == source.syncGeneration,
    ))
      throw _staleMerge;
  }

  bool _headMatches(SyncMergeSnapshot remote, SyncHead head) {
    if (head.vaultId != remote.context.fence.identity.vaultId ||
        head.revision != remote.revision ||
        head.revision < repository.read((r) => r.syncState.baseRevision))
      return false;
    final a = remote.manifest, b = head.manifest;
    if (a == null || b == null) return a == null && b == null;
    if (a.snapshotId != b.snapshotId ||
        a.root.sha256 != b.root.sha256 ||
        a.root.bytes != b.root.bytes ||
        a.objects.length != b.objects.length)
      return false;
    for (var i = 0; i < a.objects.length; i++) {
      if (a.objects[i].sha256 != b.objects[i].sha256 ||
          a.objects[i].bytes != b.objects[i].bytes)
        return false;
    }
    return true;
  }

  Future<SyncMergePreview> propose({
    required SyncMergeSnapshot local,
    required SyncMergeSnapshot remote,
    SyncMergeSnapshot? base,
  }) async {
    if (_disposed) throw const SyncTransportCancelled();
    cancel();
    final generation = _generation;
    final source = local.localFence;
    if (source == null) throw _invalidMerge;
    _guard(generation, source);
    access.guardVaultContext(remote.context);
    if (base != null) access.guardVaultContext(base.context);
    _emit(SyncMergePhase.checking);
    try {
      final plan = SyncMergePlan.build(
        local: local,
        remote: remote,
        base: base,
      );
      final head = await access.readVaultHead(source.context, _cancel);
      _guard(generation, source);
      if (!_headMatches(remote, head)) throw _staleMerge;
      final state = repository.read((r) => r.syncState);
      if (state.catalogVaultId != null &&
          (state.catalogVaultId != source.context.fence.identity.vaultId ||
              remote.rootVersion != 2 ||
              base != null && base.rootVersion != 2)) {
        throw _invalidMerge;
      }
      final preview = SyncMergePreview._(
        plan,
        baseUnavailable: base == null && state.baseRevision > 0,
        retiring: state.pendingUploadRetiring,
        initialDownload:
            plan._pureInitialDownload &&
            state.baseRevision == 0 &&
            state.baseRootId == null &&
            state.pendingRootId == null &&
            !state.pendingUploadRetiring,
      );
      _plan = plan;
      _preview = preview;
      _emit(SyncMergePhase.preview, preview: preview);
      return preview;
    } catch (error) {
      if (!_disposed && generation == _generation)
        _emit(
          SyncMergePhase.stale,
          error: error is OperationFailure ? error.code.wire : 'MERGE_FAILED',
        );
      rethrow;
    }
  }

  Future<T> confirm<T>(
    SyncMergePreview preview,
    SyncMergeChoice choice,
    Future<T> Function(SyncMergeAuthorization authorization) execute,
  ) async {
    final plan = _plan, generation = _generation;
    if (_disposed || plan == null || !identical(preview, _preview) || _consumed)
      throw _staleMerge;
    if (_executing)
      throw const OperationFailure(
        FailureCode.resourceExhausted,
        retryable: true,
      );
    final source = plan.local.localFence!;
    _guard(generation, source);
    if (!keyReady()) throw const OperationFailure(FailureCode.authRequired);
    final target = plan.resolve(choice);
    _executing = true;
    SyncMergeAuthorization? authorization;
    try {
      final head = await access.readVaultHead(source.context, _cancel);
      _guard(generation, source);
      if (!_headMatches(plan.remote, head)) throw _staleMerge;
      if (!keyReady()) throw const OperationFailure(FailureCode.authRequired);
      _consumed = true;
      authorization = SyncMergeAuthorization._(
        source,
        plan.remote.manifest,
        target,
        _cancel,
        () {
          _guard(generation, source);
          if (!keyReady())
            throw const OperationFailure(FailureCode.authRequired);
        },
      );
      _emit(SyncMergePhase.executing, preview: preview);
      final result = await execute(authorization);
      _ownerGuard(generation, source);
      _plan = null;
      _preview = null;
      _emit(SyncMergePhase.idle);
      return result;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        _consumed = true;
        _emit(
          error is OperationFailure && error.code == FailureCode.conflict
              ? SyncMergePhase.stale
              : SyncMergePhase.error,
          preview: preview,
          error: error is OperationFailure ? error.code.wire : 'MERGE_FAILED',
        );
      }
      rethrow;
    } finally {
      authorization?._active = false;
      _executing = false;
    }
  }
}
