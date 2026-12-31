import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/profiles/catalog.dart';
import 'package:serverdeck/sync/sync_json.dart';

import '../fixtures/catalog.dart';

final _id = CatalogFixture.id;

Matcher _fails(FailureCode code) =>
    throwsA(isA<OperationFailure>().having((e) => e.code, 'code', code));

void main() {
  final invalid = _fails(FailureCode.invalidArgument);
  final conflict = _fails(FailureCode.conflict);
  final limit = _fails(FailureCode.resourceExhausted);
  final fixture = CatalogFixture();
  final root = _id(1001), leaf = _id(1002), prod = _id(2001), web = _id(2002);
  ServerCatalog parse(Object? raw) =>
      ServerCatalog.parse(raw, profileIds: fixture.profileIds);
  ServerCatalog decode(String payload) =>
      ServerCatalog.decode(payload, profileIds: fixture.profileIds);
  ServerCatalog make({
    Iterable<CatalogGroup> groups = const [],
    Iterable<CatalogTag> tags = const [],
    Iterable<CatalogMember> members = const [],
  }) => ServerCatalog(
    groups: groups,
    tags: tags,
    members: members,
    profileIds: fixture.profileIds,
  );

  test('empty, canonical snapshot and immutable decoded assignments', () {
    const empty = '{"groups":[],"members":[],"tags":[]}';
    expect(ServerCatalog.empty().payload, empty);
    expect(decode(empty).isEmpty, isTrue);
    final raw = fixture.snapshot();
    final catalog = parse(raw);
    expect(catalog.payload, utf8.decode(canonicalSyncJson(raw)));
    expect(decode(catalog.payload).toJson(), raw);
    expect(catalog.isEmpty, isFalse);
    final member = catalog.members[_id(1)]!;
    expect(member.groupId, leaf);
    expect(member.tagIds, {prod, web});
    expect(() => member.tagIds.clear(), throwsUnsupportedError);
    expect(() => catalog.members.clear(), throwsUnsupportedError);
    expect(() => catalog.tags.clear(), throwsUnsupportedError);
    expect(() => catalog.groups.clear(), throwsUnsupportedError);
    final detached = catalog.toJson();
    (detached['members'] as List).clear();
    expect(catalog.toJson(), raw);
    final removed = catalog.withoutProfile(_id(0));
    expect(removed.members.keys, [_id(1)]);
    expect(removed.withoutProfile(_id(0)).payload, removed.payload);
    expect(removed.withoutProfile(_id(1)).isEmpty, isFalse);
    expect(catalog.members, hasLength(2));
  });

  test('insertion before existing IDs shifts indices but retains UUIDs', () {
    final catalog = parse(fixture.snapshot());
    final mutable = {web, prod};
    final member = CatalogMember(
      profileId: _id(1),
      groupId: leaf,
      tagIds: mutable,
    );
    mutable.clear();
    final shifted = make(
      groups: [
        ...catalog.groups.values.toList().reversed,
        CatalogGroup(id: _id(4), name: 'New'),
      ],
      tags: [
        ...catalog.tags.values,
        CatalogTag(id: _id(5), name: 'db'),
      ],
      members: [member, catalog.members[_id(0)]!],
    );
    expect(shifted.toJson()['members'], [
      [
        _id(0),
        1,
        [1],
      ],
      [
        _id(1),
        2,
        [1, 2],
      ],
    ]);
    final checked = decode(shifted.payload).members[_id(1)]!;
    expect(checked.groupId, leaf);
    expect(checked.tagIds, {web, prod});
  });

  test('corruption and noncanonical JSON never become an empty catalog', () {
    final valid = parse(fixture.snapshot()).payload;
    for (final payload in [
      '',
      'null',
      '\ufeff$valid',
      '$valid\n',
      valid.substring(0, valid.length - 1),
      jsonEncode(fixture.snapshot()), // wrong key order
      valid.replaceFirst('"groups":', r'"gr\u006fups":[],"groups":'),
      valid.replaceFirst('Shop', r'\u0053hop'),
      valid.replaceFirst('Shop', '\ud800'),
      valid.replaceFirst('Shop', r'\udc00'),
      valid.replaceFirst('2222', '2222.0'),
    ]) {
      expect(() => decode(payload), invalid);
    }
  });

  test('exact fields, types and strictly ordered UUID v4 arrays', () {
    final raw = fixture.snapshot();
    final group = (raw['groups'] as List).first as Map<String, Object?>;
    final tag = (raw['tags'] as List).first as Map<String, Object?>;
    for (final changed in <Object?>[
      null,
      [],
      {},
      {...raw, 'unexpected': true},
      for (final key in raw.keys) ...[
        {...raw}..remove(key),
        {...raw, key: null},
        {...raw, key: (raw[key] as List).reversed.toList()},
        {
          ...raw,
          key: [(raw[key] as List).first, ...raw[key] as List],
        },
      ],
      for (final bad in [
        for (final key in group.keys) {...group}..remove(key),
        {...group, 'password': 'forbidden'},
        {...group, 'name': ' Shop '},
        {...group, 'parentId': 0},
        {...group, 'username': true},
        {...group, 'port': '22'},
      ])
        {
          ...raw,
          'groups': [bad, (raw['groups'] as List).last],
        },
      for (final bad in [
        {...tag}..remove('id'),
        {...tag}..remove('name'),
        {...tag, 'localId': 5},
        {...tag, 'name': 'prod '},
        {...tag, 'name': 7},
      ])
        {
          ...raw,
          'tags': [bad, (raw['tags'] as List).last],
        },
    ]) {
      expect(() => parse(changed), invalid);
    }
    for (final id in [
      root.replaceFirst('-8000-', '-A000-'),
      root.replaceFirst('-4000-', '-1000-'),
      root.replaceFirst('-8000-', '-7000-'),
      'short',
    ]) {
      expect(
        () => parse({
          'groups': [
            {...group, 'id': id},
          ],
          'tags': [],
          'members': [],
        }),
        invalid,
      );
    }
  });

  test('indices are bounded, ordered, integral and never orphaned', () {
    final raw = fixture.snapshot();
    for (final row in [
      null,
      [],
      [_id(0), 0],
      [_id(0), 0, [], null],
      [_id(0), null, []],
      [_id(3), 0, []],
      for (final index in [-1, 2, 1.0, true, '0']) ...[
        [_id(0), index, []],
        [
          _id(0),
          null,
          [index],
        ],
      ],
      [
        _id(0),
        null,
        [1, 0],
      ],
      [
        _id(0),
        1,
        [0, 0],
      ],
      [_id(0), null, null],
      [
        _id(0),
        0,
        [null],
      ],
    ]) {
      expect(
        () => parse({
          ...raw,
          'members': [row],
        }),
        invalid,
      );
    }
    for (final member in [
      CatalogMember(profileId: _id(0)),
      CatalogMember(profileId: _id(0), groupId: root),
      CatalogMember(profileId: _id(0), tagIds: {prod}),
    ]) {
      expect(() => make(members: [member]), invalid);
    }
  });

  test('branches allow four levels, reject cycles and unknown parents', () {
    CatalogGroup node(int n, int? parent) => CatalogGroup(
      id: _id(n),
      name: 'level$n',
      parentId: parent == null ? null : _id(parent),
    );
    final chain = [node(1, null), node(2, 1), node(3, 2), node(4, 3)];
    final tree = make(groups: chain.reversed);
    expect(tree.groupPath(_id(4)), 'level1 / level2 / level3 / level4');
    expect(tree.subtree(_id(3)), {_id(3), _id(4)});
    expect(() => make(groups: [...chain, node(5, 4)]), limit);
    expect(() => make(groups: [node(1, 4), ...chain.skip(1)]), invalid);
    expect(() => make(groups: [node(1, 1)]), invalid);
    expect(() => make(groups: [node(1, 2)]), invalid);
    expect(() => make(groups: [node(1, null), node(1, null)]), invalid);
  });

  test('names trim locally, preserve Unicode scalars and reject controls', () {
    ServerCatalog groupName(String name) => make(
      groups: [CatalogGroup(id: root, name: name)],
    );
    ServerCatalog tagName(String name) => make(
      tags: [CatalogTag(id: prod, name: name)],
    );
    expect(groupName('  a  b  ').groups[root]!.name, 'a  b');
    expect(tagName('  web  ').tags[prod]!.name, 'web');
    expect(groupName('📦' * 64).groups, hasLength(1));
    expect(tagName('📦' * 32).tags, hasLength(1));
    expect(() => groupName('x' * 65), invalid);
    expect(() => tagName('x' * 33), invalid);
    for (final name in [
      ' ',
      'a/b',
      'a\u0000b',
      'a\u200db',
      'a\u2028b',
      'a\u2029b',
      '\ud800',
      '\udc00',
    ]) {
      expect(() => groupName(name), invalid);
      expect(() => tagName(name), invalid);
    }
    for (final name in [' ВСЕ ', 'без ГРУППЫ']) {
      expect(
        () => make(
          groups: [
            CatalogGroup(id: root, name: 'Allowed'),
            CatalogGroup(id: leaf, parentId: root, name: name),
          ],
        ),
        invalid,
      );
      expect(tagName(name).tags, hasLength(1));
    }
  });

  test(
    'scoped uniqueness and sibling display order are independent of UUIDs',
    () {
      final parents = [
        CatalogGroup(id: root, name: 'Z'),
        CatalogGroup(id: leaf, name: 'a'),
      ];
      final child = CatalogGroup(id: _id(3), name: 'Web', parentId: root);
      final same = CatalogGroup(id: _id(4), name: 'WEB', parentId: leaf);
      final tree = make(
        groups: [
          ...parents,
          child,
          same,
          CatalogGroup(id: _id(5), name: 'db', parentId: leaf),
        ],
        tags: [
          CatalogTag(id: prod, name: 'Z'),
          CatalogTag(id: web, name: 'a'),
        ],
      );
      expect(tree.sortedGroups.map((g) => g.name), [
        'a',
        'db',
        'WEB',
        'Z',
        'Web',
      ]);
      expect(tree.sortedTags.map((t) => t.id), [web, prod]);
      expect(
        () => make(
          groups: [
            ...parents,
            CatalogGroup(id: _id(5), name: ' z '),
          ],
        ),
        conflict,
      );
      expect(
        () => make(
          groups: [
            ...parents,
            child,
            CatalogGroup(id: _id(5), name: ' WEB ', parentId: root),
          ],
        ),
        conflict,
      );
      expect(
        () => make(
          tags: [
            CatalogTag(id: prod, name: 'ПРОД'),
            CatalogTag(id: web, name: ' прод '),
          ],
        ),
        conflict,
      );
    },
  );

  test('group defaults use the SSH login constraints', () {
    ServerCatalog withLogin(String? username, int? port) => make(
      groups: [
        CatalogGroup(id: root, name: 'g', username: username, port: port),
      ],
    );
    expect(withLogin('👤' * 255, 65535).groups, hasLength(1));
    expect(withLogin(null, 1).groups, hasLength(1));
    for (final username in ['', 'a b', 'a\u200db', 'x' * 256, '\ud800']) {
      expect(() => withLogin(username, null), invalid);
    }
    for (final port in [0, 65536]) {
      expect(() => withLogin(null, port), invalid);
    }
  });

  test(
    'limits include 128 groups, 256 tags, 16 per member and 1000 members',
    () {
      ServerCatalog sized({
        int g = 128,
        int t = 256,
        int n = 16,
        int m = 1000,
      }) => ServerCatalog(
        groups: [
          for (var i = 0; i < g; i++) CatalogGroup(id: _id(i), name: 'g$i'),
        ],
        tags: [for (var i = 0; i < t; i++) CatalogTag(id: _id(i), name: 't$i')],
        members: [
          for (var i = 0; i < m; i++)
            CatalogMember(
              profileId: _id(i),
              tagIds: {for (var j = 0; j < n; j++) _id(j)},
            ),
        ],
        profileIds: {for (var i = 0; i < m; i++) _id(i)},
      );
      expect(sized().members, hasLength(1000));
      expect(() => sized(g: 129), limit);
      expect(() => sized(t: 257), limit);
      expect(() => sized(n: 17), limit);
      expect(() => sized(m: 1001), limit);
    },
  );

  test('UTF-8 budget accepts 262144 bytes exactly and rejects one more', () {
    final profiles = {for (var i = 0; i < 1000; i++) _id(i)};
    final groups = [
      for (var i = 0; i < 128; i++)
        {
          'id': _id(i),
          'name': 'g$i',
          'username': 'a',
          'port': null,
          'parentId': null,
        },
    ];
    final suffix = '📦' * 22;
    final raw = {
      'groups': groups,
      'members': [
        for (final profile in profiles)
          [
            profile,
            0,
            [for (var i = 240; i < 256; i++) i],
          ],
      ],
      'tags': [
        for (var i = 0; i < 256; i++) {'id': _id(i), 'name': 't$i$suffix'},
      ],
    };
    var remaining = 262144 - canonicalSyncJson(raw).length;
    for (final group in groups) {
      final count = (remaining ~/ 4).clamp(0, 254);
      group['username'] = 'a' + '👤' * count;
      remaining -= count * 4;
    }
    groups.last['name'] = 'last' + 'x' * remaining;
    final exact = utf8.decode(canonicalSyncJson(raw));
    expect(utf8.encode(exact), hasLength(262144));
    expect(ServerCatalog.decode(exact, profileIds: profiles).payload, exact);
    groups.last['name'] = groups.last['name']! + 'x';
    expect(() => ServerCatalog.parse(raw, profileIds: profiles), limit);
    expect(
      () => ServerCatalog.decode(
        utf8.decode(canonicalSyncJson(raw)),
        profileIds: profiles,
      ),
      limit,
    );
  });

  test('each proposed field selects its own nearest source', () {
    final catalog = parse(fixture.snapshot());
    final suggestion = catalog.resolve(groupId: leaf);
    expect(suggestion.username, 'deploy');
    expect(suggestion.usernameSource, CatalogSource.group);
    expect(suggestion.usernameGroupId, root);
    expect(suggestion.port, 2200);
    expect(suggestion.portSource, CatalogSource.group);
    expect(suggestion.portGroupId, leaf);
    final mixed = catalog.resolve(
      groupId: leaf,
      importedUsername: 'admin',
      importedPort: 2220,
      port: 22,
    );
    expect(mixed.username, 'admin');
    expect(mixed.usernameSource, CatalogSource.imported);
    expect(mixed.port, 22);
    expect(mixed.portSource, CatalogSource.manual);
    expect(mixed.portGroupId, isNull);
    final explicit = catalog.resolve(
      groupId: root,
      username: 'admin',
      importedPort: 2022,
    );
    expect(explicit.usernameSource, CatalogSource.manual);
    expect(explicit.portSource, CatalogSource.imported);
    expect(explicit.port, 2022);
    final unset = catalog.resolve();
    expect(unset.username, isNull);
    expect(unset.usernameSource, CatalogSource.missing);
    expect(unset.port, 22);
    expect(unset.portSource, CatalogSource.fallback);
    expect(() => catalog.resolve(groupId: _id(55)), invalid);
  });

  test('filters intersect subtree, all tags and text without duplicates', () {
    final big = CatalogFixture(count: 1000);
    final all = big.profiles.reversed.toList();
    final catalog = ServerCatalog.parse(
      big.snapshot(),
      profileIds: big.profileIds,
    );
    final filtered = catalog.filter(
      [...all, all.first],
      groupId: root,
      tagIds: {prod, web},
      query: ' HOST-9 ',
    );
    expect(
      filtered,
      all.where((p) => p.host.startsWith('host-9') && p.username == 'admin'),
    );
    expect(catalog.filter(all, groupId: leaf, query: 'DePloy'), isEmpty);
    expect(catalog.filter(all, query: 'SERVER 0'), [all.last]);
    expect(catalog.filter(all, query: ' AdMiN '), hasLength(500));
    expect(catalog.filter(all), all);
    expect(ServerCatalog.empty().filter([]), isEmpty);
    final ungrouped = make(
      tags: catalog.tags.values,
      members: [
        CatalogMember(profileId: _id(0), tagIds: {prod}),
      ],
    );
    expect(
      ungrouped.filter(fixture.profiles, ungrouped: true),
      fixture.profiles,
    );
    expect(
      ungrouped.filter(fixture.profiles, ungrouped: true, tagIds: {prod}),
      [fixture.profiles.first],
    );
  });
}
