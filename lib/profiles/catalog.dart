import 'dart:collection';
import 'dart:convert';

import '../domain/models.dart';
import '../sync/sync_json.dart';
import 'credential_input.dart' show validateProfileLogin;

const _invalid = OperationFailure(FailureCode.invalidArgument);
const _limit = OperationFailure(FailureCode.resourceExhausted);
const _conflict = OperationFailure(FailureCode.conflict);
final _forbidden = RegExp(r'[/\p{Cc}\p{Cf}\p{Zl}\p{Zp}]', unicode: true);

final class CatalogGroup {
  const CatalogGroup({
    required this.id,
    required this.name,
    this.parentId,
    this.username,
    this.port,
  });

  final String id, name;
  final String? parentId, username;
  final int? port;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'parentId': parentId,
    'port': port,
    'username': username,
  };
}

final class CatalogTag {
  const CatalogTag({required this.id, required this.name});

  final String id, name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

final class CatalogMember {
  CatalogMember({
    required this.profileId,
    this.groupId,
    Set<String> tagIds = const {},
  }) : tagIds = Set.unmodifiable(tagIds);

  final String profileId;
  final String? groupId;
  final Set<String> tagIds;
}

enum CatalogSource { manual, imported, group, fallback, missing }

final class CatalogDefaults {
  const CatalogDefaults._({
    required this.username,
    required this.port,
    required this.usernameSource,
    required this.portSource,
    required this.usernameGroupId,
    required this.portGroupId,
  });

  final String? username, usernameGroupId, portGroupId;
  final int port;
  final CatalogSource usernameSource, portSource;
}

/// Assignments use UUIDs internally. Only the canonical document uses indices.
final class ServerCatalog {
  static const maxBytes = 262144;
  static const maxGroups = 128;
  static const maxTags = 256;
  static const maxMembers = 1000;
  static const maxMemberTags = 16;
  static const maxDepth = 4;

  factory ServerCatalog.empty() => _empty;
  static final _empty = ServerCatalog._(const {}, const {}, const {}, const {});

  /// Local edits can arrive in any order and may contain exterior whitespace.
  factory ServerCatalog({
    required Iterable<CatalogGroup> groups,
    required Iterable<CatalogTag> tags,
    required Iterable<CatalogMember> members,
    required Set<String> profileIds,
  }) => ServerCatalog._(
    _index(
      groups.map(
        (g) => g.name == g.name.trim()
            ? g
            : CatalogGroup(
                id: g.id,
                name: g.name.trim(),
                parentId: g.parentId,
                username: g.username,
                port: g.port,
              ),
      ),
      maxGroups,
      (g) => g.id,
    ),
    _index(
      tags.map(
        (t) => t.name == t.name.trim()
            ? t
            : CatalogTag(id: t.id, name: t.name.trim()),
      ),
      maxTags,
      (t) => t.id,
    ),
    _index(members, maxMembers, (m) => m.profileId),
    profileIds,
  );

  factory ServerCatalog.decode(
    String payload, {
    required Set<String> profileIds,
  }) {
    if (payload.length > maxBytes) throw _limit;
    // UTF-8 encoding alone replaces unpaired surrogates with U+FFFD.
    if (!isWellFormedUnicode(payload)) throw _invalid;
    final bytes = utf8.encode(payload);
    if (bytes.length > maxBytes) throw _limit;
    final catalog = ServerCatalog.parse(
      strictSyncJson(bytes, maxBytes: maxBytes),
      profileIds: profileIds,
    );
    if (catalog.payload != payload) throw _invalid;
    return catalog;
  }

  /// Parse the catalog object inside an already decoded sync root.
  factory ServerCatalog.parse(Object? raw, {required Set<String> profileIds}) {
    if (raw is! Map<String, Object?> || raw.length != 3) throw _invalid;
    final groups = _index(
      _rows(raw['groups'], maxGroups).map(_readGroup),
      maxGroups,
      (g) => g.id,
      ordered: true,
    );
    final tags = _index(
      _rows(raw['tags'], maxTags).map(_readTag),
      maxTags,
      (t) => t.id,
      ordered: true,
    );
    final groupIds = groups.keys.toList(), tagIds = tags.keys.toList();
    final members = _index(
      _rows(
        raw['members'],
        maxMembers,
      ).map((row) => _readMember(row, groupIds, tagIds)),
      maxMembers,
      (m) => m.profileId,
      ordered: true,
    );
    return ServerCatalog._(groups, tags, members, profileIds);
  }

