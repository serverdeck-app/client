import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/src/ssh_kex_utils.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/digests/sha256.dart';
import 'package:serverdeck/connections/pq_kex.dart';
import 'package:serverdeck/runtime/owned_work.dart';

Future<void> turns() async {
  for (var n = 0; n < 8; n++) {
    await Future<void>.delayed(Duration.zero);
  }
}

String hex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

final class Worker implements OwnedWorker<PqCryptoResult> {
  final value = Completer<PqCryptoResult>(), exit = Completer<void>();
  @override
  Future<PqCryptoResult> get result => value.future;
  @override
  Future<void> stop() => exit.future;
}

void main() {
  test(
    'invalid hybrid peer length and all-zero X25519 abort before decapsulation',
    () async {
      var jobs = 0;
      final pool = PqCryptoPool(
        libraryPath: 'unused',
        spawn: (_) async {
          jobs++;
          final worker = Worker();
          worker.value.complete(
            PqCryptoResult(Uint8List(1184), Uint8List(2400)),
          );
          worker.exit.complete();
          return worker;
        },
      );
      final cancellation = WorkCancellation();
      final exchange = await PqHybridExchange.create(
        pool,
        cancellation,
        () => const Duration(seconds: 30),
      );
      expect(exchange.publicKey.length, 1216);
      await expectLater(
        exchange.computeSecret(Uint8List(1119)),
        throwsA(isA<SSHHandshakeError>()),
      );
      await expectLater(
        exchange.computeSecret(Uint8List(1120)),
        throwsA(isA<SSHHandshakeError>()),
      );
      expect(jobs, 1);
      final zeroExchange = await PqHybridExchange.create(
        pool,
        cancellation,
        () => const Duration(seconds: 30),
      );
      await expectLater(
        zeroExchange.computeSecret(Uint8List(1120)),
        throwsA(isA<SSHHandshakeError>()),
      );
      expect(jobs, 2);
      exchange.dispose();
      await expectLater(
        exchange.computeSecret(Uint8List(1120)),
        throwsA(isA<SSHHandshakeError>()),
      );
      await pool.dispose();
    },
  );
  for (final (start, expectedHash, expectedKey) in [
    (
      0,
      '5da595befc83bcdae83e2ee71301be803623098a42a936b2ff403a4ddb8e82dd',
      'a5bb25a59ad2f8a9e0a13e6fc48a5e22',
    ),
    (
      128,
      'd29f8b5a66367487dc265bb0b81f40b9321124b6ac09af76126b7c34582f11be',
      'a66e91397c08050d1b8f00b5f1c1a326',
    ),
  ]) {
    test('RFC10042 string K preserves leading byte $start in H and KDF', () {
      final raw = Uint8List.fromList(
        List.generate(32, (n) => n == 0 ? start : n),
      );
      final encoded = SSHKexUtils.encodeHybridSecret(raw);
      expect(encoded, [0, 0, 0, 32, ...raw]);
      final hash = SSHKexUtils.computeExchangeHash(
        digest: SHA256Digest(),
        clientVersion: 'SSH-2.0-c',
        serverVersion: 'SSH-2.0-s',
        clientKexInit: Uint8List.fromList([20, 1]),
        serverKexInit: Uint8List.fromList([20, 2]),
        hostKey: Uint8List.fromList([1, 2, 3]),
        clientPublicKey: Uint8List.fromList([9]),
        serverPublicKey: Uint8List.fromList([8]),
        encodedSharedSecret: encoded,
      );
      expect(hex(hash), expectedHash);
      expect(
        hex(
          SSHKexUtils.deriveKey(
            digest: SHA256Digest(),
            encodedSharedSecret: encoded,
            exchangeHash: hash,
            keyType: SSHDeriveKeyType.clientIV,
            sessionId: hash,
            keySize: 16,
          ),
        ),
        expectedKey,
      );
    });
  }

  test(
    'cancelled reservations stay bounded until exit and wipe late secrets',
    () async {
      final workers = <Worker>[];
      final pool = PqCryptoPool(
        libraryPath: 'unused',
        spawn: (_) async {
          final worker = Worker();
          workers.add(worker);
          return worker;
        },
      );
      final cancellations = List.generate(4, (_) => WorkCancellation());
      final outcomes = cancellations
          .map(
            (c) => pool
                .keypair(cancellation: c, timeout: const Duration(seconds: 30))
                .then<Object?>((r) => r, onError: (Object e) => e),
          )
          .toList();
      await turns();
      expect(pool.activeWorkers, 4);
      cancellations.first.cancel();
      expect(await outcomes.first, isA<WorkCancelled>());
      await expectLater(
        pool.keypair(
          cancellation: WorkCancellation(),
          timeout: const Duration(seconds: 30),
        ),
        throwsA(
          isA<WorkFailure>().having(
            (e) => e.kind,
            'kind',
            WorkFailureKind.capacity,
          ),
        ),
      );
      final late = PqCryptoResult(
        Uint8List.fromList([7]),
        Uint8List.fromList([8]),
      );
      workers.first.value.complete(late);
      await turns();
      expect(late.bytes, [0]);
      expect(late.secretKey, [0]);
      expect(pool.activeWorkers, 4);
      for (final c in cancellations.skip(1)) {
        c.cancel();
      }
      for (final w in workers) {
        w.exit.complete();
      }
      await Future.wait(outcomes);
      await pool.dispose();
      expect(pool.activeWorkers, 0);
    },
  );

  test(
    'rejected/cancelled decapsulation clears copied request but not caller key',
    () async {
      final key = Uint8List.fromList(List.filled(2400, 3));
      PqCryptoRequest? captured;
      final worker = Worker(), cancellation = WorkCancellation();
      final pool = PqCryptoPool(
        libraryPath: 'unused',
        spawn: (request) async {
          captured = request;
          return worker;
        },
      );
      final result = pool
          .decapsulate(
            Uint8List(1088),
            key,
            cancellation: cancellation,
            timeout: const Duration(seconds: 30),
          )
          .then<Object?>((r) => r, onError: (Object e) => e);
      await turns();
      expect(captured!.secretKey!.every((b) => b == 0), isTrue);
      expect(key.every((b) => b == 3), isTrue);
      cancellation.cancel();
      expect(await result, isA<WorkCancelled>());
      worker.exit.complete();
      await pool.dispose();
      key.fillRange(0, key.length, 0);
    },
  );
}
