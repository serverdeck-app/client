import '../runtime/owned_work.dart';
import '../runtime/update_activity.dart';

import 'dart:async';
import 'dart:convert';

import '../domain/actor.dart';
import '../domain/app_operations.dart';
import '../domain/canonical_state.dart';
import '../domain/models.dart';
import '../domain/receipt_book.dart';
import '../runtime/capability.dart';
import '../storage/domain_repository.dart';
import '../storage/records.dart';
import '../sync/sync_repository.dart';
import 'credential_input.dart';
import 'catalog.dart';
import 'catalog_commands.dart';
import 'endpoint_references.dart';

part 'import_batch.dart';

/// Private close-phase result. A replay performs no new invalidation/close.
final class ProfileCloseOutcome {
  const ProfileCloseOutcome.closed(VersionFence value)
    : fence = value,
      replay = null;
  const ProfileCloseOutcome.replayed(MutationValue value)
    : replay = value,
      fence = null;
  final VersionFence? fence;
  final MutationValue? replay;
}

/// Implemented by the canonical connection owner, never a permissive root stub.
abstract interface class ProfileConnectionPort
    implements ConnectionVersionState {
  ConnectionView connection(String profileId);
  TrustChallenge? challenge(String profileId);
  TrustView trustView(String profileId, EndpointTrust endpoint);
  bool isQuarantined(String endpointId);

  /// Invalidates generation under the common gate, closes outside it, then
  /// returns the current fence only on confirmed closure. Failure quarantines.
  /// When supplied, findReplay runs INSIDE the same authorized gate phase before
  /// entity/revision checks and invalidation, and again before post-close fences.
  Future<ProfileCloseOutcome> closeForMutation(
    Actor actor,
    String profileId,
    int expectedRevision, {
    MutationValue? Function(CommandContext context)? findReplay,
    void Function()? beforeInvalidate,
  });
}

final class ProfileOwner implements ProfileOperations, RuntimeCapability {
  ProfileOwner({
    required this.gate,
    required this.repository,
    required this.receipts,
    required this.credentials,
    required this.connections,
    required this.newId,
    required this.utcNow,
    this.onFailure,
    this.updateActivity,
  });
  final DomainCommandGate gate;
  final DomainRepository repository;
  final ReceiptBook receipts;
  final CredentialPreparer credentials;
  final ProfileConnectionPort connections;
  final String Function() newId;
  final int Function() utcNow;
  final void Function(Object, StackTrace)? onFailure;
  final UpdateActivity? updateActivity;
  final Set<WorkCancellation> _tokens = {};
  final Set<Future<void>> _pending = {};
  bool _stopped = false;
  @override
  String get id => 'profiles';

  @override
  Future<OperationResult<ProfilesPage>> listProfiles(
    Actor actor, {
    int limit = 50,
    String? cursor,
  }) => gate.submit(
    actor,
    (context) => context.read(
      () => repository.read((records) {
        if (limit < 1 || limit > 100)
          throw const OperationFailure(
            FailureCode.invalidArgument,
            field: OperationField.limit,
          );
        final revision = records.settings.profilesListRevision;
        _validRevision(revision);
        final all = records.profiles()..sort(_compareProfiles);
        (int, String)? after;
        if (cursor != null) {
          try {
            if (cursor.length > 1024) throw const FormatException();
            final decoded = jsonDecode(utf8.decode(base64Url.decode(cursor)));
            if (decoded is! List ||
                decoded.length != 3 ||
                decoded[0] is! int ||
                decoded[1] is! int ||
                decoded[2] is! String ||
                !isCanonicalUuid(decoded[2] as String))
              throw const FormatException();
            if (decoded[0] != revision)
              throw const OperationFailure(
                FailureCode.conflict,
                field: OperationField.cursor,
              );
            after = (decoded[1] as int, decoded[2] as String);
          } on OperationFailure {
            rethrow;
          } catch (_) {
            throw const OperationFailure(
              FailureCode.invalidArgument,
              field: OperationField.cursor,
            );
          }
        }
        final remaining = all
            .where(
              (p) =>
                  after == null ||
                  p.createdAt > after.$1 ||
                  (p.createdAt == after.$1 &&
                      p.profileId.compareTo(after.$2) > 0),
            )
            .toList();
        final page = remaining.take(limit).toList();
        return ProfilesPage(
          items: page.map((p) => _view(records, p)).toList(),
          snapshotRevision: revision,
          nextCursor: remaining.length <= limit
              ? null
              : base64Url.encode(
                  utf8.encode(
                    jsonEncode([
                      revision,
                      page.last.createdAt,
                      page.last.profileId,
                    ]),
                  ),
                ),
        );
      }),
    ),
    blocksUpdate: false,
  );

