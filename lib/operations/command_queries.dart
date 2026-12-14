import '../domain/actor.dart';
import '../storage/records.dart';
import 'models.dart';
import 'operation_owner.dart';
import 'operation_store.dart';

String? _time(int? value) => value == null
    ? null
    : DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toIso8601String();

extension CommandQueries on OperationOwner {
  Map<String, Object?> _project(
    OperationRecord row,
    ({String key, String? taskId}) metadata, {
    bool page = false,
  }) {
    final id = row.operationId;
    final available = outputs.available(id);
    return {
      'operationId': id,
      'profileId': row.profileId,
      'checkId': row.checkId,
      'taskId': metadata.taskId,
      'idempotencyKey': metadata.key,
      'kind': row.kind,
      'state': row.state,
      'createdAt': _time(row.createdAt),
      'startedAt': _time(row.startedAt),
      'lastOutputAt': _time(row.lastOutputAt),
      'endedAt': _time(row.endedAt),
      'durationMs': row.durationMs,
      'exitCode': row.exitCode,
      'reason': row.reason,
      'cancelRequested': row.cancelRequested,
      'outputAvailable': available,
      if (page && available)
        ...outputs.page(id, (row.clientId, row.grantVersion)).toJson(),
      if (page && !available) ...{
        'stdout': '',
        'stderr': '',
        'nextCursor': null,
      },
      'truncated': row.truncated || page && !available,
    };
  }

  Future<Map<String, Object?>> describe(
    McpActor actor,
    String id, {
    bool firstPage = false,
    bool onTerminal = false,
  }) async {
    final metadata = await store.metadata(read(actor, id));
    final row = read(actor, id);
    return _project(
      row,
      metadata,
      page: firstPage || onTerminal && row.endedAt != null,
    );
  }

  Future<Map<String, Object?>> history(
    McpActor actor,
    Map<String, dynamic> args,
  ) async {
    final grant = grantOf(actor);
    final limit = args['limit'] as int? ?? 20;
    final selection = {
      'tool': 'commands.list',
      'profileId': args['profileId'],
      'taskId': args['taskId'],
      'state': args['state'],
    };
    final cursor = args['cursor'] as String?;
    final position = cursor == null
        ? null
        : outputs.cursors.decode(cursor, grant, selection);
    final upper =
        position?[0] as int? ??
        store.repository.read<int>((r) => r.security.operationSequence!);
    final rows =
        store.repository
            .read((r) => r.operations(profileId: args['profileId'] as String?))
            .where(
              (r) =>
                  !r.targetChanged &&
                  (r.clientId, r.grantVersion) == grant &&
                  r.sequence <= upper &&
                  (r.endedAt == null ||
                      r.endedAt! >
                          store.utcNow() - OperationStore.retentionMs) &&
                  (position == null ||
                      r.createdAt < (position[1] as int) ||
                      r.createdAt == position[1] &&
                          r.operationId.compareTo(position[2] as String) < 0),
            )
            .toList()
          ..sort(
            (a, b) => a.createdAt != b.createdAt
                ? b.createdAt.compareTo(a.createdAt)
                : b.operationId.compareTo(a.operationId),
          );
    final items = <Map<String, Object?>>[];
    OperationRecord? last;
    String? next;
    for (final r in rows) {
      final row = read(actor, r.operationId);
      if (args['state'] != null && args['state'] != row.state) continue;
      final metadata = await store.metadata(row);
      if (args['taskId'] != null && args['taskId'] != metadata.taskId) continue;
      if (items.length == limit) {
        next = outputs.cursors.encode(grant, selection, [
          upper,
          last!.createdAt,
          last.operationId,
        ]);
        break;
      }
      last = row;
      items.add(_project(row, metadata));
    }
    // A target or grant can change while decrypting another item.
    for (final item in items) {
      read(actor, item['operationId'] as String);
    }
    return {'items': items, 'nextCursor': next};
  }
}