  ServerCatalog._(
    this.groups,
    this.tags,
    this.members,
    Set<String> profileIds,
  ) {
    final siblingNames = <(String?, String)>{};
    for (final g in groups.values) {
      final name = _name(g.name, 64);
      if (name == 'все' || name == 'без группы') throw _invalid;
      if (!siblingNames.add((g.parentId, name))) throw _conflict;
      validateProfileLogin(username: g.username ?? 'user', port: g.port ?? 22);
      if (path(g.id).length > maxDepth) throw _limit;
    }
    final tagNames = <String>{};
    for (final t in tags.values) {
      if (!tagNames.add(_name(t.name, 32))) throw _conflict;
    }
    for (final m in members.values) {
      if (m.tagIds.length > maxMemberTags) throw _limit;
      if (!profileIds.contains(m.profileId) ||
          (m.groupId == null
              ? m.tagIds.isEmpty
              : !groups.containsKey(m.groupId)) ||
          !m.tagIds.every(tags.containsKey))
        throw _invalid;
    }
    final bytes = canonicalSyncJson(toJson());
    if (bytes.length > maxBytes) throw _limit;
    _payload = utf8.decode(bytes);
  }

  final Map<String, CatalogGroup> groups;
  final Map<String, CatalogTag> tags;
  final Map<String, CatalogMember> members;
  late final String _payload;
  String get payload => _payload;

  bool get isEmpty => groups.isEmpty && tags.isEmpty && members.isEmpty;

  ServerCatalog withoutProfile(String profileId) {
    if (!members.containsKey(profileId)) return this;
    final kept = Map.of(members)..remove(profileId);
    return ServerCatalog._(
      groups,
      tags,
      Map.unmodifiable(kept),
      kept.keys.toSet(),
    );
  }

  Map<String, Object?> toJson() {
    final groupById = {for (final (i, id) in groups.keys.indexed) id: i};
    final tagById = {for (final (i, id) in tags.keys.indexed) id: i};
    return {
      'groups': [for (final group in groups.values) group.toJson()],
      'members': [
        for (final m in members.values)
          [
            m.profileId,
            groupById[m.groupId],
            [for (final id in m.tagIds) tagById[id]!]..sort(),
          ],
      ],
      'tags': [for (final tag in tags.values) tag.toJson()],
    };
  }

  List<CatalogGroup> path(String? groupId) {
    final branch = <CatalogGroup>[];
    while (groupId != null) {
      final group = groups[groupId] ?? (throw _invalid);
      if (branch.contains(group)) throw _invalid;
      branch.add(group);
      groupId = group.parentId;
    }
    return branch.reversed.toList();
  }

  String groupPath(String? groupId) => groupId == null
      ? 'Без группы'
      : path(groupId).map((g) => g.name).join(' / ');

  late final List<CatalogTag> sortedTags = List.unmodifiable(
    tags.values.toList()..sort((a, b) => _compare(a.name, a.id, b.name, b.id)),
  );

  late final List<CatalogGroup> sortedGroups = List.unmodifiable(_walk(null));

  Iterable<CatalogGroup> _walk(String? parentId) sync* {
    final children = groups.values.where((g) => g.parentId == parentId).toList()
      ..sort((a, b) => _compare(a.name, a.id, b.name, b.id));
    for (final child in children) {
      yield child;
      yield* _walk(child.id);
    }
  }

  Set<String> subtree(String groupId) {
    if (!groups.containsKey(groupId)) throw _invalid;
    return {groupId, for (final g in _walk(groupId)) g.id};
  }

