part of 'domain_repository.dart';

typedef StoredCatalog = ({ServerCatalog catalog, int revision});

/// The presence of a row under another ID is corruption, not an empty catalog.
CatalogRecord? checkedCatalogRecord(List<CatalogRecord> rows) {
  if (rows.isEmpty) return null;
  if (rows.length != 1 || rows.single.id != 1) {
    throw const OperationFailure(FailureCode.storageUnavailable);
  }
  return rows.single;
}

extension CatalogRead on DomainRead {
  /// Validate links in the same snapshot as the profile list. Never publish an
  /// empty replacement when the existing catalog cannot be decoded.
  StoredCatalog readCatalog({Set<String>? profileIds}) {
    final row = catalogRecord;
    if (row == null) return (catalog: ServerCatalog.empty(), revision: 0);
    const corrupt = OperationFailure(FailureCode.storageUnavailable);
    if (row.id != 1 ||
        row.catalogRevision < 1 ||
        row.catalogRevision > 9007199254740991) {
      throw corrupt;
    }
    try {
      return (
        catalog: ServerCatalog.decode(
          row.payload,
          profileIds: profileIds ?? {for (final p in profiles()) p.profileId},
        ),
        revision: row.catalogRevision,
      );
    } on OperationFailure {
      throw corrupt;
    }
  }
}

extension CatalogWrites on DomainTransaction {
  /// The calling command accounts for dataRevision and sync generation once,
  /// including for a batch. A sync apply replaces all links in a single step.
  bool replaceCatalog(ServerCatalog next, {StoredCatalog? previous}) {
    final before = previous ?? readCatalog();
    if (next.payload == before.catalog.payload) return false;
    for (final id in next.members.keys) {
      if (profile(id) == null)
        throw const OperationFailure(FailureCode.conflict);
    }
    putCatalog(
      CatalogRecord()
        ..catalogRevision = before.revision == 0
            ? 1
            : nextRevision(before.revision)
        ..payload = next.payload,
    );
    return true;
  }

  void removeCatalogMember(String id) {
    final before = readCatalog();
    if (!before.catalog.members.containsKey(id)) return;
    replaceCatalog(before.catalog.withoutProfile(id), previous: before);
  }
}
