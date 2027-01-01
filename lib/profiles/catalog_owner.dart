import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/actor.dart';
import '../domain/error_presentation.dart';
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../runtime/capability.dart';
import '../runtime/owned_work.dart';
import '../runtime/platform_ports.dart';
import '../runtime/update_activity.dart';
import '../storage/domain_repository.dart';
import '../sync/sync_repository.dart';
import 'catalog.dart';
import 'catalog_commands.dart';
import 'credential_input.dart';
import 'import_formats.dart';
import 'profile_owner.dart';

part 'import_controller.dart';

const _conflict = OperationFailure(FailureCode.conflict);
const _invalid = OperationFailure(FailureCode.invalidArgument);

/// All catalog commands use the profile owner's serialized domain transaction.
/// No transport changes or per-profile mutations for organizational edits.
final class CatalogOwner implements CatalogOperations, RuntimeCapability {
  CatalogOwner(this._profiles, {PlatformCatalogImportPort? importPort})
    : _importPort = importPort;
  final ProfileOwner _profiles;
  final PlatformCatalogImportPort? _importPort;
  List<ProfileView> profilesFor(CatalogSnapshot expected, Actor actor) =>
      _profiles.repository.read((r) {
        if (!expected.sameVersion(CatalogSnapshot.capture(actor, r)))
          throw _conflict;
        return ProfileOwner.catalogProfiles(r);
      });

  bool sameIdentity(CatalogSnapshot snapshot, Actor actor) =>
      _profiles.repository.read((r) => snapshot.matchesIdentity(actor, r));

  ServerCatalog preview(CatalogSnapshot snapshot, CatalogChange change) =>
      _apply(snapshot, change).catalog;

  bool get supportsImport => _importPort != null;
  ImportController? _current;
  bool _opening = false;
  bool get importing => _opening || _current != null;
  final _work = <Future<void>>{};

  Future<ImportController> openImport(Actor actor) async {
    _admit();
    final port = _importPort;
    if (port == null) throw _invalid;
    if (_opening || _current != null) throw _conflict;
    _opening = true;
    VoidCallback? release;
    try {
      final reservation = _profiles.updateActivity?.pendingAdmission;
      if (reservation != null && !await reservation) throw _conflict;
      _admit();
      release = _profiles.updateActivity?.begin(UpdateBlocker.dialog);
      final initial = await _importSnapshot(actor);
      _admit();
      final wizard = ImportController._(this, actor, port, initial, release);
      _current = wizard;
      return wizard;
    } catch (_) {
      release?.call();
      rethrow;
    } finally {
      _opening = false;
    }
  }

  Future<_ImportSnapshot> _importSnapshot(Actor actor) =>
      _profiles.gate.prepare(
        actor,
        (context) => context.read(() {
          _admit();
          return _profiles.repository.read(
            (r) => (
              snapshot: CatalogSnapshot.capture(actor, r),
              existing: {
                for (final p in r.profiles())
                  (p.normalizedHost, p.port, p.username),
              },
            ),
          );
        }),
      );

  Future<void> _track(Future<void> action) {
    _work.add(action);
    return action.whenComplete(() => _work.remove(action));
  }

  bool _stopped = false;
  @override
  String get id => 'catalog';

  void _admit() {
    if (_stopped) throw const OperationFailure(FailureCode.shuttingDown);
  }

  @override
  Future<CatalogSnapshot> readCatalog(Actor actor) => _profiles.gate.prepare(
    actor,
    (context) => context.read(() {
      _admit();
      return _profiles.repository.read(
        (r) => CatalogSnapshot.capture(actor, r),
      );
    }),
    blocksUpdate: false,
  );

  @override
  Future<OperationResult<MutationValue>> createWithAssignment(
    Actor actor,
    ProfileDraft draft, {
    required String mutationId,
    required CatalogRequest request,
    String? groupId,
    Set<String> tagIds = const {},
  }) {
    if (_stopped) {
      draft.authentication.dispose();
      return Future.value(
        const OperationResult.failure(
          OperationFailure(FailureCode.shuttingDown),
        ),
      );
    }
    return _profiles.createWithAssignment(
      actor,
      draft,
      mutationId: mutationId,
      request: request,
      groupId: groupId,
      tagIds: tagIds,
    );
  }