  @override
  Future<OperationResult<ProfileDetails>> getProfile(
    Actor actor,
    String profileId,
  ) => gate.submit(
    actor,
    (context) => context.read(
      () => repository.read((records) {
        final profile = _profile(records, profileId);
        final endpoint = _endpoint(records, profile.endpointId);
        return ProfileDetails(
          profile: _view(records, profile),
          connection: connections.connection(profileId),
          trust: connections.trustView(profileId, endpoint),
        );
      }),
    ),
    blocksUpdate: false,
  );

  @override
  Future<OperationResult<MutationValue>> createProfile(
    Actor actor,
    ProfileDraft draft, {
    required String mutationId,
  }) => _create(actor, draft, mutationId: mutationId);

  Future<OperationResult<MutationValue>> createWithAssignment(
    Actor actor,
    ProfileDraft draft, {
    required String mutationId,
    required CatalogRequest request,
    required String? groupId,
    required Set<String> tagIds,
  }) => _create(
    actor,
    draft,
    mutationId: mutationId,
    request: request,
    groupId: groupId,
    tagIds: Set.unmodifiable(tagIds),
  );

  Future<OperationResult<MutationValue>> _create(
    Actor actor,
    ProfileDraft draft, {
    required String mutationId,
    CatalogRequest? request,
    String? groupId,
    Set<String> tagIds = const {},
  }) => _mutate(actor, draft.authentication, (cancellation) async {
    if (request != null && !request.claim())
      throw const OperationFailure(FailureCode.conflict);
    final ticket = receipts.ticket(
      actor,
      ReceiptMethod.createProfile,
      mutationId,
      {
        'profile': {
          'displayName': draft.displayName,
          'host': draft.host,
          if (draft.port != null) 'port': draft.port,
          'username': draft.username,
          'authentication': _authPayload(draft.authentication),
        },
        if (groupId != null || tagIds.isNotEmpty)
          'assignment': {'groupId': groupId, 'tagIds': tagIds.toList()..sort()},
      },
    );
    MutationValue? lookup(CommandContext context, DomainRead r) {
      if (request != null) request.check(actor, r, versions: false);
      return receipts.lookup(context, r, ticket);
    }

    PreparedCredential? prepared;
    try {
      late final ValidatedProfileFields fields;
      late final String profileId, credentialId;
      final replay = await gate.prepare<MutationValue?>(
        actor,
        (context) => repository.read((records) {
          final existing = lookup(context, records);
          if (existing != null) return existing;
          if (request != null) request.check(actor, records);
          fields = validateProfileFields(draft);
          _usable(fields.endpointId);
          profileId = _newId();
          credentialId = _newId();
          _planInsertion(records, [profileId], groupId, tagIds);
          return null;
        }),
      );
      if (replay != null) return await gate.submit(actor, (_) => replay);
      cancellation.check();
      prepared = await credentials.prepare(
        draft.authentication,
        credentialId: credentialId,
        cancellation: cancellation,
      );
      cancellation.check();
      return await gate.submit(
        actor,
        (context) => repository.write((records) {
          final replay = lookup(context, records);
          if (replay != null) return replay;
          return context.linearize(() {
            _ensureAdmission();
            if (request != null) request.check(actor, records);
            final next = _planInsertion(records, [profileId], groupId, tagIds);
            _insertPrepared(
              records,
              profileId,
              credentialId,
              fields,
              prepared!,
              imported: false,
            );
            if (next != null) records.replaceCatalog(next);
            final dataRevision = _advanceSettings(records);
            request?.captureCommit(records);
            final result = MutationValue(entityId: profileId, revision: 1);
            receipts.record(records, ticket, result, dataRevision);
            return result;
          });
        }),
      );
    } catch (_) {
      // A matching concurrent request may have committed while this request was
      // preparing/closing. Resolve that committed outcome before reporting a
      // preparation failure; authorization still precedes the receipt lookup.
      final replay = await gate.prepare<MutationValue?>(
        actor,
        (context) => repository.read((records) => lookup(context, records)),
      );
      if (replay != null) return await gate.submit(actor, (_) => replay);
      rethrow;
    } finally {
      prepared?.dispose();
      ticket.dispose();
    }
  });

