import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../runtime/background_timing.dart';
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../runtime/update_activity.dart';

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
    this.onAction,
    this.updateActivity,
    Stream<void>? changes,
    Stream<void>? domainChanges,
    bool poll = true,
  }) {
    _subscription = changes?.listen((_) => _invalidate());
    _domainSubscription = domainChanges?.listen((_) => _invalidate());
    if (poll)
      _timer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => unawaited(refresh()),
      );
  }
  final AppOperations operations;
  final UiActor actor;
  final String Function() newId;
  final VoidCallback? onAction;
  final UpdateActivity? updateActivity;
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
  ]);

  Future<void> _load() async {
    if (_disposed) return;
    final before = _projection();
    loading = items.isEmpty && !_loaded;
    if (loading) _notify();
    try {
      final values = <ProfileView>[];
      String? cursor;
      do {
        final result = await operations.listProfiles(
          actor,
          limit: 100,
          cursor: cursor,
        );
        if (result.error != null) throw result.error!;
        values.addAll(result.value!.items);
        cursor = result.value!.nextCursor;
      } while (cursor != null && !_disposed);
      if (_disposed) return;
      items = List.unmodifiable(values);
      final nextTrusts = <String, TrustView>{};
      final nextConnections = <String, ConnectionView>{};
      for (final profile in values) {
        if (_disposed) return;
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
      if (_disposed) return;
      trusts = Map.unmodifiable(nextTrusts);
      connections = Map.unmodifiable(nextConnections);
      final id = selected, selection = _selection;
      if (id != null) {
        final result = await operations.getProfile(actor, id);
        if (_disposed || selection != _selection) return;
        if (result.error?.code == FailureCode.profileNotFound) {
          selected = null;
          details = null;
        } else if (result.error != null)
          throw result.error!;
        else
          details = result.value;
      }
      error = null;
    } on OperationFailure catch (e) {
      if (!_disposed) {
        error = e;
        connections = const {};
      }
    } catch (_) {
      if (!_disposed) {
        error = const OperationFailure(FailureCode.storageUnavailable);
        connections = const {};
      }
    } finally {
      final initial = loading;
      _loaded = true;
      loading = false;
      if (initial || before != _projection()) _notify();
    }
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
        error = failure;
        _notify();
        onAction?.call();
      }
    }
    return failure;
  }

  Future<OperationFailure?> create(ProfileDraft draft, String mutationId) =>
      _action(() async {
        final result = await operations.createProfile(
          actor,
          draft,
          mutationId: mutationId,
        );
        if (result.value != null) lastSavedProfileId = result.value!.entityId;
        return result;
      });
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
  });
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