  @override
  Future<OperationResult<MutationValue>> changeCatalog(
    Actor actor,
    CatalogRequest request,
    CatalogChange change,
  ) => _profiles.gate.submit(actor, (context) {
    _admit();
    if (!request.claim()) throw _conflict;
    final prepared = context.read(
      () => _profiles.repository.read((r) {
        request.check(actor, r);
        return _apply(request.snapshot, change);
      }),
    );
    return _profiles.repository.write(
      (r) => context.linearize(() {
        _admit();
        request.check(actor, r);
        final previous = r.readCatalog();
        if (previous.catalog.payload != request.snapshot.catalog.payload) {
          throw _conflict;
        }
        final changed = r.replaceCatalog(prepared.catalog, previous: previous);
        if (changed) {
          final settings = r.settings;
          settings.dataRevision = nextRevision(settings.dataRevision);
          r.putSettings(settings);
          SyncRepository.markDirty(r);
        }
        request.captureCommit(r);
        return MutationValue(
          entityId: prepared.id,
          revision: previous.revision + (changed ? 1 : 0),
        );
      }),
    );
  });

  ({String id, ServerCatalog catalog}) _apply(
    CatalogSnapshot snapshot,
    CatalogChange change,
  ) {
    final catalog = snapshot.catalog;
    final groups = {...catalog.groups},
        tags = {...catalog.tags},
        members = {...catalog.members};
    final profileIds = snapshot.profileRevisions.keys.toSet();
    void assign(String profileId, String? groupId, Set<String> tagIds) {
      if (groupId == null && tagIds.isEmpty) {
        members.remove(profileId);
      } else {
        members[profileId] = CatalogMember(
          profileId: profileId,
          groupId: groupId,
          tagIds: tagIds,
        );
      }
    }

    final String id;
    switch (change) {
      case SaveGroup():
        id = change.id ?? _profiles.newId();
        if (groups.containsKey(id) != (change.id != null)) throw _conflict;
        groups[id] = CatalogGroup(
          id: id,
          name: change.name,
          parentId: change.parentId,
          username: change.username,
          port: change.port,
        );
      case SaveTag():
        id = change.id ?? _profiles.newId();
        if (tags.containsKey(id) != (change.id != null)) throw _conflict;
        tags[id] = CatalogTag(id: id, name: change.name);
      case RemoveGroup():
        if (!change.confirmed) throw _invalid;
        id = change.id;
        if (groups.remove(id) == null ||
            groups.values.any((group) => group.parentId == id)) {
          throw _conflict;
        }
        for (final m in catalog.members.values) {
          if (m.groupId == id) assign(m.profileId, null, m.tagIds);
        }
      case RemoveTag():
        if (!change.confirmed) throw _invalid;
        id = change.id;
        if (tags.remove(id) == null) throw _conflict;
        for (final m in catalog.members.values) {
          if (m.tagIds.contains(id))
            assign(m.profileId, m.groupId, m.tagIds.difference({id}));
        }
      case AssignProfiles():
        final selected = change.profileIds;
        if (selected.isEmpty ||
            selected.length > 1000 ||
            selected.toSet().length != selected.length ||
            (!change.replaceGroup && change.groupId != null) ||
            change.add.intersection(change.remove).isNotEmpty)
          throw _invalid;
        if (!profileIds.containsAll(selected) ||
            change.groupId != null && !groups.containsKey(change.groupId) ||
            !change.add.every(tags.containsKey) ||
            !change.remove.every(tags.containsKey)) {
          throw _conflict;
        }
        id = selected.first;
        for (final target in selected) {
          final current = members[target];
          assign(
            target,
            change.replaceGroup ? change.groupId : current?.groupId,
            {...?current?.tagIds, ...change.add}..removeAll(change.remove),
          );
        }
    }
    return (
      id: id,
      catalog: ServerCatalog(
        groups: groups.values,
        tags: tags.values,
        members: members.values,
        profileIds: profileIds,
      ),
    );
  }

  @override
  Future<void> stopAdmission() async {
    _stopped = true;
  }

  @override
  Future<void> cancelPending() async {
    _current?.close();
  }

  @override
  Future<void> closeSessions() async {}
  @override
  Future<void> drain() async {
    await Future.wait(_work.toList());
    await _profiles.gate.drain();
  }

  @override
  Future<void> dispose() async {
    await stopAdmission();
    await cancelPending();
    await drain();
  }
}
