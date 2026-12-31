import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../domain/models.dart';
import '../storage/records.dart';
import 'sync_crypto.dart';
import 'sync_models.dart';
import 'sync_repository.dart';
import 'sync_secret_box.dart';
import 'sync_transport.dart';
import 'sync_wire.dart';
import 'sync_recovery_code.dart';
import 'sync_key_transfer.dart';
export 'sync_recovery_code.dart' show SyncRecoveryCodec;

const _invalidRecovery = OperationFailure(FailureCode.invalidArgument);

final class SyncQrImportCapture {
  SyncQrImportCapture._(this.generation, this.context);
  final int generation;
  final SyncVaultContext context;
  SyncIdentity get identity => context.fence.identity;
}

enum SyncVaultPhase { unavailable, checking, locked, unlocking, ready, error }

final class SyncVaultView {
  const SyncVaultView(this.phase, {this.revision, this.errorCode});
  final SyncVaultPhase phase;
  final int? revision;
  final String? errorCode;
}

final class SyncVaultContext {
  const SyncVaultContext(this.fence, this.epoch);
  final SyncFence fence;
  final int epoch;
}

/// Native root authority only; implementations fence before and after network.
abstract interface class SyncVaultAccess {
  Future<SyncVaultContext> vaultContext();
  void guardVaultContext(SyncVaultContext context);
  bool isVaultContextCurrent(SyncVaultContext context);
  Future<SyncHead> readVaultHead(
    SyncVaultContext context,
    SyncCancellation cancel,
  );
  Future<Uint8List> readVaultRoot(
    SyncVaultContext context,
    SyncManifest manifest,
    SyncCancellation cancel,
  );
}

/// Key readiness is separate from publication consent and candidate application.
final class SyncVaultOwner {
  SyncVaultOwner({
    required this.repository,
    required this.box,
    required this.access,
    Uint8List Function(int)? randomBytes,
  }) : _random = randomBytes ?? _secure;
  final SyncRepository repository;
  final SyncSecretBox box;
  final SyncVaultAccess access;
  final Uint8List Function(int) _random;
  final _changes = StreamController<SyncVaultView>.broadcast();
  SyncVaultView _view = const SyncVaultView(SyncVaultPhase.unavailable);
  SyncVaultView get view => _view;
  Stream<SyncVaultView> get changes => _changes.stream;
  SyncCrypto? _crypto;
  SyncVaultContext? _context;
  SyncHead? _head;
  SyncCancellation _cancel = SyncCancellation();
  int _generation = 0;

  /// Root scheduling metadata only; never a key, grant or public wire projection.
  int get actionGeneration => _generation;
  bool _disposed = false;

