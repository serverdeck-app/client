import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

final class NativeCryptoFailure implements Exception {
  const NativeCryptoFailure();
  @override
  String toString() => 'Native crypto unavailable';
}

typedef _Alloc = Pointer<Uint8> Function(IntPtr);
typedef _Free = Void Function(Pointer<Uint8>);
typedef _Pair = Int32 Function(Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr);
typedef _Dec = Int32 Function(
  Pointer<Uint8>,
  IntPtr,
  Pointer<Uint8>,
  IntPtr,
  Pointer<Uint8>,
  IntPtr,
);

String unixLibraryPath(String name) {
  final dir = File(Platform.resolvedExecutable).parent;
  if (Platform.isMacOS) return '${dir.parent.path}/Frameworks/lib$name.dylib';
  if (Platform.isLinux) return '${dir.path}/lib/lib$name.so';
  throw const NativeCryptoFailure();
}

/// Internal fixed-size ABI. Construct inside a bounded crypto worker. The caller
/// supplies an absolute verified Windows runtime path, or Android's packaged SO.
/// No PATH/current-directory lookup, downloaded library or installed provider.
final class NativeCrypto {
  NativeCrypto(String path) {
    try {
      if (Platform.isWindows) {
        if (!RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path) &&
            !path.startsWith(r'\\')) {
          throw const NativeCryptoFailure();
        }
      } else if (Platform.isMacOS || Platform.isLinux) {
        if (path != unixLibraryPath('serverdeck_crypto'))
          throw const NativeCryptoFailure();
      } else if (!Platform.isAndroid || path != 'libserverdeck_crypto.so') {
        throw const NativeCryptoFailure();
      }
      final library = DynamicLibrary.open(path);
      if (library.lookupFunction<Int32 Function(), int Function()>(
            'sd_crypto_abi',
          )() !=
          1) {
        throw const NativeCryptoFailure();
      }
      _alloc = library.lookupFunction<_Alloc, Pointer<Uint8> Function(int)>(
        'sd_crypto_alloc',
      );
      _free = library.lookupFunction<_Free, void Function(Pointer<Uint8>)>(
        'sd_crypto_free',
      );
      _pair = library
          .lookupFunction<
            _Pair,
            int Function(Pointer<Uint8>, int, Pointer<Uint8>, int)
          >('sd_kem_keypair');
      _dec = library
          .lookupFunction<
            _Dec,
            int Function(
              Pointer<Uint8>,
              int,
              Pointer<Uint8>,
              int,
              Pointer<Uint8>,
              int,
            )
          >('sd_kem_decapsulate');
    } catch (_) {
      throw const NativeCryptoFailure();
    }
  }
  late final Pointer<Uint8> Function(int) _alloc;
  late final void Function(Pointer<Uint8>) _free;
  late final int Function(Pointer<Uint8>, int, Pointer<Uint8>, int) _pair;
  late final int Function(
    Pointer<Uint8>,
    int,
    Pointer<Uint8>,
    int,
    Pointer<Uint8>,
    int,
  )
  _dec;

  Pointer<Uint8> _buffer(int size) {
    final result = _alloc(size);
    if (result == nullptr) throw const NativeCryptoFailure();
    return result;
  }

  (Uint8List, Uint8List) keypair() {
    Pointer<Uint8> pk = nullptr, sk = nullptr;
    try {
      pk = _buffer(1184);
      sk = _buffer(2400);
      if (_pair(pk, 1184, sk, 2400) != 0) {
        throw const NativeCryptoFailure();
      }
      return (
        Uint8List.fromList(pk.asTypedList(1184)),
        Uint8List.fromList(sk.asTypedList(2400)),
      );
    } finally {
      _free(sk);
      _free(pk);
    }
  }

  Uint8List decapsulate(Uint8List ciphertext, Uint8List secretKey) {
    if (ciphertext.length != 1088 || secretKey.length != 2400) {
      throw const NativeCryptoFailure();
    }
    Pointer<Uint8> ct = nullptr, sk = nullptr, secret = nullptr;
    try {
      ct = _buffer(1088);
      sk = _buffer(2400);
      secret = _buffer(32);
      ct.asTypedList(1088).setAll(0, ciphertext);
      sk.asTypedList(2400).setAll(0, secretKey);
      if (_dec(secret, 32, ct, 1088, sk, 2400) != 0) {
        throw const NativeCryptoFailure();
      }
      return Uint8List.fromList(secret.asTypedList(32));
    } finally {
      _free(secret);
      _free(sk);
      _free(ct);
    }
  }
}