  void _insertPrepared(
    DomainTransaction records,
    String profileId,
    String credentialId,
    ValidatedProfileFields fields,
    PreparedCredential credential, {
    required bool imported,
  }) {
    _usable(fields.endpointId);
    if (records.profile(profileId) != null ||
        records.credential(credentialId) != null) {
      throw const OperationFailure(FailureCode.conflict);
    }
    final now = utcNow();
    final profile = Profile()
      ..profileId = profileId
      ..credentialId = credentialId
      ..createdAt = now
      ..updatedAt = now
      ..syncAutoBlocked = imported
      ..authKind = credential.kind.name;
    _applyFields(profile, fields);
    records.putCredential(_credential(credentialId, profileId, 1, credential));
    EndpointReferences.add(records, fields);
    records.putProfile(profile);
  }

  /// Validate the complete graph against a prospective profile set both before
  /// handling a credential and at the transaction boundary.
  static ServerCatalog? _planInsertion(
    DomainRead records,
    Iterable<String> ids,
    String? groupId,
    Set<String> tagIds,
  ) {
    final profileIds = records.profiles().map((p) => p.profileId).toSet();
    if (profileIds.length + ids.length > ServerCatalog.maxMembers) {
      throw const OperationFailure(FailureCode.resourceExhausted);
    }
    if (groupId == null && tagIds.isEmpty) return null;
    final catalog = records.readCatalog(profileIds: profileIds).catalog;
    if (ids.any((id) => !profileIds.add(id)))
      throw const OperationFailure(FailureCode.conflict);
    return ServerCatalog(
      groups: catalog.groups.values,
      tags: catalog.tags.values,
      members: [
        ...catalog.members.values,
        for (final id in ids)
          CatalogMember(profileId: id, groupId: groupId, tagIds: tagIds),
      ],
      profileIds: profileIds,
    );
  }