  static Uint8List _secure(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List.generate(length, (_) => random.nextInt(256)),
    );
  }

  void _emit(SyncVaultPhase phase, {String? error}) {
    if (_disposed) return;
    _view = SyncVaultView(phase, revision: _head?.revision, errorCode: error);
    _changes.add(_view);
  }

  void _clear() {
    _generation++;
    _cancel.cancel();
    _cancel = SyncCancellation();
    _crypto?.dispose();
    _crypto = null;
    _context = null;
    _head = null;
  }

  void lock() {
    _clear();
    _emit(SyncVaultPhase.unavailable);
  }

  void dispose() {
    if (_disposed) return;
    lock();
    _disposed = true;
    unawaited(_changes.close());
  }

  int _begin(SyncVaultPhase phase) {
    if (_disposed) throw const SyncTransportCancelled();
    _clear();
    _emit(phase);
    return _generation;
  }

  bool _current(int generation) =>
      !_disposed && generation == _generation && !_cancel.cancelled;
  void _guard(int generation, SyncVaultContext context) {
    if (!_current(generation)) throw const SyncTransportCancelled();
    access.guardVaultContext(context);
  }

  String _safe(Object error) => switch (error) {
    SyncUnsupportedContentVersion() => 'CONTENT_UPDATE_REQUIRED',
    SyncRemoteFailure() => error.code,
    OperationFailure() => error.code.wire,
    SyncTransportCancelled() => 'SYNC_CANCELLED',
    _ => 'PROTECTION_UNAVAILABLE',
  };
  void _failed(int generation, Object error) {
    if (_current(generation) && error is! SyncTransportCancelled)
      _emit(SyncVaultPhase.error, error: _safe(error));
  }

  Future<SyncHead> _readHead(int generation, SyncVaultContext context) async {
    _guard(generation, context);
    final head = await access.readVaultHead(context, _cancel);
    _guard(generation, context);
    if (head.vaultId != context.fence.identity.vaultId ||
        head.revision < repository.domain.read((r) => r.syncState.baseRevision))
      throw const OperationFailure(FailureCode.conflict);
    _head = head;
    return head;
  }

  List<SyncRootRecord> _localRoots() => repository.domain.read((r) {
    if (r.syncRootCount() > 6)
      throw const OperationFailure(FailureCode.storageUnavailable);
    return r
        .syncRoots()
        .where((root) => root.role != 'detached')
        .toList(growable: false);
  });
  void _verifyLocalRoots(
    SyncCrypto crypto,
    SyncVaultContext context,
    List<SyncRootRecord> roots,
  ) {
    final state = repository.domain.read((r) => r.syncState);
    for (final root in roots) {
      if (!context.fence.identity.owns(root) ||
          root.manifestLength != root.manifestCiphertext.length ||
          root.objectHashes.length != root.objectLengths.length)
        throw const OperationFailure(FailureCode.storageUnavailable);
      final ciphertext = Uint8List.fromList(root.manifestCiphertext);
      try {
        crypto.decryptRoot(
          catalogVaultId: root.remoteRevision >= state.baseRevision
              ? state.catalogVaultId
              : null,
          envelope: ciphertext,
          root: SyncBlobRef(syncSha256(ciphertext), ciphertext.length),
          objects: List.generate(
            root.objectHashes.length,
            (i) => SyncBlobRef(root.objectHashes[i], root.objectLengths[i]),
          ),
          snapshotId: root.snapshotId,
          revision: root.remoteRevision,
        );
      } on SyncUnsupportedContentVersion {
        rethrow;
      } catch (_) {
        throw const OperationFailure(FailureCode.cleanupRequired);
      }
    }
  }

  Future<void> _verifyRemote(
    int generation,
    SyncVaultContext context,
    SyncHead head,
    SyncCrypto crypto,
  ) async {
    final manifest = head.manifest;
    if (manifest == null) return;
    final encrypted = await access.readVaultRoot(context, manifest, _cancel);
    try {
      _guard(generation, context);
      crypto.decryptRoot(
        catalogVaultId: repository.domain.read(
          (r) => r.syncState.catalogVaultId,
        ),
        envelope: encrypted,
        root: manifest.root,
        objects: manifest.objects,
        snapshotId: manifest.snapshotId,
        revision: manifest.revision,
      );
    } finally {
      encrypted.fillRange(0, encrypted.length, 0);
    }
  }

  /// Explicit inspect/retry, or foreground root initialization. Never publishes.
  Future<void> inspect() async {
    final generation = _begin(SyncVaultPhase.checking);
    Uint8List? key;
    SyncCrypto? candidate;
    try {
      final context = await access.vaultContext();
      _guard(generation, context);
      _context = context;
      final head = await _readHead(generation, context);
      _guard(generation, context);
      final wrapped = repository.domain.read(
        (r) => r.syncSecrets.protectedVaultRootKey,
      );
      if (wrapped == null) {
        if (head.revision > 0) {
          _emit(SyncVaultPhase.locked);
          return;
        }
        final roots = _localRoots();
        if (roots.isNotEmpty)
          throw const OperationFailure(FailureCode.conflict);
        key = _random(32);
        if (key.length != 32)
          throw const OperationFailure(FailureCode.protectionUnavailable);
        candidate = SyncCrypto(identity: context.fence.identity, rootKey: key);
        final sealed = await box.protectVaultKey(context.fence.identity, key);
        try {
          _guard(generation, context);
          // Another device may have published while local protection was pending.
          if ((await _readHead(generation, context)).revision != 0) {
            _guard(generation, context);
            _emit(SyncVaultPhase.locked);
            return;
          }
          _guard(generation, context);
          await repository.saveVaultKey(
            context.fence,
            sealed,
            expectedKey: null,
            expectedRoots: roots,
            isCurrent: () =>
                _current(generation) && access.isVaultContextCurrent(context),
          );
        } finally {
          sealed.fillRange(0, sealed.length, 0);
        }
      } else {
        key = await box.unprotectVaultKey(context.fence.identity, wrapped);
        _guard(generation, context);
        candidate = SyncCrypto(identity: context.fence.identity, rootKey: key);
        await _verifyRemote(generation, context, head, candidate);
        _guard(generation, context);
        _verifyLocalRoots(candidate, context, _localRoots());
      }
      _guard(generation, context);
      _crypto = candidate;
      candidate = null;
      _emit(SyncVaultPhase.ready);
    } catch (error) {
      _failed(generation, error);
      rethrow;
    } finally {
      key?.fillRange(0, key.length, 0);
      candidate?.dispose();
    }
  }

  SyncQrImportCapture captureQrImport() {
    final context = _context;
    if (context == null ||
        (_head?.revision ?? 0) == 0 ||
        !{SyncVaultPhase.locked, SyncVaultPhase.error}.contains(view.phase))
      throw _invalidRecovery;
    _guard(_generation, context);
    return SyncQrImportCapture._(_generation, context);
  }

  bool isQrImportCurrent(SyncQrImportCapture capture) {
    try {
      _guard(capture.generation, capture.context);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> unlockQr(
    SyncKeyTransfer transfer,
    SyncQrImportCapture capture,
  ) async {
    _guard(capture.generation, capture.context);
    final identity = transfer.identity;
    if (!_sameQrBinding(identity, capture.identity)) throw _invalidRecovery;
    await unlock(transfer.recoveryCode, qrCapture: capture);
  }

  static bool _sameQrBinding(SyncIdentity a, SyncIdentity b) =>
      a.serviceOrigin == b.serviceOrigin &&
      a.accountId == b.accountId &&
      a.vaultId == b.vaultId;

  Future<SyncKeyTransfer> exportQr() async {
    final context = _context, generation = _generation;
    if (context == null || view.phase != SyncVaultPhase.ready)
      throw _invalidRecovery;
    _guard(generation, context);
    Uint8List? key;
    SyncCrypto? candidate;
    try {
      final head = await _readHead(generation, context);
      if (head.revision == 0)
        throw const OperationFailure(FailureCode.conflict);
      final wrapped = repository.domain.read(
        (r) => r.syncSecrets.protectedVaultRootKey,
      );
      if (wrapped == null)
        throw const OperationFailure(FailureCode.protectionUnavailable);
      key = await box.unprotectVaultKey(context.fence.identity, wrapped);
      _guard(generation, context);
      candidate = SyncCrypto(identity: context.fence.identity, rootKey: key);
      await _verifyRemote(generation, context, head, candidate);
      _verifyLocalRoots(candidate, context, _localRoots());
      _guard(generation, context);
      return SyncKeyTransfer.fromKey(context.fence.identity, key);
    } finally {
      key?.fillRange(0, key.length, 0);
      candidate?.dispose();
    }
  }

  Future<void> unlock(String code, {SyncQrImportCapture? qrCapture}) async {
    if (qrCapture != null) _guard(qrCapture.generation, qrCapture.context);
    final generation = _begin(SyncVaultPhase.unlocking);
    Uint8List? key, wrapped;
    SyncCrypto? candidate;
    try {
      key = SyncRecoveryCodec.decode(code);
      final context = await access.vaultContext();
      _guard(generation, context);
      if (qrCapture != null &&
          (context.epoch != qrCapture.context.epoch ||
              context.fence.identity.deviceId != qrCapture.identity.deviceId ||
              !_sameQrBinding(context.fence.identity, qrCapture.identity)))
        throw _invalidRecovery;
      _context = context;
      final head = await _readHead(generation, context);
      // An empty vault has no authentication oracle for a supplied code.
      if (head.revision == 0)
        throw const OperationFailure(FailureCode.conflict);
      final previous = repository.domain.read(
        (r) => r.syncSecrets.protectedVaultRootKey,
      );
      candidate = SyncCrypto(identity: context.fence.identity, rootKey: key);
      await _verifyRemote(generation, context, head, candidate);
      _guard(generation, context);
      final roots = _localRoots();
      _verifyLocalRoots(candidate, context, roots);
      wrapped = await box.protectVaultKey(context.fence.identity, key);
      _guard(generation, context);
      await repository.saveVaultKey(
        context.fence,
        wrapped,
        expectedKey: previous,
        expectedRoots: roots,
        isCurrent: () =>
            _current(generation) && access.isVaultContextCurrent(context),
      );
      _guard(generation, context);
      _crypto = candidate;
      candidate = null;
      _emit(SyncVaultPhase.ready);
    } catch (error) {
      _failed(generation, error);
      rethrow;
    } finally {
      key?.fillRange(0, key.length, 0);
      wrapped?.fillRange(0, wrapped.length, 0);
      candidate?.dispose();
    }
  }

  T withCrypto<T>(T Function(SyncCrypto crypto) action) {
    final context = _context, crypto = _crypto;
    if (context == null || crypto == null || view.phase != SyncVaultPhase.ready)
      throw const OperationFailure(FailureCode.authRequired);
    _guard(_generation, context);
    return action(crypto);
  }
}
