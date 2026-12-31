import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../runtime/background_timing.dart';
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../runtime/update_activity.dart';
import 'catalog.dart';
import 'catalog_commands.dart';

final class ProfileSaveOutcome {
  const ProfileSaveOutcome({
    required this.profileId,
    required this.requiresConnection,
  });
  final String profileId;
  final bool requiresConnection;
}

/// C02/C10/C11 actions share the same typed API as MCP; no widget owns authority.
final class ProfileController extends ChangeNotifier {
  ProfileController({
    required this.operations,
    required this.actor,
    required this.newId,
    this.catalogOperations,
    this.onAction,
    this.updateActivity,
    Stream<void>? changes,
    Stream<void>? domainChanges,
    bool poll = true,
  }) {
    _subscription = changes?.listen((_) => _invalidate());
    _domainSubscription = domainChanges?.listen((_) {
      _domainGeneration++;
      _invalidate();
    });
    if (poll)
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(refresh()),
      );
  }
  final AppOperations operations;
  final CatalogOperations? catalogOperations;
  final UiActor actor;
  final String Function() newId;
  final VoidCallback? onAction;
  final UpdateActivity? updateActivity;

  CatalogSnapshot? _lastCatalog;
  OperationFailure? catalogError;
  CatalogSnapshot? get catalogSnapshot =>
      catalogError == null ? _lastCatalog : null;
  int _domainGeneration = 0, _publishedGeneration = 0;
  int catalogEpoch = 0;
  String? catalogNotice;
  String? filterGroupId;
  bool ungrouped = false, selecting = false;
  Set<String> filterTagIds = const {}, bulkIds = const {};
  String query = '';
  bool get canCreate =>
      !pending && (catalogOperations == null || catalogSnapshot != null);
  bool get filtered =>
      filterGroupId != null ||
      ungrouped ||
      filterTagIds.isNotEmpty ||
      query.trim().isNotEmpty;
  List<ProfileView> get visibleProfiles {
    final catalog = catalogSnapshot?.catalog;
    if (catalog == null &&
        (filterGroupId != null || ungrouped || filterTagIds.isNotEmpty)) {
      return const [];
    }
    return (catalog ?? ServerCatalog.empty()).filter(
      items,
      groupId: filterGroupId,
      ungrouped: ungrouped,
      tagIds: filterTagIds,
      query: query,
    );
  }

  void setQuery(String value) {
    if (query == value) return;
    query = value;
    clearSelection();
  }

  void setFilters({
    String? groupId,
    bool ungrouped = false,
    Set<String> tagIds = const {},
  }) {
    final catalog = catalogSnapshot?.catalog;
    if (groupId != null &&
            (ungrouped || catalog?.groups.containsKey(groupId) != true) ||
        tagIds.any((id) => catalog?.tags.containsKey(id) != true))
      return;
    filterGroupId = groupId;
    this.ungrouped = ungrouped;
    filterTagIds = Set.unmodifiable(tagIds);
    clearSelection();
  }

  void resetFilters() {
    query = '';
    setFilters();
  }

  void clearSelection({bool start = false}) {
    catalogNotice = null;
    selecting = start;
    bulkIds = const {};
    _notify();
  }

  void toggleSelection(String id) {
    if (pending || !selecting || !visibleProfiles.any((p) => p.profileId == id))
      return;
    final ids = {...bulkIds};
    if (!ids.remove(id)) ids.add(id);
    bulkIds = Set.unmodifiable(ids);
    _notify();
  }

  void selectAllVisible() {
    if (pending || catalogSnapshot == null) return;
    selecting = true;
    bulkIds = Set.unmodifiable(visibleProfiles.map((p) => p.profileId));
    _notify();
  }

  bool currentCatalog(CatalogSnapshot snapshot) =>
      !_disposed &&
      _publishedGeneration == _domainGeneration &&
      catalogSnapshot?.sameVersion(snapshot) == true &&
      mapEquals(catalogSnapshot!.profileRevisions, snapshot.profileRevisions);

  void _publishCatalog(CatalogSnapshot snapshot) {
    final old = _lastCatalog;
    _lastCatalog = snapshot;
    _publishedGeneration = _domainGeneration;
    catalogError = null;
    if (old == null || currentCatalog(old)) return;
    if (!old.sameAccount(snapshot)) catalogEpoch++;
    if (!old.sameAccountData(snapshot)) {
      query = '';
      ungrouped = false;
      filterGroupId = null;
      filterTagIds = const {};
      catalogNotice = null;
    } else {
      final groupRemoved =
          filterGroupId != null &&
          !snapshot.catalog.groups.containsKey(filterGroupId);
      final tags = filterTagIds
          .where(snapshot.catalog.tags.containsKey)
          .toSet();
      if (groupRemoved || tags.length != filterTagIds.length) {
        catalogNotice = 'Удалённые группы и теги исключены из фильтров.';
        if (groupRemoved) filterGroupId = null;
        filterTagIds = Set.unmodifiable(tags);
      } else if (bulkIds.isNotEmpty) {
        catalogNotice = 'Список изменился. Выберите серверы заново.';
      }
    }
    selecting = false;
    bulkIds = const {};
  }

  List<ProfileView> items = [];
  ProfileDetails? details;
  String? lastSavedProfileId;
  OperationFailure? error;
  Map<String, TrustView> trusts = {};
  Map<String, ConnectionView> connections = {};
  String? selected;
  bool loading = false, pending = false, _disposed = false;
  int _selection = 0;
  StreamSubscription<void>? _subscription;
  StreamSubscription<void>? _domainSubscription;
  Timer? _timer;
  Future<void>? _refresh;
  bool _refreshAgain = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _invalidate() {
    if (_disposed) return;
    _refreshAgain = true;
    unawaited(refresh());
  }

  Future<void> refresh() => _refresh ??= _reload().whenComplete(() {
    _refresh = null;
    if (_refreshAgain && !_disposed) unawaited(refresh());
  });

  Future<void> _reload() async {
    do {
      _refreshAgain = false;
      await timeBackground('profiles.refresh', _load);
    } while (_refreshAgain && !_disposed);
  }

  bool _loaded = false;
  // Include local reconnect reasons, which are deliberately omitted by MCP.
  String _projection() => jsonEncode([
    for (final item in items)
      [
        item.toJson(),
        trusts[item.profileId]?.toJson(),
        connections[item.profileId]?.toJson(),
        connections[item.profileId]?.reconnectReason?.name,
      ],
    selected,
    details?.toJson(),
    details?.connection.reconnectReason?.name,
    error?.toJson(),
    catalogEpoch,
    _publishedGeneration,
    catalogError?.toJson(),
    catalogSnapshot?.catalogRevision,
    catalogSnapshot?.profilesListRevision,
    catalogSnapshot?.blockedProfiles.toList(),
    catalogNotice,
  ]);

  Future<void> _load() async {
    if (_disposed) return;
    final before = _projection();
    final generation = _domainGeneration;
    bool stale() => _disposed || generation != _domainGeneration;
    loading = items.isEmpty && !_loaded;
    if (loading) _notify();
    try {
      final values = <ProfileView>[];
      int? listRevision;
      String? cursor;
      do {
        final result = await operations.listProfiles(
          actor,
          limit: 100,
          cursor: cursor,
        );
        if (result.error != null) throw result.error!;
        if (stale()) return;
        listRevision ??= result.value!.snapshotRevision;
        if (result.value!.snapshotRevision != listRevision) {
          throw const OperationFailure(FailureCode.conflict);
        }
        values.addAll(result.value!.items);
        cursor = result.value!.nextCursor;
      } while (cursor != null && !_disposed);
      if (_disposed) return;
      final nextTrusts = <String, TrustView>{};
      final nextConnections = <String, ConnectionView>{};
      for (final profile in values) {
        if (stale()) return;
        final result = await operations.getTrust(actor, profile.profileId);
        if (result.value != null)
          nextTrusts[profile.profileId] = result.value!;
        else if (trusts.containsKey(profile.profileId))
          nextTrusts[profile.profileId] = trusts[profile.profileId]!;
        try {
          final connection = await operations.getConnection(
            actor,
            profile.profileId,
          );
          if (connection.value != null) {
            nextConnections[profile.profileId] = connection.value!;
          }
        } catch (_) {
          // No successful observation: the sidebar must show unknown.
        }
      }
      if (stale()) return;
      if (catalogOperations case final catalog?) {
        try {
          final snapshot = await catalog.readCatalog(actor);
          if (stale()) return;
          if (snapshot.profilesListRevision != listRevision ||
              snapshot.profileRevisions.length != values.length ||
              !mapEquals(snapshot.profileRevisions, {
                for (final p in values) p.profileId: p.revision,
              })) {
            throw const OperationFailure(FailureCode.conflict);
          }
          _publishCatalog(snapshot);
        } catch (e) {
          if (stale()) return;
          _catalogFailed(e);
        }
      }
      // The list and its catalog are one snapshot. A separate SSH details
      // request can be delayed while an editor waits for the saved revision.
      items = List.unmodifiable(values);
      trusts = Map.unmodifiable(nextTrusts);
      connections = Map.unmodifiable(nextConnections);
      final id = selected, selection = _selection;
      if (id != null) {
        final result = await operations.getProfile(actor, id);
        if (stale() || selection != _selection) return;
        if (result.error?.code == FailureCode.profileNotFound) {
          selected = null;
          details = null;
        } else if (result.error != null) {
          throw result.error!;
        } else {
          details = result.value;
        }
      }
      error = null;
    } on OperationFailure catch (e) {
      if (!stale()) {
        error = e;
        _catalogFailed(e);
        connections = const {};
      }
    } catch (_) {
      if (!stale()) {
        error = const OperationFailure(FailureCode.storageUnavailable);
        _catalogFailed(error!);
        connections = const {};
      }
    } finally {
      final initial = loading;
      _loaded = true;
      loading = false;
      if (initial || before != _projection()) _notify();
    }
  }

  void _catalogFailed(Object e) {
    if (catalogOperations == null) return;
    catalogError = e is OperationFailure
        ? e
        : const OperationFailure(FailureCode.storageUnavailable);
    selecting = false;
    bulkIds = const {};
  }

  Future<void> select(String? id) async {
    final reservation = updateActivity?.pendingAdmission;
    if (reservation != null && !await reservation) return;
    if (_disposed) return;
    final release = id == null
        ? null
        : updateActivity?.begin(UpdateBlocker.data);
    try {
      selected = id;
      details = null;
      _selection++;
      _notify();
      await refresh();
      if (selected == id && details == null && id != null) await refresh();
    } finally {
      release?.call();
    }
  }

  Future<OperationFailure?> _action<T extends PublicValue>(
    Future<OperationResult<T>> Function() action,
  ) async {
    if (_disposed) return const OperationFailure(FailureCode.shuttingDown);
    if (pending) return const OperationFailure(FailureCode.conflict);
    pending = true;
    _notify();
    OperationFailure? failure;
    try {
      final result = await action();
      failure = result.error;
    } on OperationFailure catch (e) {
      failure = e;
    } catch (_) {
      failure = const OperationFailure(FailureCode.storageUnavailable);
    } finally {
      pending = false;
      if (!_disposed) {
        await refresh();
        if (failure != null) error = failure;
        _notify();
        onAction?.call();
      }
    }
    return failure;
  }

  Future<OperationFailure?> changeCatalog(
    CatalogRequest request,
    CatalogChange change,
  ) async {
    if (_disposed) return const OperationFailure(FailureCode.shuttingDown);
    if (pending || !currentCatalog(request.snapshot)) {
      return const OperationFailure(FailureCode.conflict);
    }
    pending = true;
    _notify();
    final release = updateActivity?.begin(UpdateBlocker.data);
    try {
      final result = await catalogOperations!.changeCatalog(
        actor,
        request,
        change,
      );
      if (result.ok && change is AssignProfiles && selecting) clearSelection();
      return result.error;
    } on OperationFailure catch (e) {
      return e;
    } catch (_) {
      return const OperationFailure(FailureCode.storageUnavailable);
    } finally {
      // Re-read after every outcome, including a lost reply. Never resubmit.
      if (!_disposed) {
        _refreshAgain = true;
        await refresh();
      }
      release?.call();
      pending = false;
      _notify();
    }
  }

  Future<OperationFailure?> create(
    ProfileDraft draft,
    String mutationId, {
    CatalogRequest? request,
    String? groupId,
    Set<String> tagIds = const {},
  }) async {
    try {
      return await _action(() async {
        final result = request == null
            ? await operations.createProfile(
                actor,
                draft,
                mutationId: mutationId,
              )
            : await catalogOperations!.createWithAssignment(
                actor,
                draft,
                mutationId: mutationId,
                request: request,
                groupId: groupId,
                tagIds: tagIds,
              );
        if (result.value != null) lastSavedProfileId = result.value!.entityId;
        return result;
      });
    } finally {
      draft.authentication.dispose();
    }
  }

  Future<OperationFailure?> update(
    ProfileView profile,
    ProfilePatch patch,
    String mutationId,
  ) => _action(() async {
    final result = await operations.updateProfile(
      actor,
      profile.profileId,
      patch,
      expectedRevision: profile.revision,
      mutationId: mutationId,
    );
    if (result.value != null) lastSavedProfileId = result.value!.entityId;
    return result;
  }).whenComplete(() => patch.authentication?.dispose());
  Future<OperationFailure?> delete(
    ProfileView profile, {
    required bool confirmed,
  }) => _action(
    () => operations.deleteProfile(
      actor,
      profile.profileId,
      expectedRevision: profile.revision,
      confirmed: confirmed,
    ),
  );
  Future<OperationFailure?> connect(
    ProfileView profile, {
    void Function(ConnectionView)? onStarted,
  }) => _action(() async {
    final result = await operations.connect(
      actor,
      profile.profileId,
      expectedRevision: profile.revision,
    );
    if (result.value != null) onStarted?.call(result.value!);
    return result;
  });

  /// Owner cleanup cannot be suppressed by the UI's pending-action guard.
  /// The backend still authorizes and checks the exact attempt, including the
  /// prohibition on cancelling an already established session as an attempt.
  Future<void> cancelOwnedAttempt(String id, String attemptId) async {
    OperationFailure? failure;
    try {
      failure = (await operations.cancelConnection(
        actor,
        id,
        attemptId: attemptId,
      )).error;
    } on OperationFailure catch (error) {
      failure = error;
    } catch (_) {
      failure = const OperationFailure(FailureCode.storageUnavailable);
    }
    if (_disposed) return;
    await refresh();
    if (_disposed) return;
    if (failure != null &&
        failure.code != FailureCode.conflict &&
        failure.code != FailureCode.profileNotFound) {
      error = failure;
      _notify();
    }
  }

  Future<OperationFailure?> cancel(String id, String attemptId) => _action(
    () => operations.cancelConnection(actor, id, attemptId: attemptId),
  );
  Future<OperationFailure?> disconnect(String id, String sessionId) =>
      _action(() => operations.disconnect(actor, id, sessionId: sessionId));
  Future<OperationFailure?> providePassphrase(
    String id,
    PendingInput input,
    String passphrase,
  ) => _action(
    () => operations.providePassphrase(
      actor,
      id,
      attemptId: input.attemptId,
      nonce: input.nonce,
      passphrase: passphrase,
    ),
  );
  Future<OperationFailure?> decide(
    String id,
    TrustChallenge c, {
    required bool confirmed,
    required String mutationId,
  }) => _action(
    () => switch (c.kind) {
      TrustKind.first => operations.acceptTrust(
        actor,
        TrustDecision(
          profileId: id,
          attemptId: c.attemptId,
          nonce: c.nonce,
          expectedProfileRevision: c.profileRevision,
          expectedTrustRevision: c.trustRevision,
          expectedObservationRevision: c.observationRevision,
          fingerprint: c.fingerprint,
          mutationId: mutationId,
          confirmed: confirmed,
        ),
      ),
      TrustKind.replace => operations.replaceTrust(
        actor,
        ReplacementDecision(
          profileId: id,
          attemptId: c.attemptId,
          nonce: c.nonce,
          expectedProfileRevision: c.profileRevision,
          expectedTrustRevision: c.trustRevision,
          expectedObservationRevision: c.observationRevision,
          fingerprint: c.fingerprint,
          oldFingerprint: c.oldFingerprint!,
          newFingerprint: c.fingerprint,
          mutationId: mutationId,
          confirmed: confirmed,
        ),
      ),
      TrustKind.retain => operations.retainTrust(
        actor,
        RetentionDecision(
          profileId: id,
          attemptId: c.attemptId,
          nonce: c.nonce,
          expectedProfileRevision: c.profileRevision,
          expectedTrustRevision: c.trustRevision,
          expectedObservationRevision: c.observationRevision,
          fingerprint: c.fingerprint,
          acceptedFingerprint: c.fingerprint,
          mutationId: mutationId,
          confirmed: confirmed,
        ),
      ),
    },
  );
  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_domainSubscription?.cancel());
    super.dispose();
  }
}
