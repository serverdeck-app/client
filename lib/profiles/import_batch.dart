part of 'profile_owner.dart';

/// All writes were issued, but commit or response authorization was not
/// confirmed. Only a fresh preview can tell the caller which rows exist.
final class ImportUnconfirmed implements Exception {
  const ImportUnconfirmed();
}

typedef _ImportEntry = ({
  int index,
  String profileId,
  String credentialId,
  ValidatedProfileFields fields,
});

extension ProfileImport on ProfileOwner {
  /// One native UI command. No receipt material or source data is persisted.
  /// After an uncertain response a new preview checks the current endpoints.
  Future<Map<int, String>> importProfiles(
    Actor actor,
    CatalogRequest request,
    List<ImportTarget> selected,
    AuthenticationInput input, {
    required String? groupId,
    required Set<String> tagIds,
    required WorkCancellation signal,
  }) async {
    final rows = List<ImportTarget>.unmodifiable(selected);
    final tags = Set<String>.unmodifiable(tagIds);
    final result = <int, String>{};
    var awaitingConfirmation = false;
    final response = await _mutate(actor, input, (cancellation) async {
      if (!request.claim() ||
          rows.isEmpty ||
          rows.length > 32 ||
          rows.map((r) => r.sourceIndex).toSet().length != rows.length) {
        throw const OperationFailure(FailureCode.invalidArgument);
      }
      final detach = signal.listen(cancellation.cancel);
      final prepared = <PreparedCredential>[];
      try {
        final entries = <_ImportEntry>[
          for (final row in rows)
            (
              index: row.sourceIndex,
              profileId: _newId(),
              credentialId: _newId(),
              fields: validateProfileValues(
                displayName: row.displayName,
                host: row.host,
                username: row.username,
                port: row.port,
              ),
            ),
        ];
        ServerCatalog? validate(DomainRead r) {
          _ensureAdmission();
          // An explicit cancellation before the write is a known no-effect
          // outcome. Do not let the generic gate map it to a storage failure.
          if (cancellation.isCancelled)
            throw const OperationFailure(FailureCode.conflict);
          request.check(actor, r);
          final all = r.profiles();
          final destinations = {
            for (final p in all) (p.normalizedHost, p.port, p.username),
          };
          for (final row in entries) {
            final f = row.fields;
            _usable(f.endpointId);
            if (row.index < 1 ||
                row.index > 500 ||
                !destinations.add((f.normalizedHost, f.port, f.username))) {
              throw const OperationFailure(FailureCode.conflict);
            }
          }
          return ProfileOwner._planInsertion(
            r,
            entries.map((row) => row.profileId),
            groupId,
            tags,
          );
        }

        await gate.prepare(
          actor,
          (context) => context.read(() => repository.read(validate)),
        );
        cancellation.check();
        for (final row in entries) {
          prepared.add(
            await credentials.prepare(
              input,
              credentialId: row.credentialId,
              cancellation: cancellation,
            ),
          );
          cancellation.check();
          await gate.prepare(
            actor,
            (context) => context.read(
              () => repository.read((r) => request.check(actor, r)),
            ),
          );
          cancellation.check();
        }
        return await gate.submit(
          actor,
          (context) => repository.write(
            (r) => context.linearize(() {
              final next = validate(r);
              for (final (index, row) in entries.indexed) {
                _insertPrepared(
                  r,
                  row.profileId,
                  row.credentialId,
                  row.fields,
                  prepared[index],
                  imported: true,
                );
                result[row.index] = row.profileId;
              }
              if (next != null) r.replaceCatalog(next);
              ProfileOwner._advanceSettings(r);
              request.captureCommit(r);
              awaitingConfirmation = true;
              return MutationValue(
                entityId: entries.first.profileId,
                revision: 1,
              );
            }),
          ),
        );
      } finally {
        detach();
        for (final material in prepared) {
          material.dispose();
        }
      }
    });
    if (response.error case final error?) {
      if (awaitingConfirmation) throw const ImportUnconfirmed();
      if (signal.isCancelled && error.code == FailureCode.conflict) {
        throw const WorkCancelled();
      }
      throw error;
    }
    return Map.unmodifiable(result);
  }
}
