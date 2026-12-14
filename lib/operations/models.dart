import 'dart:collection';

import '../domain/actor.dart';

/// Always derive the principal from the authenticated pipe, never tool input.
typedef GrantKey = (String, int);
GrantKey grantOf(McpActor actor) => (actor.clientId, actor.grantVersion);

enum McpRejection {
  capacity('MCP_SESSION_LIMIT'),
  authentication('AUTH_REQUIRED');

  const McpRejection(this.code);
  final String code;
}

final class McpDiagnostics {
  final _rings = <GrantKey, Queue<Map<String, String>>>{};
  final _rejections = <String, int>{};
  Map<String, int> get rejections => Map.unmodifiable(_rejections);
  void reject(McpRejection rejection, [int count = 1]) {
    final code = rejection.code;
    _rejections[code] = ((_rejections[code] ?? 0) + count).clamp(
      0,
      9007199254740991,
    );
  }

  void forget(String clientId) =>
      _rings.removeWhere((key, _) => key.$1 == clientId);
  void record(GrantKey key, int now, McpFault fault) {
    final ring = _rings[key] ??= Queue();
    if (ring.length >= 100) ring.removeLast();
    ring.addFirst(
      Map.unmodifiable({
        'at': DateTime.fromMillisecondsSinceEpoch(
          now,
          isUtc: true,
        ).toIso8601String(),
        'code': fault.code,
        'stage': fault.stage,
        'reason': fault.reason,
      }),
    );
  }

  List<Map<String, String>> recent(GrantKey key, int limit) =>
      _rings[key]?.take(limit).toList(growable: false) ?? const [];
}

final class McpFault {
  const McpFault(this.code, this.stage, {bool known = true})
    : reason = known ? code : 'UNKNOWN';
  final String code, stage, reason;
  static bool readOnly(String name) =>
      name.startsWith('system.') ||
      const {
        'events.wait',
        'metrics.current',
        'files.read',
        'services.list',
        'logs.read',
        'fleet.snapshot',
        'updates.history',
        'commands.get',
        'commands.list',
        'commands.output',
        'commands.wait',
        'profiles.list',
        'profiles.get',
        'connections.get',
        'trust.get',
        'console.read',
        'console.profiles',
        'console.list',
        'console.capacity',
        'software.list',
        'software.get',
        'software.history.list',
        'software.updates.check',
      }.contains(name);

  static McpFault classify(String name, String code) {
    final stage = switch (code) {
      'AUTH_REQUIRED' ||
      'ACCESS_REVOKED' ||
      'GRANT_EXPIRED' ||
      'AUTH_FAILED' ||
      'PASSPHRASE_INVALID' ||
      'PASSPHRASE_REQUIRED' => 'auth',
      'SSH_EXEC_SEND_FAILED' || 'SSH_EXEC_REJECTED' => 'send',
      'SSH_CHANNEL_OPEN_FAILED' ||
      'SSH_LOCAL_CAPACITY' ||
      'SSH_CHANNEL_LIMIT' ||
      'SSH_CHANNEL_OPEN_TIMEOUT' => 'open_channel',
      'CONSOLE_CLEANUP_PENDING' || 'CLEANUP_REQUIRED' => 'cleanup',
      'TERMINAL_PARSE_ERROR' => 'parse',
      'OUTPUT_BUFFER_FULL' ||
      'OUTPUT_EXPIRED' ||
      'HISTORY_GAP' ||
      'INVALID_CURSOR' => 'read',
      'NOT_FOUND' || 'REVISION_CONFLICT' || 'INVALID_ARGUMENT'
          when name.startsWith('files.') =>
        readOnly(name) ? 'read' : 'run',
      'PERMISSION_DENIED' ||
      'UNSUPPORTED' ||
      'FILE_TOO_LARGE' ||
      'SFTP_FAILED' ||
      'INVALID_RESPONSE' => readOnly(name) ? 'read' : 'run',
      'COMMAND_RESULT_UNKNOWN' || 'NON_ZERO_EXIT' => 'run',
      'STORAGE_UNAVAILABLE' || 'PROTECTION_UNAVAILABLE' => 'persist',
      'NOT_CONNECTED' || 'HOST_KEY_CHANGED' || 'TRUST_REQUIRED' => 'connect',
      'NETWORK_ERROR' || 'TIMEOUT' =>
        name == 'console.write'
            ? 'send'
            : name.startsWith('connections.')
            ? 'connect'
            : readOnly(name)
            ? 'read'
            : 'run',
      _ => 'admission',
    };
    return McpFault(
      code,
      stage,
      known: !const {
        'SSH_CHANNEL_OPEN_FAILED',
        'NETWORK_ERROR',
        'TIMEOUT',
      }.contains(code),
    );
  }

  static Map<String, Object?> enrich(String name, Map<String, Object?> error) {
    final fault = classify(name, error['code'] as String);
    final read = readOnly(name);
    final retry =
        read &&
        fault.code == 'RESOURCE_EXHAUSTED' &&
        error['retryable'] == true;
    return {
      ...error,
      if (fault.code.startsWith('CONSOLE_OWNED_BY_') ||
          fault.code == 'CONSOLE_CLEANUP_PENDING')
        'messageKey': fault.code,
      'stage': fault.stage,
      'reason': fault.reason,
      'retryable': retry,
      if (retry) 'retryAfterMs': 5000,
      'suggestedAction': retry
          ? 'wait'
          : read
          ? 'inspect'
          : 'reconcile',
    };
  }
}

typedef SessionCounts = ({int active, int own});

abstract interface class McpSessionStats {
  SessionCounts countSessions(GrantKey? key);
}
