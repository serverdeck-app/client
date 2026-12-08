import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:pinenacl/tweetnacl.dart';
import 'package:pointycastle/digests/sha256.dart';

import '../crypto/native_crypto.dart';
import '../runtime/capability.dart';
import '../runtime/owned_work.dart';

final class PqCryptoRequest {
  PqCryptoRequest.keypair(this.libraryPath)
    : ciphertext = null,
      secretKey = null;
  PqCryptoRequest.decapsulate(
    this.libraryPath,
    Uint8List ciphertext,
    Uint8List secretKey,
  ) : ciphertext = Uint8List.fromList(ciphertext),
      secretKey = Uint8List.fromList(secretKey);
  final String libraryPath;
  final Uint8List? ciphertext, secretKey;
  void dispose() {
    ciphertext?.fillRange(0, ciphertext!.length, 0);
    secretKey?.fillRange(0, secretKey!.length, 0);
  }
}

final class PqCryptoResult {
  PqCryptoResult(this.bytes, [this.secretKey]);
  final Uint8List bytes;
  final Uint8List? secretKey;
  void dispose() {
    bytes.fillRange(0, bytes.length, 0);
    secretKey?.fillRange(0, secretKey!.length, 0);
  }
}

/// Four root-owned reservations. Cancellation discards results but never kills an
/// isolate while it owns native allocations; stop waits for its confirmed exit.
final class PqCryptoPool implements RuntimeCapability {
  PqCryptoPool({
    required this.libraryPath,
    SpawnOwnedWorker<PqCryptoRequest, PqCryptoResult>? spawn,
    ScheduleOwnedDeadline? schedule,
  }) : _pool = OwnedWorkerPool<PqCryptoRequest, PqCryptoResult>(
         id: 'ssh-pq-crypto',
         spawn: spawn ?? _spawnCrypto,
         disposeRequest: (r) => r.dispose(),
         disposeLateResult: (r) => r.dispose(),
         schedule: schedule,
       );
  final String libraryPath;
  final OwnedWorkerPool<PqCryptoRequest, PqCryptoResult> _pool;
  int get activeWorkers => _pool.activeWorkers;
  Future<PqCryptoResult> keypair({
    required WorkCancellation cancellation,
    required Duration timeout,
  }) => _pool.run(
    PqCryptoRequest.keypair(libraryPath),
    cancellation: cancellation,
    timeout: timeout,
  );
  Future<PqCryptoResult> decapsulate(
    Uint8List ciphertext,
    Uint8List secretKey, {
    required WorkCancellation cancellation,
    required Duration timeout,
  }) => _pool.run(
    PqCryptoRequest.decapsulate(libraryPath, ciphertext, secretKey),
    cancellation: cancellation,
    timeout: timeout,
  );
  @override
  String get id => _pool.id;
  @override
  Future<void> stopAdmission() => _pool.stopAdmission();
  @override
  Future<void> cancelPending() => _pool.cancelPending();
  @override
  Future<void> closeSessions() => _pool.closeSessions();
  @override
  Future<void> drain() => _pool.drain();
  @override
  Future<void> dispose() => _pool.dispose();
}

Future<OwnedWorker<PqCryptoResult>> _spawnCrypto(
  PqCryptoRequest request,
) async {
  final worker = _CryptoWorker(ReceivePort());
  worker.listen();
  try {
    await Isolate.spawn(
      _cryptoEntry,
      (worker.port.sendPort, request),
      onExit: worker.port.sendPort,
      onError: worker.port.sendPort,
      errorsAreFatal: true,
      debugName: 'ServerDeck-PQ-crypto',
    );
    return worker;
  } catch (_) {
    worker.abortSpawn();
    rethrow;
  }
}

void _cryptoEntry((SendPort, PqCryptoRequest) input) {
  PqCryptoResult? result;
  try {
    final request = input.$2, crypto = NativeCrypto(input.$2.libraryPath);
    if (request.ciphertext == null) {
      final pair = crypto.keypair();
      result = PqCryptoResult(pair.$1, pair.$2);
    } else {
      result = PqCryptoResult(
        crypto.decapsulate(request.ciphertext!, request.secretKey!),
      );
    }
    input.$1.send(result);
  } catch (_) {
    input.$1.send(false);
  } finally {
    result?.dispose();
    input.$2.dispose();
  }
}

