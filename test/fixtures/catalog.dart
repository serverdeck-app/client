import 'dart:convert';
import 'dart:typed_data';

import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/credential_input.dart';

import 'profile_harness.dart';

/// Stable IDs and mutable inputs for validation, rollback and stale-result tests.
final class CatalogFixture {
  CatalogFixture({int count = 2}) : profiles = List.generate(count, profile);
  final List<ProfileView> profiles;
  int revision = 1, reads = 0;
  static String id(int n) => fixtureId(n + 5000);
  static ProfileView profile(int index) {
    final host = 'host-$index.example.test';
    final user = index.isEven ? 'deploy' : 'admin';
    final name = 'Server $index';
    return ProfileView(
      profileId: id(index),
      revision: 1,
      connectionRevision: 1,
      displayName: name,
      host: host,
      port: 22,
      username: user,
      authKind: AuthKind.password,
      hasCredential: true,
      endpointId: validateProfileValues(
        displayName: name,
        host: host,
        username: user,
      ).endpointId,
    );
  }

  Set<String> get profileIds => {for (final p in profiles) p.profileId};

  Map<String, Object?> snapshot() => {
    'groups': [
      {
        'id': id(1001),
        'name': 'Shop',
        'parentId': null,
        'username': 'deploy',
        'port': 2222,
      },
      {
        'id': id(1002),
        'name': 'Web',
        'parentId': id(1001),
        'username': null,
        'port': 2200,
      },
    ],
    'tags': [
      {'id': id(2001), 'name': 'prod'},
      {'id': id(2002), 'name': 'web'},
    ],
    'members': [
      for (var i = 0; i < profiles.length; i++)
        [
          profiles[i].profileId,
          i % 2,
          [0, if (i.isOdd) 1],
        ],
    ],
  };

  Uint8List csv(int count) {
    reads++;
    return utf8.encode(
      [
        'displayName,host,port,username',
        for (var i = 0; i < count; i++) 'Web $i,web-$i.example.test,22,deploy',
      ].join('\n'),
    );
  }
}