  List<ProfileView> filter(
    Iterable<ProfileView> profiles, {
    String? groupId,
    bool ungrouped = false,
    Set<String> tagIds = const {},
    String query = '',
  }) {
    final branch = groupId == null ? null : subtree(groupId);
    final text = query.trim().toLowerCase();
    final seen = <String>{};
    return profiles.where((p) {
      final m = members[p.profileId];
      if ((ungrouped && m?.groupId != null) ||
          (branch != null && !branch.contains(m?.groupId)) ||
          (tagIds.isNotEmpty && (m == null || !m.tagIds.containsAll(tagIds))))
        return false;
      return (text.isEmpty ||
              p.displayName.toLowerCase().contains(text) ||
              p.host.toLowerCase().contains(text) ||
              p.username.toLowerCase().contains(text)) &&
          seen.add(p.profileId);
    }).toList();
  }

  CatalogDefaults resolve({
    String? groupId,
    String? username,
    int? port,
    String? importedUsername,
    int? importedPort,
  }) {
    final branch = path(groupId).reversed;
    (T?, CatalogSource, String?) field<T>(
      T? manual,
      T? imported,
      T? Function(CatalogGroup) get,
      T? fallback,
    ) {
      if (manual != null) return (manual, CatalogSource.manual, null);
      if (imported != null) return (imported, CatalogSource.imported, null);
      for (final group in branch) {
        final value = get(group);
        if (value != null) return (value, CatalogSource.group, group.id);
      }
      return (
        fallback,
        fallback == null ? CatalogSource.missing : CatalogSource.fallback,
        null,
      );
    }

    final (user, userSource, userGroup) = field(
      username,
      importedUsername,
      (g) => g.username,
      null,
    );
    final (number, portSource, portGroup) = field(
      port,
      importedPort,
      (g) => g.port,
      22,
    );
    return CatalogDefaults._(
      username: user,
      port: number!,
      usernameSource: userSource,
      portSource: portSource,
      usernameGroupId: userGroup,
      portGroupId: portGroup,
    );
  }
}

int _compare(String name, String id, String otherName, String otherId) {
  final order = name.toLowerCase().compareTo(otherName.toLowerCase());
  return order == 0 ? id.compareTo(otherId) : order;
}

String _name(String value, int max) {
  if (value.isEmpty ||
      value.length > max * 2 ||
      value.trim() != value ||
      value.runes.length > max ||
      !isWellFormedUnicode(value) ||
      _forbidden.hasMatch(value))
    throw _invalid;
  return value.toLowerCase();
}

Map<String, T> _index<T>(
  Iterable<T> rows,
  int max,
  String Function(T) key, {
  bool ordered = false,
}) {
  final result = SplayTreeMap<String, T>();
  for (final row in rows) {
    if (result.length >= max) throw _limit;
    final id = key(row);
    if (!isCanonicalUuid(id) ||
        result.containsKey(id) ||
        (ordered && result.isNotEmpty && id.compareTo(result.lastKey()!) < 0))
      throw _invalid;
    result[id] = row;
  }
  return Map.unmodifiable(result);
}

List<Object?> _rows(Object? raw, int max) {
  if (raw is! List<Object?>) throw _invalid;
  if (raw.length > max) throw _limit;
  return raw;
}

CatalogGroup _readGroup(Object? row) {
  if (row is! Map<String, Object?> || row.length != 5) throw _invalid;
  if (row case {
    'id': String id,
    'name': String name,
    'parentId': String? parent,
    'username': String? user,
    'port': int? port,
  }) {
    return CatalogGroup(
      id: id,
      name: name,
      parentId: parent,
      username: user,
      port: port,
    );
  }
  throw _invalid;
}

CatalogTag _readTag(Object? row) {
  if (row is! Map<String, Object?> || row.length != 2) throw _invalid;
  if (row case {'id': String id, 'name': String name}) {
    return CatalogTag(id: id, name: name);
  }
  throw _invalid;
}

CatalogMember _readMember(Object? row, List<String> groups, List<String> tags) {
  if (row case [String profile, int? group, List<Object?> indices]) {
    if (group != null && (group < 0 || group >= groups.length)) throw _invalid;
    if (indices.length > ServerCatalog.maxMemberTags) throw _limit;
    final ids = <String>{};
    var previous = -1;
    for (final index in indices) {
      if (index is! int || index <= previous || index >= tags.length)
        throw _invalid;
      ids.add(tags[index]);
      previous = index;
    }
    return CatalogMember(
      profileId: profile,
      groupId: group == null ? null : groups[group],
      tagIds: ids,
    );
  }
  throw _invalid;
}
