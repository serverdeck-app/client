import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/storage/domain_repository.dart';
import 'package:serverdeck/sync/sync_repository.dart';

import 'catalog.dart';

ServerCatalog syncCatalog({
  String? tag,
  String? group,
  String? profile,
  bool insertBefore = false,
}) => ServerCatalog.parse(
  {
    'groups': [
      if (group != null)
        {
          'id': CatalogFixture.id(1001),
          'name': group,
          'parentId': null,
          'username': 'private-user',
          'port': 2222,
        },
    ],
    'tags': [
      if (insertBefore) {'id': CatalogFixture.id(2000), 'name': 'earlier'},
      if (tag != null) {'id': CatalogFixture.id(2001), 'name': tag},
    ],
    'members': [
      if (profile != null)
        [
          profile,
          group == null ? null : 0,
          [if (tag != null) insertBefore ? 1 : 0],
        ],
    ],
  },
  profileIds: {if (profile != null) profile},
);

Future<void> editCatalog(DomainRepository domain, ServerCatalog catalog) =>
    domain.write((r) {
      if (!r.replaceCatalog(catalog)) return;
      r.putSettings(
        r.settings..dataRevision = nextRevision(r.settings.dataRevision),
      );
      SyncRepository.markDirty(r);
    });
