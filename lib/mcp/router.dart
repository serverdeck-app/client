import 'dart:convert';
import 'dart:typed_data';

import '../console/console_models.dart';
import '../console/console_operations.dart';

import '../domain/actor.dart';
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../operations/models.dart';
import '../operations/admin_tools.dart';
import '../operations/fleet_owner.dart';
import '../operations/operation_owner.dart';
import '../operations/command_queries.dart';
import '../operations/operation_store.dart';
import '../runtime/owned_work.dart';
import '../software/software_models.dart';
import '../software/software_owner.dart';
import 'grant_owner.dart';
import 'catalog_tools.dart';
import 'sftp_tools.dart';

import 'tool_schemas.dart';

final class McpRouter {
  McpRouter({
    required this.operations,
    required this.grants,
    required this.schemas,
    required this.release,
    this.consoles,
    this.software,
    this.storageReady,
    this.commands,
    this.admin,
    this.catalogTools,
    this.sftpTools,
  });
  final AppOperations operations;
  final GrantOwner grants;
  final ToolSchemas schemas;
  final String release;
  final ConsoleOperations? consoles;
  final SoftwareOwner? software;
  final OperationOwner? commands;
  final AdminTools? admin;
  final CatalogTools Function(McpActor)? catalogTools;
  final SftpTools Function(McpActor)? sftpTools;
  final bool Function()? storageReady;
  McpSession session(McpActor actor) => McpSession._(this, actor);
}

/// Per-frame, never serialized. A prepared answer can outlive a change of
/// SSH target while the asynchronous grant clock guard is committing.
final class McpResponseScope {
  final _operations = <String>{};
  int? _fleetPosition;
  String? _tool, _key, _profile;
  int? _historyPosition;
  bool Function()? _stageRetained;
  bool _keyFailure = false;
  void Function()? _adminGuard;
  void _capture(
    String name,
    Map<String, dynamic> args,
    Map<String, Object?> response,
  ) {
    if (!name.startsWith('commands.') &&
        !name.startsWith('updates.') &&
        name != 'fleet.execute' &&
        name != 'files.write' &&
        name != 'services.restart')
      return;
    if (response['ok'] != true) {
      final error = response['error'] as Map?;
      if (args['idempotencyKey'] == null ||
          args['profileId'] == null ||
          !_needsTargetCheck(error?['code']))
        return;
      _keyFailure = true;
    }
    _tool = name;
    _key = args['idempotencyKey'] as String?;
    _profile = args['profileId'] as String?;
    if (_keyFailure || name == 'fleet.execute' || name.startsWith('updates.'))
      return;
    final value = response['value'] as Map;
    if (name == 'commands.list') {
      for (final item in value['items'] as List) {
        _operations.add((item as Map)['operationId'] as String);
      }
    } else {
      _operations.add(
        (name == 'commands.output' ? args['operationId'] : value['operationId'])
            as String,
      );
    }
  }

  static bool _needsTargetCheck(Object? code) =>
      code == 'HISTORY_GAP' || code == 'IDEMPOTENCY_CONFLICT';
}

final class _Request {
  final signal = WorkCancellation();
  bool get cancelled => signal.isCancelled;
}

final class McpSession {
  McpSession._(this.router, this.actor)
    : _consoleBinding = ConsoleMcpBinding(actor);
  final McpRouter router;
  final McpActor actor;
  final _seen = <Object>{}, _active = <Object, _Request>{};
  int _phase = 0;
  final ConsoleMcpBinding _consoleBinding;
  CatalogTools? _catalog;
  SftpTools? _sftp;
  bool _closed = false;
  bool get closed => _closed;
  set closed(bool value) {
    if (!value || _closed) return;
    _closed = true;
    for (final request in _active.values) {
      request.signal.cancel();
    }
    _catalog?.close();
    _sftp?.close();
    _consoleBinding.close();
    router.consoles?.disconnectBinding(_consoleBinding);
  }

  Object? _id(Object? value) {
    if (value is String && value.length <= 128) return ('s', value);
    if (value is num &&
        value.isFinite &&
        value.abs() <= 9007199254740991 &&
        value == value.truncateToDouble())
      return ('n', value.toInt());
    return null;
  }

  Map<String, Object?> _error(Object? id, int code, String message) => {
    'jsonrpc': '2.0',
    if (id != null) 'id': id,
    'error': {'code': code, 'message': message},
  };
  Map<String, Object?> _result(Object id, Object value) => {
    'jsonrpc': '2.0',
    'id': id,
    'result': value,
  };
  Map<String, Object?> _toolError(Object id, String tool, String code) {
    final envelope = {
      'ok': false,
      'error': McpFault.enrich(tool, {
        'code': code,
        'messageKey': code,
        'retryable': false,
      }),
    };
    return _result(id, {
      'isError': true,
      'structuredContent': envelope,
      'content': [
        {'type': 'text', 'text': jsonEncode(envelope)},
      ],
    });
  }