  @override
  Future<OperationResult<MutationValue>> updateProfile(
    Actor actor,
    String profileId,
    ProfilePatch patch, {
    required int expectedRevision,
    required String mutationId,
  }) => _mutate(actor, patch.authentication, (cancellation) async {
    if (patch.allowClassicalSsh != null && actor is! UiActor) {
      throw const OperationFailure(FailureCode.invalidArgument);
    }
    final ticket = receipts.ticket(
      actor,
      ReceiptMethod.updateProfile,
      mutationId,
      {
        'profileId': profileId,
        'expectedRevision': expectedRevision,
        'patch': {
          if (patch.displayName != null) 'displayName': patch.displayName,
          if (patch.host != null) 'host': patch.host,
          if (patch.port != null) 'port': patch.port,
          if (patch.username != null) 'username': patch.username,
          if (patch.allowClassicalSsh != null)
            'allowClassicalSsh': patch.allowClassicalSsh,
          if (patch.authentication != null)
            'authentication': _authPayload(patch.authentication!),
        },
      },
    );
    PreparedCredential? prepared;
    try {
      final intent = await gate.prepare<(MutationValue?, Profile?)>(
        actor,
        (context) => context.read(
          () => repository.read((records) {
            final replay = receipts.lookup(context, records, ticket);
            if (replay != null) return (replay, null);
            if (patch.isEmpty)
              throw const OperationFailure(
                FailureCode.invalidArgument,
                field: OperationField.request,
              );
            final current = _profile(records, profileId);
            _expected(current, expectedRevision);
            return (null, current);
          }),
        ),
      );
      if (intent.$1 != null) return await gate.submit(actor, (_) => intent.$1!);
      final old = intent.$2!;
      final fields = validateProfileValues(
        displayName: patch.displayName ?? old.displayName,
        host: patch.host ?? old.originalHost,
        port: patch.port ?? old.port,
        username: patch.username ?? old.username,
      );
      final bindingChange =
          fields.endpointId != old.endpointId ||
          fields.username != old.username;
      final allowClassicalSsh = bindingChange
          ? false
          : patch.allowClassicalSsh ?? old.allowClassicalSsh;
      final connectionChange =
          bindingChange ||
          patch.authentication != null ||
          allowClassicalSsh != old.allowClassicalSsh;
      if (connectionChange) {
        _usable(old.endpointId);
        _usable(fields.endpointId);
      }
      String? credentialId;
      if (patch.authentication != null) {
        credentialId = _newId();
        prepared = await credentials.prepare(
          patch.authentication!,
          credentialId: credentialId,
          cancellation: cancellation,
        );
      }
      cancellation.check();
      VersionFence fence;
      if (connectionChange) {
        final outcome = await connections.closeForMutation(
          actor,
          profileId,
          expectedRevision,
          findReplay: (context) => repository.read(
            (records) => receipts.lookup(context, records, ticket),
          ),
        );
        if (outcome.replay != null)
          return await gate.submit(actor, (_) => outcome.replay!);
        fence =
            outcome.fence ??
            (throw const OperationFailure(FailureCode.storageUnavailable));
      } else {
        fence = VersionFence(
          profileId: profileId,
          profileRevision: expectedRevision,
          requiresUsableEndpoint: false,
        );
      }
      cancellation.check();
      return await gate.submit(
        actor,
        (context) => repository.write((records) {
          final replay = receipts.lookup(context, records, ticket);
          if (replay != null) return replay;
          return context.linearize(() {
            _ensureAdmission();
            final current = _profile(records, profileId);
            _expected(current, expectedRevision);
            if (connectionChange) {
              _usable(current.endpointId);
              _usable(fields.endpointId);
            }
            final currentCredential = _credentialRecord(records, current);
            if (fields.endpointId != current.endpointId) {
              EndpointReferences.remove(records, current.endpointId);
              EndpointReferences.add(records, fields);
            }
            if (prepared != null) {
              if (records.credential(credentialId!) != null)
                throw const OperationFailure(FailureCode.conflict);
              records.deleteCredential(current.credentialId);
              records.putCredential(
                _credential(
                  credentialId,
                  profileId,
                  nextRevision(currentCredential.secretRevision),
                  prepared,
                ),
              );
              current.credentialId = credentialId;
              current.authKind = prepared.kind.name;
            }
            current.allowClassicalSsh = allowClassicalSsh;
            _applyFields(current, fields);
            current.profileRevision = nextRevision(current.profileRevision);
            if (connectionChange)
              current.connectionRevision = nextRevision(
                current.connectionRevision,
              );
            current.updatedAt = utcNow();
            records.putProfile(current);
            final dataRevision = _advanceSettings(records);
            final result = MutationValue(
              entityId: profileId,
              revision: current.profileRevision,
            );
            receipts.record(records, ticket, result, dataRevision);
            return result;
          }, fence: fence);
        }),
      );
    } catch (_) {
      // A matching concurrent request may have committed while this request was
      // preparing/closing. Resolve that committed outcome before reporting a
      // preparation failure; authorization still precedes the receipt lookup.
      final replay = await gate.prepare<MutationValue?>(
        actor,
        (context) => repository.read(
          (records) => receipts.lookup(context, records, ticket),
        ),
      );
      if (replay != null) return await gate.submit(actor, (_) => replay);
      rethrow;
    } finally {
      prepared?.dispose();
      ticket.dispose();
    }
  });

