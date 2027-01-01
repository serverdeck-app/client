import 'dart:convert';

import '../domain/actor.dart';
import '../software/software_models.dart';
import '../storage/records.dart';
import 'change_feed.dart';
import '../domain/models.dart';
import '../runtime/owned_work.dart';
import 'models.dart';
import 'operation_owner.dart';
import 'operation_store.dart';
part 'fleet_snapshot.dart';

typedef _Child = ({String profileId, String? id, String? error});

/// Fleet admission has no transaction across hosts. Each target participates
/// in exactly the same durable key namespace as a single commands.execute.
final class FleetOwner {
  const FleetOwner(this.commands);
  final OperationOwner commands;

  Future<_Child> _admit(
    McpActor actor,
    String profileId,
    Map<String, dynamic> args,
  ) async {
    try {
      final id = await commands.execute(
        actor,
        profileId: profileId,
        command: args['command'] as String,
        timeoutMs: args['timeoutMs'] as int? ?? 60000,
        key: args['idempotencyKey'] as String,
        taskId: args['taskId'] as String?,
      );
      return (profileId: profileId, id: id, error: null);
    } on OperationException catch (e) {
      return (
        profileId: profileId,
        id: null,
        error: e.code == 'PROFILE_NOT_FOUND' ? 'NOT_FOUND' : e.code,
      );
    } on OperationFailure catch (e) {
      return (
        profileId: profileId,
        id: null,
        error: e.code == FailureCode.profileNotFound
            ? 'NOT_FOUND'
            : e.code.wire,
      );
    }
  }

  static Map<String, Object?> errorItem(
    String profileId,
    String code, {
    String tool = 'fleet.execute',
  }) => {
    'profileId': profileId,
    'error': McpFault.enrich(tool, {
      'code': code,
      'messageKey': code,
      'retryable': false,
    }),
  };

  Map<String, Object?> missingItem(
    McpActor actor,
    String profile,
    String key,
    String code,
  ) {
    // A changed target hides even a full row from ID-based reads. The
    // per-profile key still distinguishes that case from lost history.
    if (code == 'OPERATION_NOT_FOUND')
      code = commands.store.missingResult(grantOf(actor), profile, key);
    return errorItem(profile, code);
  }

  Future<Map<String, Object?>> execute(
    McpActor actor,
    Map<String, dynamic> args,
    WorkCancellation signal,
  ) async {
    final deadline =
        commands.now() + Duration(milliseconds: args['waitMs'] as int? ?? 0);
    final targets = (args['profileIds'] as List).cast<String>();
    final children = await Future.wait([
      for (final id in targets) _admit(actor, id, args),
    ]);
    final remaining = (deadline - commands.now()).inMilliseconds;
    if (remaining > 0) {
      await Future.wait(
        children.map((child) async {
          if (child.id == null) return;
          try {
            await commands.wait(
              actor,
              child.id!,
              remaining,
              signal,
              until: deadline,
            );
          } on OperationException {
            // Re-read each child below: its target may have disappeared while
            // another child was being admitted.
          }
        }),
      );
    }
    final items = <Map<String, Object?>>[];
    for (final child in children) {
      final profile = child.profileId, id = child.id;
      if (id == null) {
        commands.recordFault?.call(
          actor,
          McpFault.classify('fleet.execute', child.error!),
        );
        items.add(errorItem(profile, child.error!));
        continue;
      }
      try {
        final row = commands.read(actor, id);
        items.add({
          'profileId': profile,
          'operationId': id,
          'state': row.state,
        });
      } on OperationException catch (e) {
        items.add(
          missingItem(actor, profile, args['idempotencyKey'] as String, e.code),
        );
      }
    }
    return {'items': items};
  }
}
