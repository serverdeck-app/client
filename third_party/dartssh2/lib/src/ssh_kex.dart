import 'dart:typed_data';

/// Interface for a class that implements key exchange logic.
abstract class SSHKex {}

/// Interface for a class that implements ECDH key exchange.
abstract class SSHKexECDH implements SSHKex {
  /// Public key computed from the private key.
  Uint8List get publicKey;

  BigInt computeSecret(Uint8List remotePublicKey);
}

/// Injected RFC10042 client exchange. Owns ephemeral private material until
/// dispose; computeSecret returns the raw32 hybrid hash, never a BigInt/mpint.
abstract class SSHKexHybrid implements SSHKex {
  Uint8List get publicKey;
  Future<Uint8List> computeSecret(Uint8List peerReply);
  void dispose();
}