  Map<String, Object?> checkResponse(
    McpResponseScope scope,
    Map<String, Object?> result,
  ) {
    if (!result.containsKey('result')) return result;
    try {
      scope._adminGuard?.call();
      if (scope._fleetPosition != null &&
          scope._fleetPosition != router.commands!.feed.position) {
        return _toolError(
          result['id'] as Object,
          'fleet.snapshot',
          'HISTORY_GAP',
        );
      }
      final tool = scope._tool;
      if (tool == 'updates.report' || tool == 'updates.history') {
        router.commands!.checks!.guard(actor, scope._profile!);
        if (scope._stageRetained?.call() != true)
          return _toolError(
            result['id'] as Object,
            tool!,
            tool == 'updates.report' ? 'REVISION_CONFLICT' : 'HISTORY_GAP',
          );
      }
      if (scope._keyFailure) {
        final owner = router.commands!;
        owner.checkReader(actor);
        if (owner.store.missingResult(
              grantOf(actor),
              scope._profile!,
              scope._key!,
            ) ==
            'TARGET_CHANGED')
          return _toolError(result['id'] as Object, tool!, 'TARGET_CHANGED');
      }
      if (tool == 'commands.list') {
        final owner = router.commands!;
        owner.checkReader(actor);
        if (scope._historyPosition != owner.store.operationRotation)
          return _toolError(
            result['id'] as Object,
            'commands.list',
            'HISTORY_GAP',
          );
      }
      if (tool == 'fleet.execute') {
        final owner = router.commands!;
        owner.checkReader(actor);
        // Redact only the changed target in both representations. The
        // caller can still recover every other admitted child.
        final payload = result['result'] as Map;
        final envelope = payload['structuredContent'] as Map;
        if (envelope['ok'] == true) {
          final items = (envelope['value'] as Map)['items'] as List;
          var changed = false;
          for (var i = 0; i < items.length; i++) {
            final item = items[i] as Map;
            final id = item['operationId'] as String?;
            final profile = item['profileId'] as String;
            if (id == null) {
              // An earlier guard may have redacted this child already.
              final error = item['error'] as Map?;
              if (McpResponseScope._needsTargetCheck(error?['code']) &&
                  owner.store.missingResult(
                        grantOf(actor),
                        profile,
                        scope._key!,
                      ) ==
                      'TARGET_CHANGED') {
                items[i] = FleetOwner.errorItem(profile, 'TARGET_CHANGED');
                changed = true;
              }
              continue;
            }
            try {
              owner.read(actor, id);
            } on OperationException catch (e) {
              items[i] = FleetOwner(owner)
                  .missingItem(actor, profile, scope._key!, e.code);
              changed = true;
            }
          }
          if (changed)
            (payload['content'] as List).first['text'] = jsonEncode(envelope);
        }
      }
      for (final id in scope._operations) {
        final owner = router.commands!;
        try {
          owner.read(actor, id);
        } on OperationException catch (e) {
          if (e.code != 'OPERATION_NOT_FOUND') rethrow;
          if (scope._key != null) {
            final code = owner.store.missingResult(
              grantOf(actor),
              scope._profile!,
              scope._key!,
            );
            return _toolError(result['id'] as Object, tool!, code);
          }
          if (owner.store.get(id) != null) rethrow;
          if (tool == 'commands.list')
            return _toolError(
              result['id'] as Object,
              'commands.list',
              'HISTORY_GAP',
            );
          return _toolError(result['id'] as Object, tool!, e.code);
        }
      }
      return result;
    } catch (_) {
      return _error(result['id'], -32001, 'ACCESS_DENIED');
    }
  }

