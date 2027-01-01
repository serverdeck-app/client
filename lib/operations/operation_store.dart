import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../domain/models.dart';
import '../domain/mutation_receipts.dart';
import '../storage/domain_repository.dart';
import '../storage/records.dart';
import '../storage/workspace_store.dart' show newProtectedWorkspaceKey;
import 'models.dart';

final class OperationException implements Exception {
  const OperationException(this.code);
  final String code;
  @override
  String toString() => 'OperationException($code)';
}

typedef Reservation = ({OperationRecord record, bool created});
typedef ProtectedBytes = Future<Uint8List> Function(Uint8List, String);

/// One instance per open workspace. Cryptographic work is outside synchronous
/// transactions. Re-check the key identity and grant at the commit point.
final class OperationStore {
  OperationStore({
    required this.repository,
    required this.utcNow,
    required this.newId,
    required this.protect,
    required this.unprotect,
  });
  final DomainRepository repository;
  final int Function() utcNow;
  final String Function() newId;
  final ProtectedBytes protect, unprotect;
  static const retentionMs = 30 * 24 * 3600000;
  static const _unavailable = OperationException('STORAGE_UNAVAILABLE');
  String? _identity;
  List<int>? _protected;
  ReceiptSigner? _signer;
  Timer? _timer, _checkTimer;
  bool _closed = false;
  Future<void>? _opening;

