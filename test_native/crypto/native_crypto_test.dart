import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/crypto/native_crypto.dart';

/// Isolated native-adapter units. Only synthetic NIST bytes and the crypto DLL;
/// never the product, Isar, SSH peer, installed data or another logon session.
Uint8List vector(String name) {
  final source = File('native/crypto/fixtures/mlkem768_acvp.h')
      .readAsStringSync();
  final definition = RegExp('static const char $name\\[\\] =([\\s\\S]*?);')
      .firstMatch(source)!
      .group(1)!;
  final hex = RegExp(r'"([0-9a-f]+)"')
      .allMatches(definition)
      .map((m) => m.group(1)!)
      .join();
  return Uint8List.fromList([
    for (var n = 0; n < hex.length; n += 2)
      int.parse(hex.substring(n, n + 2), radix: 16),
  ]);
}

void main() {
  test('fixed ABI decapsulates NIST valid and implicit-rejection vectors', () {
    final crypto = NativeCrypto(
      File('build/crypto/Release/serverdeck_crypto.dll').absolute.path,
    );
    for (final n in [0, 1]) {
      final sk = vector('decapsulation${n}_dk');
      final ct = vector('decapsulation${n}_c');
      final expected = vector('decapsulation${n}_k');
      Uint8List? result;
      try {
        result = crypto.decapsulate(ct, sk);
        expect(result, expected);
        expect(
          () => crypto.decapsulate(Uint8List(1087), sk),
          throwsA(isA<NativeCryptoFailure>()),
        );
      } finally {
        sk.fillRange(0, sk.length, 0);
        expected.fillRange(0, expected.length, 0);
        result?.fillRange(0, result.length, 0);
      }
    }
    final pair = crypto.keypair();
    try {
      expect(pair.$1.length, 1184);
      expect(pair.$2.length, 2400);
    } finally {
      pair.$2.fillRange(0, pair.$2.length, 0);
    }
  });
  test('relative lookup path is rejected before loading native code', () {
    expect(
      () => NativeCrypto('serverdeck_crypto.dll'),
      throwsA(isA<NativeCryptoFailure>()),
    );
  });
}