  Future<Map<String, Object?>?> handle(
    Map<String, dynamic> frame, {
    McpResponseScope? responseScope,
  }) async {
    final scope = responseScope ?? McpResponseScope();
    if (closed) return null;
    if (frame['jsonrpc'] != '2.0' ||
        frame['method'] is! String ||
        frame.keys.any(
          (k) => !['jsonrpc', 'id', 'method', 'params'].contains(k),
        ) ||
        (frame.containsKey('params') &&
            frame['params'] is! Map<String, dynamic>))
      return _error(null, -32600, 'INVALID_REQUEST');
    final method = frame['method'] as String,
        params = Map<String, dynamic>.of(
          (frame['params'] as Map<String, dynamic>?) ?? {},
        );
    if (!frame.containsKey('id')) {
      if (method == 'notifications/initialized' && _phase == 1) _phase = 2;
      if (method == 'notifications/cancelled') {
        final key = _id(params['requestId']);
        if (key != null) _active[key]?.signal.cancel();
      }
      return null;
    }
    final key = _id(frame['id']);
    if (key == null) return _error(null, -32600, 'INVALID_REQUEST');
    final id = frame['id'] as Object;
    if (!_seen.add(key)) return _error(id, -32600, 'INVALID_REQUEST');
    if (_seen.length > 10000) {
      closed = true;
      return _error(id, -32000, 'SESSION_LIMIT');
    }
    final request = _Request();
    _active[key] = request;
    final scoped = actor.cancellable(() => request.cancelled);
    try {
      await router.grants.authorize(scoped, AuthorizationPoint.admission);
      if (params.containsKey('_meta')) {
        final metadata = params.remove('_meta');
        if (metadata is! Map<String, dynamic>)
          return _error(id, -32602, 'INVALID_PARAMS');
        if (metadata.containsKey('progressToken')) {
          final token = metadata['progressToken'];
          if (token is! String &&
              !(token is num &&
                  token.isFinite &&
                  token >= -9007199254740991 &&
                  token <= 9007199254740991 &&
                  token == token.truncateToDouble()))
            return _error(id, -32602, 'INVALID_PARAMS');
        }
      }
      Object result;
      if (method == 'initialize') {
        if (_phase != 0 ||
            params['protocolVersion'] is! String ||
            params['capabilities'] is! Map ||
            params['clientInfo'] is! Map)
          return _error(id, -32602, 'INVALID_PARAMS');
        _phase = 1;
        result = {
          'protocolVersion': '2025-11-25',
          'serverInfo': {'name': 'ServerDeck', 'version': router.release},
          '_meta': {
            'serverdeck/contractVersion': router.schemas.contractVersion,
          },
          'capabilities': {
            'tools': {'listChanged': false},
          },
        };
      } else {
        if (_phase != 2) return _error(id, -32002, 'NOT_INITIALIZED');
        switch (method) {
          case 'ping':
            if (params.isNotEmpty) return _error(id, -32602, 'INVALID_PARAMS');
            result = <String, Object>{};
          case 'tools/list':
            if (params.keys.any((key) => key != 'cursor') ||
                (params.containsKey('cursor') && params['cursor'] is! String))
              return _error(id, -32602, 'INVALID_PARAMS cursor');
            result = _toolPage(id, params['cursor'] as String?);
          case 'tools/call':
            if (params.keys.any((k) => !['name', 'arguments'].contains(k)) ||
                params['name'] is! String ||
                params['arguments'] is! Map<String, dynamic>)
              return _error(id, -32602, 'INVALID_PARAMS');
            final name = params['name'] as String;
            if (!ToolSchemas.names.contains(name))
              return _error(id, -32602, 'UNKNOWN_TOOL');
            final arguments = router.schemas.arguments(
              name,
              params['arguments'] as Map<String, dynamic>,
            );
            var value = await _dispatch(
              scoped,
              name,
              arguments,
              request.signal,
              scope,
            );
            if (utf8.encode(jsonEncode(value)).length > 1024 * 1024)
              value = {
                'ok': false,
                'error': const OperationFailure(FailureCode.resourceExhausted)
                    .toJson(),
              };
            if (value['ok'] != true) value = _failure(name, value);
            router.schemas.output(name, value);
            if (value['ok'] == true &&
                (name == 'fleet.snapshot' || name == 'events.wait'))
              scope._fleetPosition = router.commands!.feed.position;
            scope._capture(name, arguments, value);
            result = {
              'content': [
                {'type': 'text', 'text': jsonEncode(value)},
              ],
              'structuredContent': value,
              'isError': value['ok'] != true,
            };
            if (utf8.encode(jsonEncode(_result(id, result))).length >
                1024 * 1024) {
              value = {
                'ok': false,
                'error': const OperationFailure(FailureCode.resourceExhausted)
                    .toJson(),
              };
              value = _failure(name, value);
              router.schemas.output(name, value);
              result = {
                'content': [
                  {'type': 'text', 'text': jsonEncode(value)},
                ],
                'structuredContent': value,
                'isError': true,
              };
            }
          default:
            return _error(id, -32601, 'METHOD_NOT_FOUND');
        }
      }
      if (request.cancelled) return _error(id, -32800, 'REQUEST_CANCELLED');
      await router.grants.authorize(scoped, AuthorizationPoint.response);
      return checkResponse(scope, _result(id, result));
    } on SchemaFailure catch (e) {
      return _error(id, -32602, 'INVALID_PARAMS ${e.path}');
    } on WorkCancelled {
      return _error(id, -32800, 'REQUEST_CANCELLED');
    } on OperationFailure {
      return _error(
        id,
        request.cancelled ? -32800 : -32001,
        request.cancelled ? 'REQUEST_CANCELLED' : 'ACCESS_DENIED',
      );
    } catch (_) {
      return _error(id, -32603, 'INTERNAL_ERROR');
    } finally {
      _active.remove(key);
    }
  }