  @override
  Future<OperationResult<MutationValue>> deleteProfile(
    UiActor actor,
    String profileId, {
    required int expectedRevision,
    required bool confirmed,
  }) => _mutate(actor, null, (cancellation) async {
    await gate.prepare<void>(
      actor,
      (context) => context.read(
        () => repository.read((records) {
          if (!confirmed)
            throw const OperationFailure(
              FailureCode.invalidArgument,
              field: OperationField.request,
            );
          final profile = _profile(records, profileId);
          _expected(profile, expectedRevision);
          _usable(profile.endpointId);
          records.checkOperationDeletion(profileId);
        }),
      ),
    );
    final outcome = await connections.closeForMutation(
      actor,
      profileId,
      expectedRevision,
      beforeInvalidate: () =>
          repository.read((r) => r.checkOperationDeletion(profileId)),
    );
    final fence =
        outcome.fence ??
        (throw const OperationFailure(FailureCode.storageUnavailable));
    cancellation.check();
    return gate.submit(
      actor,
      (context) => repository.write(
        (records) => context.linearize(() {
          _ensureAdmission();
          final profile = _profile(records, profileId);
          _expected(profile, expectedRevision);
          _credentialRecord(records, profile);
          _usable(profile.endpointId);
          records.deleteProfile(profileId);
          records.deleteCredential(profile.credentialId);
          EndpointReferences.remove(records, profile.endpointId);
          _advanceSettings(records);
          return MutationValue(
            entityId: profileId,
            revision: profile.profileRevision,
          );
        }, fence: fence),
      ),
    );
  });

  Future<OperationResult<MutationValue>> _mutate(
    Actor actor,
    AuthenticationInput? input,
    Future<OperationResult<MutationValue>> Function(WorkCancellation) body,
  ) async {
    final cancellation = WorkCancellation();
    final release = updateActivity?.begin(UpdateBlocker.data);
    final done = Completer<void>();
    _tokens.add(cancellation);
    _pending.add(done.future);
    try {
      _ensureAdmission();
      return await body(cancellation);
    } catch (error, stack) {
      try {
        onFailure?.call(error, stack);
      } catch (_) {}
      final failure = error is OperationFailure
          ? error
          : error is WorkCancelled
          ? OperationFailure(
              _stopped ? FailureCode.shuttingDown : FailureCode.conflict,
            )
          : const OperationFailure(
              FailureCode.storageUnavailable,
              retryable: true,
            );
      return await gate.submit(actor, (_) => throw failure);
    } finally {
      input?.dispose();
      _tokens.remove(cancellation);
      _pending.remove(done.future);
      done.complete();
      release?.call();
    }
  }

  void _ensureAdmission() {
    if (_stopped) throw const OperationFailure(FailureCode.shuttingDown);
  }

  void _usable(String endpointId) {
    if (connections.isQuarantined(endpointId))
      throw const OperationFailure(
        FailureCode.cleanupRequired,
        retryable: true,
        reason: FailureReason.connectionCleanup,
      );
  }

  String _newId() {
    final id = newId();
    if (!isCanonicalUuid(id))
      throw const OperationFailure(FailureCode.storageUnavailable);
    return id;
  }

  static void _validRevision(int n) {
    if (n < 1 || n > 9007199254740991)
      throw const OperationFailure(FailureCode.storageUnavailable);
  }

  static void _expected(Profile p, int revision) {
    if (revision < 1 || revision > 9007199254740991)
      throw const OperationFailure(
        FailureCode.invalidArgument,
        field: OperationField.expectedRevision,
      );
    if (p.profileRevision != revision)
      throw const OperationFailure(
        FailureCode.conflict,
        field: OperationField.expectedRevision,
      );
  }

  static Profile _profile(DomainRead records, String id) {
    if (!isCanonicalUuid(id))
      throw const OperationFailure(
        FailureCode.invalidArgument,
        field: OperationField.profileId,
      );
    final p = records.profile(id);
    if (p == null) throw const OperationFailure(FailureCode.profileNotFound);
    _validRevision(p.profileRevision);
    _validRevision(p.connectionRevision);
    return p;
  }

