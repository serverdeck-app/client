import '../domain/actor.dart';
import '../domain/models.dart';
import '../storage/domain_repository.dart';
import '../storage/records.dart';
import 'catalog.dart';

typedef _CatalogBinding = ({
  int generation,
  String? device,
  (String?, String?, String?) account,
});

/// Native-only context. No public/profile or MCP projection contains this data.
final class CatalogSnapshot {
  CatalogSnapshot._(
    this.catalog,
    this.catalogRevision,
    this.profilesListRevision,
    this.profileRevisions,
    this.blockedProfiles,
    this._actor,
    this._binding,
  );

  factory CatalogSnapshot.capture(Actor actor, DomainRead records) {
    final profiles = records.profiles();
    final revisions = {
      for (final p in profiles) p.profileId: p.profileRevision,
    };
    final saved = records.readCatalog(profileIds: revisions.keys.toSet());
    return CatalogSnapshot._(
      saved.catalog,
      saved.revision,
      records.settings.profilesListRevision,
      Map.unmodifiable(revisions),
      Set.unmodifiable(
        profiles.where((p) => p.syncAutoBlocked).map((p) => p.profileId),
      ),
      actor,
      _identity(records.syncState),
    );
  }

  final ServerCatalog catalog;
  final int catalogRevision, profilesListRevision;
  final Map<String, int> profileRevisions;
  final Set<String> blockedProfiles;
  final Actor _actor;
  final _CatalogBinding _binding;

  static _CatalogBinding _identity(SyncStateRecord s) => (
    generation: s.identityGeneration,
    device: s.deviceId,
    account: (s.serviceOrigin, s.accountId, s.vaultId),
  );

  /// Login expiry and reauthorization can change the generation and device
  /// without changing whose data the local filters and draft describe.
  bool sameAccountData(CatalogSnapshot other) =>
      identical(_actor, other._actor) &&
      _binding.account == other._binding.account;

  /// Every operation plan is bound to the exact authorization generation.
  bool matchesIdentity(Actor actor, DomainRead r) =>
      identical(actor, _actor) && _identity(r.syncState) == _binding;

  bool sameAccount(CatalogSnapshot other) =>
      identical(_actor, other._actor) && _binding == other._binding;

  bool sameVersion(CatalogSnapshot other) =>
      sameAccount(other) &&
      catalogRevision == other.catalogRevision &&
      profilesListRevision == other.profilesListRevision;

  CatalogRequest request() => CatalogRequest._(this);
}

/// One attempt only. A stale form cannot rebase its own confirmation.
final class CatalogRequest {
  CatalogRequest._(this.snapshot);
  final CatalogSnapshot snapshot;
  bool _claimed = false, _cancelled = false;
  bool Function()? admitted;
  ({int generation, int catalog, int profiles})? committed;
  void captureCommit(DomainRead r) {
    committed = (
      generation: r.syncState.syncGeneration,
      catalog: r.catalogRecord?.catalogRevision ?? 0,
      profiles: r.settings.profilesListRevision,
    );
  }

  void cancel() => _cancelled = true;
  bool claim() {
    if (_claimed || _cancelled) return false;
    _claimed = true;
    return true;
  }

  void check(Actor actor, DomainRead records, {bool versions = true}) {
    if (!identical(actor, snapshot._actor)) {
      throw const OperationFailure(FailureCode.authRequired);
    }
    if (!_claimed ||
        _cancelled ||
        admitted?.call() == false ||
        snapshot._binding != CatalogSnapshot._identity(records.syncState) ||
        versions &&
            (snapshot.profilesListRevision !=
                    records.settings.profilesListRevision ||
                snapshot.catalogRevision !=
                    (records.catalogRecord?.catalogRevision ?? 0))) {
      throw const OperationFailure(FailureCode.conflict);
    }
    if (versions) {
      final profiles = records.profiles();
      if (profiles.length != snapshot.profileRevisions.length ||
          profiles.any(
            (p) => snapshot.profileRevisions[p.profileId] != p.profileRevision,
          )) {
        throw const OperationFailure(FailureCode.conflict);
      }
    }
  }
}

sealed class CatalogChange {
  const CatalogChange();
}

typedef ImportTarget = ({
  int sourceIndex,
  String displayName,
  String host,
  int port,
  String username,
});

final class SaveGroup extends CatalogChange {
  const SaveGroup({
    this.id,
    required this.name,
    this.parentId,
    this.username,
    this.port,
  });
  final String? id, parentId, username;
  final String name;
  final int? port;
}

final class SaveTag extends CatalogChange {
  const SaveTag({this.id, required this.name});
  final String? id;
  final String name;
}

final class RemoveGroup extends CatalogChange {
  const RemoveGroup(this.id, {required this.confirmed});
  final String id;
  final bool confirmed;
}

final class RemoveTag extends CatalogChange {
  const RemoveTag(this.id, {required this.confirmed});
  final String id;
  final bool confirmed;
}

final class AssignProfiles extends CatalogChange {
  AssignProfiles({
    required Iterable<String> profileIds,
    this.replaceGroup = false,
    this.groupId,
    Set<String> add = const {},
    Set<String> remove = const {},
  }) : profileIds = List.unmodifiable(profileIds),
       add = Set.unmodifiable(add),
       remove = Set.unmodifiable(remove);
  final List<String> profileIds;
  final bool replaceGroup;
  final String? groupId;
  final Set<String> add, remove;
}
