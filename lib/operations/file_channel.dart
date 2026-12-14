import 'dart:async';
import 'dart:typed_data';

import 'command_port.dart';
import 'file_port.dart';
import 'file_protocol.dart';
import 'operation_store.dart';

typedef FileWrite = ({
  String path,
  Uint8List bytes,
  String? expected,
  String nonce,
});

/// A write becomes uncertain only when a rename packet reaches the socket.
/// A protocol rejection excludes that effect. Neither the file nor its name
/// enters the output buffer.
final class FileChannel implements CommandChannel {
  FileChannel(
    CommandBinding binding,
    void Function() guard, {
    FileWrite? write,
    Map<String, Object?>? read,
  }) : _lease =
           (binding.startFiles ??
           (throw const OperationException('UNSUPPORTED')))(guard) {
    result = _run(guard, write, read);
  }
  final FileLease _lease;
  @override
  late final Future<CommandEvidence> result;
  @override
  bool get sent => _sent;
  bool _sent = false;
  Map<String, Object?>? snapshot;
  @override
  bool get isRetired => _lease.isRetired;
  @override
  Future<void> get retired => _lease.retired;
  @override
  void cancel() => abort();
  @override
  void abort() => _lease.abort();
  Future<CommandEvidence> _run(
    void Function() guard,
    FileWrite? write,
    Map<String, Object?>? read,
  ) async {
    try {
      final client = await _lease.ready;
      await client.handshake;
      guard();
      if (write == null) {
        snapshot = await FileProtocol.read(client, read!);
      } else {
        await FileProtocol.write(
          client,
          write.path,
          write.bytes,
          write.expected,
          write.nonce,
          () {
            guard();
            _lease.onDataCommit = () {
              _sent = true;
            };
          },
          () {
            _lease.onDataCommit = null;
            _sent = false;
          },
        );
        _sent = true;
      }
      return CommandEvidence(sent: _sent, fileConfirmed: true);
    } catch (error) {
      return CommandEvidence(sent: _sent, failure: fileFailure(error));
    } finally {
      _lease.onDataCommit = null;
      abort();
    }
  }
}