  Future<T> _storage<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on OperationException {
      rethrow;
    } on OperationFailure {
      rethrow;
    } catch (_) {
      throw _unavailable;
    }
  }

  Future<Uint8List> _transform(
    ProtectedBytes action,
    List<int> bytes,
    String purpose,
  ) async {
    final input = Uint8List.fromList(bytes);
    Uint8List? output;
    try {
      output = await action(input, purpose);
      if (output.isEmpty || output.length > 2097152) throw _unavailable;
      return Uint8List.fromList(output);
    } catch (_) {
      throw _unavailable;
    } finally {
      input.fillRange(0, input.length, 0);
      output?.fillRange(0, output.length, 0);
    }
  }

  bool _ready = false;
  bool get ready {
    if (!_ready || _closed) return false;
    try {
      repository.read(_verify);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> initialize() {
    if (_closed) return Future.error(_unavailable);
    return _opening ??= _storage(_initialize).then<void>(
      (_) {
        _ready = true;
      },
      onError: (Object error, StackTrace stack) {
        _opening = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
  }

  Future<void> _initialize() async {
    if (_closed) throw _unavailable;
    var state = repository.read((r) => r.security);
    if (state.operationKeyId == null) {
      void ensureEmpty(DomainRead r) {
        final s = r.security;
        if (s.operationKeyId != null ||
            s.protectedOperationKey != null ||
            s.operationSequence != null ||
            s.checkSequence != null ||
            s.operationRotation != null ||
            s.checkRotation != null ||
            r.hasHistoryGuards ||
            r.checkCount() != 0 ||
            r.observationCount() != 0 ||
            r.operationCount() != 0)
          throw _unavailable;
      }

      repository.read(ensureEmpty);
      final id = newId();
      final cipher = await newProtectedWorkspaceKey(
        (bytes) => _transform(protect, bytes, 'serverdeck/012/key/$id'),
      );
      state = await repository.write((r) {
        if (_closed) throw _unavailable;
        ensureEmpty(r);
        final current = r.security
          ..operationKeyId = id
          ..protectedOperationKey = cipher.toList()
          ..operationSequence = 0;
        r.putSecurity(current);
        return current;
      });
    }
    final cipher = state.protectedOperationKey, id = state.operationKeyId;
    if (cipher == null ||
        cipher.isEmpty ||
        cipher.length > 2097152 ||
        id == null ||
        !isCanonicalUuid(id) ||
        state.operationSequence == null)
      throw _unavailable;
    final key = await _transform(unprotect, cipher, 'serverdeck/012/key/$id');
    try {
      if (_closed || key.length != 32) throw _unavailable;
      _identity = id;
      _protected = cipher.toList();
      _signer = ReceiptSigner(key);
    } finally {
      key.fillRange(0, key.length, 0);
    }
    try {
      await repository.write((r) {
        _verify(r);
        final now = utcNow();
        r.pruneHistoryGuards(now - retentionMs);
        r.pruneOperations(now - retentionMs);
        r.pruneChecks(now - retentionMs);
        r.sweepChecks(now);
        for (final op in r.operations(activeOnly: true)) {
          final queued = op.state == 'queued';
          if (!queued && op.state != 'running') throw _unavailable;
          op
            ..state = queued ? 'cancelled' : 'unknown'
            ..reason = queued ? 'CANCELLED' : 'COMMAND_RESULT_UNKNOWN'
            ..endedAt = now
            ..durationMs = max(0, now - op.createdAt)
            ..truncated = true;
          r.putOperation(op);
        }
      });
      if (_closed) throw _unavailable;
      _checkTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => sweepChecks().ignore(),
      );
      _timer = Timer.periodic(
        const Duration(hours: 1),
        (_) => prune().ignore(),
      );
    } catch (_) {
      _signer?.dispose();
      _signer = null;
      rethrow;
    }
  }

  SecurityState _verify(DomainRead r) {
    final s = r.security;
    final actual = s.protectedOperationKey;
    if (_closed ||
        _signer == null ||
        s.operationKeyId != _identity ||
        actual == null ||
        actual.length != _protected!.length ||
        s.operationSequence == null ||
        s.operationSequence! < 0)
      throw _unavailable;
    for (var i = 0; i < actual.length; i++) {
      if (actual[i] != _protected![i]) throw _unavailable;
    }
    return s;
  }

  Future<void> sweepChecks() => _storage(
    () => repository.write((r) {
      _verify(r);
      r.sweepChecks(utcNow());
    }),
  );

  Future<int> prune() => _storage(
    () => repository.write((r) {
      _verify(r);
      final through = utcNow() - retentionMs;
      r.pruneHistoryGuards(through);
      r.pruneChecks(through);
      return r.pruneOperations(through);
    }),
  );

  String digest(String domain, Map<String, Object?> value) {
    final signer = _signer;
    if (signer == null || _closed) throw _unavailable;
    return base64Url.encode(signer.sign('serverdeck/012/$domain', value));
  }

  String _index(GrantKey grant, String key) => digest('index', {
    'clientId': grant.$1,
    'grantVersion': grant.$2,
    'key': key,
  });

  OperationRecord? _live(OperationRecord? record) {
    if (record?.endedAt != null && record!.endedAt! <= utcNow() - retentionMs)
      return null;
    return record;
  }

  OperationRecord? get(String id) => repository.read((r) {
    _verify(r);
    return _live(r.operation(id));
  });

  OperationRecord? _byKey(
    DomainRead r,
    String profileId,
    String index,
    int through, {
    String? fingerprint,
  }) {
    final record = r.operationByKey(profileId, index);
    if (record?.endedAt != null && record!.endedAt! <= through) return null;
    final guard = record == null
        ? r.historyGuard(operationGuardKey(profileId, index))
        : null;
    if (record == null && (guard == null || guard.endedAt <= through))
      return null;
    if (record?.targetChanged == true || guard?.targetChanged == true)
      throw const OperationException('TARGET_CHANGED');
    if (fingerprint != null &&
        (record?.fingerprint ?? guard?.fingerprint) != fingerprint)
      throw const OperationException('IDEMPOTENCY_CONFLICT');
    if (record == null) throw const OperationException('HISTORY_GAP');
    return record;
  }

  OperationRecord? lookup(GrantKey grant, String profileId, String key) =>
      repository.read((r) {
        _verify(r);
        return _byKey(r, profileId, _index(grant, key), utcNow() - retentionMs);
      });

  // An ID can disappear between admission and the last response guard.
  // Reconcile by the original scoped key, never by submitting it again.
  String missingResult(GrantKey grant, String profileId, String key) {
    try {
      lookup(grant, profileId, key);
      return 'OPERATION_NOT_FOUND';
    } on OperationException catch (error) {
      return error.code;
    }
  }

  int get operationRotation =>
      repository.read((r) => r.security.operationRotation ?? 0);
  int get checkRotation =>
      repository.read((r) => r.security.checkRotation ?? 0);

  Future<List<int>> protectFacts(String id, Map<String, Object?> facts) =>
      _storage(() async {
        final clear = utf8.encode(jsonEncode(facts));
        try {
          return await _transform(protect, clear, 'serverdeck/012/check/$id');
        } finally {
          clear.fillRange(0, clear.length, 0);
        }
      });
  Future<Map<String, dynamic>> readFacts(String id, List<int> bytes) =>
      _storage(() async {
        final clear = await _transform(
          unprotect,
          bytes,
          'serverdeck/012/check/$id',
        );
        try {
          return jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
        } finally {
          clear.fillRange(0, clear.length, 0);
        }
      });

  Future<({String key, String? taskId})> metadata(
    OperationRecord record,
  ) async {
    final clear = await _transform(
      unprotect,
      record.protectedMetadata,
      'serverdeck/012/operation/${record.operationId}',
    );
    try {
      final data = jsonDecode(utf8.decode(clear)) as Map;
      final key = data['key'] as String;
      if (_index((record.clientId, record.grantVersion), key) !=
          record.keyDigest)
        throw _unavailable;
      return (key: key, taskId: data['taskId'] as String?);
    } catch (_) {
      throw _unavailable;
    } finally {
      clear.fillRange(0, clear.length, 0);
    }
  }

  Future<Reservation> reserve({
    required GrantKey grant,
    required String profileId,
    required String kind,
    required Map<String, Object?> payload,
    required int timeoutMs,
    required void Function() authorize,
    required void Function() requireConnected,
    String? key,
    String? taskId,
    String? checkId,
    void Function(DomainTransaction, OperationRecord)? linkCheck,
  }) => _storage(() async {
    authorize();
    final id = newId(), actualKey = key ?? newId();
    final index = _index(grant, actualKey);
    final fingerprint = digest('payload', {
      'kind': kind,
      'profileId': profileId,
      'payload': payload,
      'checkId': checkId,
      'taskId': taskId,
      'timeoutMs': timeoutMs,
    });
    final clear = utf8.encode(jsonEncode({'key': actualKey, 'taskId': taskId}));
    late Uint8List cipher;
    try {
      cipher = await _transform(protect, clear, 'serverdeck/012/operation/$id');
    } finally {
      clear.fillRange(0, clear.length, 0);
    }
    return repository.write((r) {
      authorize();
      final security = _verify(r);
      final now = utcNow();
      final through = now - retentionMs;
      r.pruneHistoryGuards(through);
      r.pruneOperations(through);
      final prior = _byKey(
        r,
        profileId,
        index,
        through,
        fingerprint: fingerprint,
      );
      if (prior != null) return (record: prior, created: false);
      if (r.profile(profileId) == null)
        throw const OperationException('PROFILE_NOT_FOUND');
      requireConnected();
      final active = r.operations(activeOnly: true);
      if (active.length >= 32 ||
          active.where((op) => op.profileId == profileId).length >= 4 ||
          security.operationSequence! >= 9007199254740991)
        throw const OperationException('RESOURCE_EXHAUSTED');
      final record = OperationRecord()
        ..operationId = id
        ..profileId = profileId
        ..clientId = grant.$1
        ..grantVersion = grant.$2
        ..keyDigest = index
        ..fingerprint = fingerprint
        ..kind = kind
        ..checkId = checkId
        ..sequence = security.operationSequence! + 1
        ..createdAt = now
        ..protectedMetadata = cipher.toList();
      if (checkId != null) {
        if (linkCheck == null)
          throw const OperationException('REVISION_CONFLICT');
        linkCheck(r, record);
      }
      if (!r.makeOperationRoom(security))
        throw const OperationException('RESOURCE_EXHAUSTED');
      r.putSecurity(security..operationSequence = record.sequence);
      r.putOperation(record);
      return (record: record, created: true);
    });
  });

  Future<OperationRecord> _change(
    String id,
    void Function(OperationRecord, DomainTransaction) update, {
    void Function()? guard,
  }) => _storage(
    () => repository.write((r) {
      guard?.call();
      _verify(r);
      final op = _live(r.operation(id));
      if (op == null) throw const OperationException('OPERATION_NOT_FOUND');
      if (op.endedAt == null) {
        update(op, r);
        r.putOperation(op);
      }
      return op;
    }),
  );

  Future<OperationRecord> start(String id, void Function() guard) =>
      _change(id, (op, r) {
        if (op.targetChanged) throw const OperationException('TARGET_CHANGED');
        if (op.state != 'queued' || op.cancelRequested)
          throw const OperationException('CONFLICT');
        final active = r
            .operations(activeOnly: true)
            .where((v) => v.state == 'running');
        if (active.length >= 8 ||
            active.where((v) => v.profileId == op.profileId).length >= 2)
          throw const OperationException('RESOURCE_EXHAUSTED');
        op
          ..state = 'running'
          ..startedAt = utcNow();
      }, guard: guard);

  Future<OperationRecord> _settle(
    String id,
    void Function(OperationRecord) update, {
    void Function()? guard,
  }) => _storage(
    () => repository.settleOperation(id, (op) {
      guard?.call();
      repository.read(_verify);
      if (_live(op) == null)
        throw const OperationException('OPERATION_NOT_FOUND');
      if (op.endedAt == null) update(op);
    }),
  );

  Future<OperationRecord> cancel(
    String id,
    int durationMs, {
    required void Function() guard,
    bool timeout = false,
  }) => _settle(id, (op) {
    op.cancelRequested = true;
    if (timeout) op.reason = 'TIMEOUT';
    if (op.state == 'queued') {
      op
        ..state = 'cancelled'
        ..endedAt = utcNow()
        ..durationMs = durationMs;
    }
  }, guard: guard);

  Future<OperationRecord> finish(
    String id, {
    required String state,
    required int durationMs,
    int? exitCode,
    int? endedAt,
    String? reason,
    int? lastOutputAt,
    bool truncated = false,
    bool cancelRequested = false,
  }) => _settle(id, (op) {
    if (!const {
          'completed',
          'failed',
          'cancelled',
          'unknown',
        }.contains(state) ||
        op.state == 'queued' && !const {'failed', 'cancelled'}.contains(state))
      throw const OperationException('CONFLICT');
    op
      ..cancelRequested = op.cancelRequested || cancelRequested
      ..state = state
      ..reason = reason
      ..endedAt = endedAt ?? utcNow()
      ..durationMs = durationMs
      ..exitCode = exitCode
      ..lastOutputAt = lastOutputAt
      ..truncated = truncated;
  });

  void dispose() {
    _closed = true;
    _timer?.cancel();
    _checkTimer?.cancel();
    _signer?.dispose();
    _signer = null;
    _protected = null;
  }
}