  AuthenticationInput _auth(Map<String, dynamic> a) {
    if (a['kind'] == 'password') return PasswordInput(a['password'] as String);
    final encoded = a['keyBase64'] as String;
    Uint8List bytes;
    try {
      bytes = base64.decode(encoded);
    } on FormatException {
      throw const SchemaFailure(r'$.authentication.keyBase64');
    }
    if (bytes.isEmpty ||
        bytes.length > 1024 * 1024 ||
        base64.encode(bytes) != encoded)
      throw const SchemaFailure(r'$.authentication.keyBase64');
    try {
      return PrivateKeyInput(bytes, passphrase: a['passphrase'] as String?);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  TrustDecision _decision(Map<String, dynamic> a) => TrustDecision(
    profileId: a['profileId'] as String,
    attemptId: a['attemptId'] as String,
    nonce: a['nonce'] as String,
    expectedProfileRevision: a['expectedProfileRevision'] as int,
    expectedTrustRevision: a['expectedTrustRevision'] as int,
    expectedObservationRevision: a['expectedObservationRevision'] as int,
    fingerprint: a['fingerprint'] as String,
    mutationId: a['mutationId'] as String,
    confirmed: a['confirmed'] as bool,
  );
  // Page tokens are opaque, stable for re-reads, and die with this session.
  final _toolOffsets = <String, int>{};
  final _toolTokens = <int, String>{};
  Map<String, Object?> _toolPage(Object id, String? cursor) {
    final start = cursor == null ? 0 : _toolOffsets[cursor];
    if (start == null) throw const SchemaFailure(r'$.cursor');
    final all = router.schemas.tools;
    final page = <Map<String, dynamic>>[];
    final result = <String, Object?>{'tools': page};
    var bytes = utf8.encode(jsonEncode(_result(id, result))).length;
    for (var i = start; i < all.length; i++) {
      final size =
          utf8.encode(jsonEncode(all[i])).length + (page.isEmpty ? 0 : 1);
      if (bytes + size + (i + 1 < all.length ? 80 : 0) > 1048576) {
        if (page.isEmpty) throw StateError('Tool schema exceeds page budget');
        final token = _toolTokens.putIfAbsent(
          i,
          () => '${router.schemas.contractVersion}.${router.grants.newId()}',
        );
        _toolOffsets[token] = i;
        result['nextCursor'] = token;
        break;
      }
      bytes += size;
      page.add(all[i]);
    }
    return result;
  }

  Map<String, Object?> _failure(String name, Map<String, Object?> value) {
    final details = McpFault.enrich(
      name,
      value['error'] as Map<String, Object?>,
    );
    router.grants.recordFault(
      actor,
      McpFault.classify(name, details['code'] as String),
    );
    return {'ok': false, 'error': details};
  }

  Map<String, Object?> _system(
    McpActor actor,
    String name,
    Map<String, dynamic> args,
  ) {
    final grants = router.grants;
    final key = grantOf(actor);
    final counts = grants.sessionCounts(key);
    final tools = [
      for (final entry in router.schemas.tools) entry['name'] as String,
    ];
    final settings = grants.repository.read((r) => r.settings);
    final value = switch (name) {
      'system.status' => {
        'version': router.release,
        'ownerEpoch': actor.ownerEpoch,
        'mcpEnabled': settings.mcpEnabled,
        'sshConnectedCount': grants.connections.connectedCount,
        'storageReady': router.storageReady?.call() ?? true,
        'activeOperations': router.commands?.activeCount ?? 0,
      },
      'system.sessions' => {
        'active': counts.active,
        'own': counts.own,
        'limit': 16,
        'available': 16 - counts.active,
        'idleTimeoutMs': 300000,
      },
      'system.diagnostics' => {
        'items': grants.diagnostics.recent(key, args['limit'] as int? ?? 20),
      },
      'system.capabilities' => {
        'contractVersion': router.schemas.contractVersion,
        'protocolVersion': '2025-11-25',
        'tools': tools,
        'limits': const {
          'maxJournalIdBytes': 4096,
          'maxJournalSourceCount': 16,
          'metricRetentionMs': 3600000,
          'maxChangeEvents': 4096,
          'maxChangeBytes': 16777216,
          'changeRetentionMs': 600000,
          'maxProfileIds': 32,
          'fleetWaitMs': 0,
          'maxCommandBytes': 32768,
          'minTimeoutMs': 100,
          'maxTimeoutMs': 3600000,
          'timeoutMs': 60000,
          'maxWaitMs': 25000,
          'waitMs': 15000,
          'maxOperations': 32,
          'maxProfileOperations': 4,
          'maxRunning': 8,
          'maxProfileRunning': 2,
          'maxBytes': 65536,
          'maxLines': 1000,
          'outputRetentionMs': 600000,
          'maxOutputStreamBytes': 262144,
          'maxOutputPoolBytes': 33554432,
          'maxOperationsHistory': 10000,
          'maxChecks': 10000,
          'checkRetentionMs': 2592000000,
          'checkTimeoutMs': 7200000,
          'fileReadTimeoutMs': 15000,
          'maxFileBytes': 65536,
          'maxPathBytes': 4096,
          'serviceReadTimeoutMs': 15000,
          'serviceOutputBytes': 1048576,
          'operationRetentionMs': 2592000000,
          'maxLimit': 100,
          'mcpSessions': 16,
          'mcpIdleTimeoutMs': 300000,
          'sshChannels': 10,
          'sshOpenTimeoutMs': 5000,
          'sshCloseTimeoutMs': 5000,
          'diagnostics': 100,
          'idleTimeoutMs': 300000,
          'minIdleTimeoutMs': 30000,
          'maxIdleTimeoutMs': 1800000,
          'maxResponseBytes': 1048576,
          'maxPipeBytes': 2097152,
        },
        'requirements': {
          for (final tool in tools)
            tool: [
              if (const {
                    'files.read',
                    'files.write',
                    'services.list',
                    'services.restart',
                    'fleet.execute',
                    'commands.execute',
                    'connections.connect',
                    'connections.provide_passphrase',
                    'console.open',
                    'console.capacity',
                    'console.write',
                  }.contains(tool) ||
                  tool.startsWith('sftp.'))
                'ssh',
              if (tool == 'commands.execute' ||
                  tool == 'fleet.execute' ||
                  tool.startsWith('services.'))
                'exec',
              if (tool.startsWith('services.')) 'systemd',
              if (tool.startsWith('files.') || tool.startsWith('sftp.')) 'sftp',
            ],
        },
      },
      _ => throw const SchemaFailure(r'$.name'),
    };
    return {
      'ok': true,
      'value': value,
      'meta': OperationMeta(
        dataRevision: settings.dataRevision,
        ownerEpoch: actor.ownerEpoch,
      ).toJson(),
    };
  }

  Future<Map<String, Object?>> _commandDispatch(
    McpActor actor,
    String name,
    Map<String, dynamic> a,
    WorkCancellation signal,
    McpResponseScope scope,
  ) async {
    try {
      final owner = router.commands;
      if (owner == null || !owner.store.ready)
        throw const OperationException('STORAGE_UNAVAILABLE');
      final profile = a['profileId'] as String?,
          key = a['idempotencyKey'] as String?;
      final wait = a['waitMs'] as int? ?? 15000;
      String? id = a['operationId'] as String?;
      final Map<String, Object?> value;
      switch (name) {
        case 'files.read':
          final admin = router.admin;
          if (admin == null) throw const OperationException('UNSUPPORTED');
          value = await admin.file(
            actor,
            a,
            signal,
            (guard) => scope._adminGuard = guard,
          );
        case 'files.write':
          id = await owner.writeFile(actor, profile!, a, key!);
          await owner.wait(actor, id, wait, signal);
          value = await owner.describe(actor, id);
        case 'services.list':
          final admin = router.admin;
          if (admin == null) throw const OperationException('UNSUPPORTED');
          value = await admin.services(
            actor,
            a,
            signal,
            (guard) => scope._adminGuard = guard,
          );
        case 'services.restart':
          id = await owner.restart(actor, profile!, a['unit'] as String, key!);
          await owner.wait(actor, id, wait, signal);
          value = await owner.describe(actor, id);
        case 'logs.read':
        case 'metrics.current':
          final admin = router.admin;
          if (admin == null) throw const OperationException('UNSUPPORTED');
          final guard = admin.fence(actor, profile!, a['sourceId'] as String?);
          value = await admin.read(actor, name, a, signal, guard);
          guard();
          scope._adminGuard = guard;
        case 'updates.report':
        case 'updates.history':
          final checks = owner.checks;
          if (checks == null)
            throw const OperationException('STORAGE_UNAVAILABLE');
          value = name == 'updates.report'
              ? await checks.report(
                  actor,
                  a,
                  retainStageCheck: (check) => scope._stageRetained = check,
                )
              : await checks.history(
                  actor,
                  a,
                  retainPageCheck: (check) => scope._stageRetained = check,
                );
        case 'fleet.snapshot':
        case 'events.wait':
          value = await FleetOwner(owner)
              .snapshot(actor, a, signal, wait: name == 'events.wait');
        case 'fleet.execute':
          value = await FleetOwner(owner).execute(actor, a, signal);
        case 'commands.execute':
          id = await owner.execute(
            actor,
            profileId: profile!,
            command: a['command'] as String,
            key: key,
            taskId: a['taskId'] as String?,
            checkId: a['checkId'] as String?,
            timeoutMs: a['timeoutMs'] as int? ?? 60000,
          );
          await owner.wait(actor, id, wait, signal);
          value = await owner.describe(actor, id, firstPage: true);
        case 'commands.get':
          id ??= owner.store
              .lookup(grantOf(actor), profile!, key!)
              ?.operationId;
          if (id == null) throw const OperationException('OPERATION_NOT_FOUND');
          value = await owner.describe(actor, id);
        case 'commands.wait':
          await owner.wait(actor, id!, wait, signal);
          value = await owner.describe(actor, id, onTerminal: true);
        case 'commands.output':
          value = owner
              .output(
                actor,
                id!,
                cursor: a['cursor'] as String?,
                maxBytes: a['maxBytes'] as int? ?? 16384,
                maxLines: a['maxLines'] as int? ?? 200,
                plain: a['plain'] as bool? ?? true,
              )
              .toJson();
        case 'commands.cancel':
          await owner.cancel(actor, id!);
          value = await owner.describe(actor, id);
        case 'commands.list':
          scope._historyPosition = owner.store.operationRotation;
          value = await owner.history(actor, a);
        default:
          throw const SchemaFailure(r'$.name');
      }
      return {
        'ok': true,
        'value': value,
        'meta': OperationMeta(
          dataRevision: owner.state.dataRevision,
          ownerEpoch: actor.ownerEpoch,
        ).toJson(),
      };
    } on OperationException catch (e) {
      var code = e.code;
      if (code == 'OPERATION_NOT_FOUND' &&
          a['idempotencyKey'] != null &&
          a['profileId'] != null) {
        code = router.commands!.store.missingResult(
          grantOf(actor),
          a['profileId'] as String,
          a['idempotencyKey'] as String,
        );
      }
      return {
        'ok': false,
        'error': {'code': code, 'messageKey': code, 'retryable': false},
      };
    } on OperationFailure catch (e) {
      return {'ok': false, 'error': e.toJson()};
    }
  }

  Future<Map<String, Object?>> _dispatch(
    McpActor actor,
    String name,
    Map<String, dynamic> a,
    WorkCancellation signal,
    McpResponseScope scope,
  ) async {
    if (name.startsWith('catalog.') || name.startsWith('sftp.')) {
      try {
        final tools = name.startsWith('catalog.')
            ? (_catalog ??= router.catalogTools?.call(this.actor))?.call
            : (_sftp ??= router.sftpTools?.call(this.actor))?.call;
        if (tools == null) throw const OperationException('UNSUPPORTED');
        final data = await tools.call(
          name,
          a,
          (guard) => scope._adminGuard = guard,
          signal,
        );
        return {
          'ok': true,
          'value': data,
          'meta': OperationMeta(
            ownerEpoch: actor.ownerEpoch,
            dataRevision: router.grants.repository.read(
              (r) => r.settings.dataRevision,
            ),
          ).toJson(),
        };
      } on OperationFailure catch (e) {
        return {'ok': false, 'error': e.toJson()};
      } on OperationException catch (e) {
        return {
          'ok': false,
          'error': {'code': e.code, 'messageKey': e.code, 'retryable': false},
        };
      }
    }
    if (name.startsWith('files.') ||
        name.startsWith('services.') ||
        name == 'logs.read' ||
        name == 'metrics.current' ||
        name.startsWith('updates.') ||
        name.startsWith('commands.') ||
        name.startsWith('fleet.') ||
        name == 'events.wait')
      return _commandDispatch(actor, name, a, signal, scope);
    final op = router.operations;
    final p = a['profileId'] as String?;
    if (name.startsWith('system.')) return _system(actor, name, a);
    if (name.startsWith('console.')) return _consoleDispatch(actor, name, a);
    if (name.startsWith('software.')) return _softwareDispatch(actor, name, a);
    switch (name) {
      case 'profiles.list':
        return (await op.listProfiles(
          actor,
          limit: a['limit'] as int? ?? 50,
          cursor: a['cursor'] as String?,
        )).toJson();
      case 'profiles.get':
        return (await op.getProfile(actor, p!)).toJson();
      case 'profiles.create':
        final data = a['profile'] as Map<String, dynamic>,
            auth = _auth(data['authentication'] as Map<String, dynamic>);
        try {
          return (await op.createProfile(
            actor,
            ProfileDraft(
              displayName: data['displayName'] as String,
              host: data['host'] as String,
              port: data['port'] as int?,
              username: data['username'] as String,
              authentication: auth,
            ),
            mutationId: a['mutationId'] as String,
          )).toJson();
        } finally {
          auth.dispose();
        }
      case 'profiles.update':
        final patch = a['patch'] as Map<String, dynamic>,
            auth = patch['authentication'] == null
                ? null
                : _auth(patch['authentication'] as Map<String, dynamic>);
        try {
          return (await op.updateProfile(
            actor,
            p!,
            ProfilePatch(
              displayName: patch['displayName'] as String?,
              host: patch['host'] as String?,
              port: patch['port'] as int?,
              username: patch['username'] as String?,
              authentication: auth,
            ),
            expectedRevision: a['expectedRevision'] as int,
            mutationId: a['mutationId'] as String,
          )).toJson();
        } finally {
          auth?.dispose();
        }
      case 'connections.connect':
        return (await op.connect(
          actor,
          p!,
          expectedRevision: a['expectedRevision'] as int,
        )).toJson();
      case 'connections.get':
        return (await op.getConnection(actor, p!)).toJson();
      case 'connections.provide_passphrase':
        return (await op.providePassphrase(
          actor,
          p!,
          attemptId: a['attemptId'] as String,
          nonce: a['nonce'] as String,
          passphrase: a['passphrase'] as String,
        )).toJson();
      case 'connections.cancel':
        return (await op.cancelConnection(
          actor,
          p!,
          attemptId: a['attemptId'] as String,
        )).toJson();
      case 'connections.disconnect':
        return (await op.disconnect(
          actor,
          p!,
          sessionId: a['sessionId'] as String,
        )).toJson();
      case 'trust.get':
        return (await op.getTrust(actor, p!)).toJson();
      case 'trust.accept':
        return (await op.acceptTrust(actor, _decision(a))).toJson();
      case 'trust.replace':
        return (await op.replaceTrust(
          actor,
          ReplacementDecision(
            profileId: p!,
            attemptId: a['attemptId'] as String,
            nonce: a['nonce'] as String,
            expectedProfileRevision: a['expectedProfileRevision'] as int,
            expectedTrustRevision: a['expectedTrustRevision'] as int,
            expectedObservationRevision:
                a['expectedObservationRevision'] as int,
            fingerprint: a['newFingerprint'] as String,
            oldFingerprint: a['oldFingerprint'] as String,
            newFingerprint: a['newFingerprint'] as String,
            mutationId: a['mutationId'] as String,
            confirmed: a['confirmed'] as bool,
          ),
        )).toJson();
      case 'trust.retain':
        return (await op.retainTrust(
          actor,
          RetentionDecision(
            profileId: p!,
            attemptId: a['attemptId'] as String,
            nonce: a['nonce'] as String,
            expectedProfileRevision: a['expectedProfileRevision'] as int,
            expectedTrustRevision: a['expectedTrustRevision'] as int,
            expectedObservationRevision:
                a['expectedObservationRevision'] as int,
            fingerprint: a['acceptedFingerprint'] as String,
            acceptedFingerprint: a['acceptedFingerprint'] as String,
            mutationId: a['mutationId'] as String,
            confirmed: a['confirmed'] as bool,
          ),
        )).toJson();
      default:
        throw const SchemaFailure(r'$.name');
    }
  }

  Future<Map<String, Object?>> _softwareDispatch(
    McpActor actor,
    String name,
    Map<String, dynamic> a,
  ) async {
    final owner = router.software;
    if (owner == null)
      return const OperationResult<SoftwareValue>.failure(
        OperationFailure(FailureCode.shuttingDown),
      ).toJson();
    final profile = a['profileId'] as String?;
    try {
      switch (name) {
        case 'software.list':
          return (await owner.list(
            actor,
            profile!,
            limit: a['limit'] as int? ?? 25,
            cursor: a['cursor'] as String?,
          )).toJson();
        case 'software.updates.check':
          return (await owner.prepareUpdateCheck(
            actor,
            profile!,
            kind: a['kind'] as String,
            softwareId: a['softwareId'] as String?,
          )).toJson();
        case 'software.get':
          return (await owner.get(actor, a['softwareId'] as String)).toJson();
        case 'software.save':
          final card = a['card'] as Map<String, dynamic>;
          return (await owner.save(
            actor,
            profile!,
            SoftwareCardInput(
              name: card['name'] as String,
              version: card['version'] as String?,
              service: card['service'] as String?,
              dataPaths: (card['dataPaths'] as List).cast<String>(),
              configPaths: (card['configPaths'] as List).cast<String>(),
              updateInstructions: card['updateInstructions'] as String?,
            ),
            softwareId: a['softwareId'] as String?,
            expectedRevision: a['expectedRevision'] as int?,
            mutationId: a['mutationId'] as String,
          )).toJson();
        case 'software.delete':
          return (await owner.delete(
            actor,
            profile!,
            a['softwareId'] as String,
            expectedRevision: a['expectedRevision'] as int,
            mutationId: a['mutationId'] as String,
          )).toJson();
        case 'software.history.list':
          return (await owner.history(
            actor,
            profile!,
            softwareId: a['softwareId'] as String?,
            limit: a['limit'] as int? ?? 25,
            cursor: a['cursor'] as String?,
          )).toJson();
        case 'software.history.add':
          return (await owner.addNote(
            actor,
            profile!,
            SoftwareNoteInput(
              action: a['action'] as String,
              summary: a['summary'] as String,
              outcome: a['outcome'] as String,
            ),
            softwareId: a['softwareId'] as String?,
            mutationId: a['mutationId'] as String,
          )).toJson();
        default:
          throw const SchemaFailure(r'$.name');
      }
    } on OperationFailure catch (error) {
      return OperationResult<MutationValue>.failure(error).toJson();
    }
  }

  Future<Map<String, Object?>> _consoleDispatch(
    McpActor actor,
    String name,
    Map<String, dynamic> a,
  ) async {
    final op = router.consoles;
    if (op == null)
      return const OperationResult<ConsoleValue>.failure(
        OperationFailure(FailureCode.consoleInactive),
      ).toJson();
    final caller = ConsoleCaller.mcp(actor, _consoleBinding);
    final profile = a['profileId'] as String?,
        session = a['sessionId'] as String?;
    final generation = a['generation'] as int?;
    final epoch = a['ownerEpoch'] as String?;
    final sequence = a['operationSequence'] as int?;
    final result = switch (name) {
      'console.profiles' => await op.consoleProfiles(caller),
      'console.list' => await op.listConsoles(caller, profile!),
      'console.capacity' => await op.consoleCapacity(caller, profile!),
      'console.heartbeat' => await op.heartbeat(
        caller,
        profile!,
        session!,
        generation: generation!,
        leaseToken: a['leaseToken'] as String,
        ownerEpoch: epoch!,
        operationSequence: sequence!,
      ),
      'console.cleanup' => await op.cleanup(
        caller,
        profile!,
        a['taskId'] as String,
        ownerEpoch: epoch!,
        operationSequence: sequence!,
      ),
      'console.open' => await op.openConsole(
        caller,
        profile!,
        shellProfileId: a['shellProfileId'] as String?,
        task: a['taskId'] == null
            ? null
            : ConsoleTask(
                a['taskId'] as String,
                reuse: a['reuse'] as bool? ?? true,
                autoClose: a['autoClose'] as bool? ?? true,
                idleTimeoutMs: a['idleTimeoutMs'] as int? ?? 300000,
              ),
        ownerEpoch: epoch,
        operationSequence: sequence,
      ),
      'console.read' => await op.readConsole(
        caller,
        profile!,
        session!,
        generation: generation!,
        cursor: a['cursor'] as String?,
        limit: a['limit'] as int? ?? 1000,
      ),
      'console.acquire' => await op.acquireConsole(
        caller,
        profile!,
        session!,
        generation: generation!,
        ownerEpoch: epoch,
        operationSequence: sequence,
      ),
      'console.release' => await op.releaseConsole(
        caller,
        profile!,
        session!,
        generation: generation!,
        leaseToken: a['leaseToken'] as String,
        ownerEpoch: epoch,
        operationSequence: sequence,
      ),
      'console.write' => await op.writeConsole(
        caller,
        profile!,
        session!,
        generation: generation!,
        leaseToken: a['leaseToken'] as String,
        text: a['text'] as String?,
        key: a['key'] as String?,
        confirmedMultiline: a['confirmedMultiline'] as bool? ?? false,
        ownerEpoch: epoch,
        operationSequence: sequence,
      ),
      'console.close' => await op.closeConsole(
        caller,
        profile!,
        session!,
        generation: generation!,
        leaseToken: a['leaseToken'] as String?,
        confirmed: a['confirmed'] as bool? ?? false,
        ownerEpoch: epoch,
        operationSequence: sequence,
      ),
      _ => throw const SchemaFailure(r'$.name'),
    };
    return result.toJson();
  }
}