  static Credential _credentialRecord(DomainRead records, Profile p) {
    final c = records.credential(p.credentialId);
    if (c == null ||
        c.profileId != p.profileId ||
        c.kind != p.authKind ||
        c.protectedBytes.isEmpty ||
        c.protectedBytes.length > 2 * 1024 * 1024)
      throw const OperationFailure(FailureCode.storageUnavailable);
    _validRevision(c.secretRevision);
    return c;
  }

  static EndpointTrust _endpoint(DomainRead records, String id) {
    final e = records.endpoint(id);
    if (e == null || e.profileRefCount < 1)
      throw const OperationFailure(FailureCode.storageUnavailable);
    _validRevision(e.trustRevision);
    _validRevision(e.observationRevision);
    return e;
  }

  static List<ProfileView> catalogProfiles(DomainRead records) =>
      (records.profiles()..sort(_compareProfiles))
          .map((p) => _view(records, p))
          .toList();

  static ProfileView _view(DomainRead records, Profile p) {
    _credentialRecord(records, p);
    _endpoint(records, p.endpointId);
    if (!isCanonicalUuid(p.profileId) ||
        !isCanonicalUuid(p.credentialId) ||
        !{'password', 'privateKey'}.contains(p.authKind))
      throw const OperationFailure(FailureCode.storageUnavailable);
    _validRevision(p.profileRevision);
    _validRevision(p.connectionRevision);
    return ProfileView(
      profileId: p.profileId,
      revision: p.profileRevision,
      connectionRevision: p.connectionRevision,
      displayName: p.displayName,
      host: p.originalHost,
      port: p.port,
      username: p.username,
      authKind: p.authKind == 'password'
          ? AuthKind.password
          : AuthKind.privateKey,
      hasCredential: true,
      allowClassicalSsh: p.allowClassicalSsh,
      endpointId: p.endpointId,
    );
  }

  static Credential _credential(
    String id,
    String profileId,
    int revision,
    PreparedCredential prepared,
  ) => Credential()
    ..credentialId = id
    ..profileId = profileId
    ..kind = prepared.kind.name
    ..secretRevision = revision
    ..protectedBytes = prepared.ciphertext.toList()
    ..publicKeyType = prepared.inspection?.keyType
    ..publicKeyBytes = prepared.inspection?.publicKeyBytes.toList()
    ..publicKeyBits = prepared.inspection?.bits;
  static void _applyFields(Profile p, ValidatedProfileFields f) {
    p.displayName = f.displayName;
    p.originalHost = f.originalHost;
    p.normalizedHost = f.normalizedHost;
    p.port = f.port;
    p.username = f.username;
    p.endpointId = f.endpointId;
  }

  static int _advanceSettings(DomainTransaction records) {
    final settings = records.settings;
    settings.dataRevision = nextRevision(settings.dataRevision);
    settings.profilesListRevision = nextRevision(settings.profilesListRevision);
    records.putSettings(settings);
    SyncRepository.markDirty(records);
    return settings.dataRevision;
  }

  static int _compareProfiles(Profile a, Profile b) {
    final time = a.createdAt.compareTo(b.createdAt);
    return time != 0 ? time : a.profileId.compareTo(b.profileId);
  }

  static Map<String, Object?> _authPayload(AuthenticationInput input) =>
      switch (input) {
        PasswordInput() => {'kind': 'password', 'password': input.password},
        PrivateKeyInput() => {
          'kind': 'privateKey',
          'keyBase64': base64.encode(input.bytes),
          if (input.passphrase != null) 'passphrase': input.passphrase,
        },
      };

  @override
  Future<void> stopAdmission() async {
    _stopped = true;
  }

  @override
  Future<void> cancelPending() async {
    for (final token in List.of(_tokens)) {
      token.cancel();
    }
  }

  @override
  Future<void> closeSessions() => drain();
  @override
  Future<void> drain() => Future.wait(List.of(_pending));
  @override
  Future<void> dispose() async {
    await stopAdmission();
    await cancelPending();
    await drain();
  }
}