final class _CryptoWorker implements OwnedWorker<PqCryptoResult> {
  _CryptoWorker(this.port) {
    _result.future.ignore();
  }
  final ReceivePort port;
  final _result = Completer<PqCryptoResult>(), _exit = Completer<void>();
  @override
  Future<PqCryptoResult> get result => _result.future;
  void listen() {
    port.listen((Object? message) {
      if (message == null) {
        if (!_result.isCompleted) {
          _result.completeError(const NativeCryptoFailure());
        }
        if (!_exit.isCompleted) _exit.complete();
        port.close();
      } else if (!_result.isCompleted) {
        if (message is PqCryptoResult) {
          _result.complete(message);
        } else {
          _result.completeError(const NativeCryptoFailure());
        }
      } else if (message is PqCryptoResult) {
        message.dispose();
      }
    });
  }

  void abortSpawn() {
    port.close();
    if (!_exit.isCompleted) _exit.complete();
  }

  @override
  Future<void> stop() => _exit.future;
}

final class PqHybridExchange implements SSHKexHybrid {
  PqHybridExchange._(
    this.pool,
    this.cancellation,
    this.remainingBudget,
    this._kemSecret,
    this._xSecret,
    this.publicKey,
  );
  final PqCryptoPool pool;
  final WorkCancellation cancellation;
  final Duration Function() remainingBudget;
  final Uint8List _kemSecret, _xSecret;
  @override
  final Uint8List publicKey;
  bool _disposed = false, _used = false;

  static Future<PqHybridExchange> create(
    PqCryptoPool pool,
    WorkCancellation cancellation,
    Duration Function() remainingBudget,
  ) async {
    final pair = await pool.keypair(
      cancellation: cancellation,
      timeout: remainingBudget(),
    );
    Uint8List? xSecret, kemSecret;
    var retained = false;
    try {
      cancellation.check();
      if (pair.bytes.length != 1184 || pair.secretKey?.length != 2400) {
        throw const NativeCryptoFailure();
      }
      kemSecret = Uint8List.fromList(pair.secretKey!);
      final random = Random.secure();
      xSecret = Uint8List.fromList(
        List.generate(32, (_) => random.nextInt(256)),
      );
      final xPublic = Uint8List(32);
      TweetNaCl.crypto_scalarmult_base(xPublic, xSecret);
      final public = Uint8List(1216)
        ..setRange(0, 1184, pair.bytes)
        ..setRange(1184, 1216, xPublic);
      final result = PqHybridExchange._(
        pool,
        cancellation,
        remainingBudget,
        kemSecret,
        xSecret,
        public,
      );
      retained = true;
      return result;
    } finally {
      pair.dispose();
      if (!retained) {
        kemSecret?.fillRange(0, kemSecret.length, 0);
        xSecret?.fillRange(0, xSecret.length, 0);
      }
    }
  }

  @override
  Future<Uint8List> computeSecret(Uint8List peerReply) async {
    if (_disposed || _used || peerReply.length != 1120) {
      dispose();
      throw SSHHandshakeError('Invalid hybrid key exchange');
    }
    _used = true;
    final xShared = Uint8List(32), combined = Uint8List(64);
    PqCryptoResult? kem;
    try {
      cancellation.check();
      TweetNaCl.crypto_scalarmult(
        xShared,
        _xSecret,
        Uint8List.sublistView(peerReply, 1088),
      );
      var nonzero = 0;
      for (final byte in xShared) {
        nonzero |= byte;
      }
      if (nonzero == 0) throw SSHHandshakeError('Invalid hybrid key exchange');
      kem = await pool.decapsulate(
        Uint8List.sublistView(peerReply, 0, 1088),
        _kemSecret,
        cancellation: cancellation,
        timeout: remainingBudget(),
      );
      cancellation.check();
      if (_disposed || kem.bytes.length != 32 || kem.secretKey != null) {
        throw const NativeCryptoFailure();
      }
      combined.setRange(0, 32, kem.bytes);
      combined.setRange(32, 64, xShared);
      return SHA256Digest().process(combined);
    } finally {
      kem?.dispose();
      xShared.fillRange(0, xShared.length, 0);
      combined.fillRange(0, combined.length, 0);
      dispose();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _kemSecret.fillRange(0, _kemSecret.length, 0);
    _xSecret.fillRange(0, _xSecret.length, 0);
  }
}
