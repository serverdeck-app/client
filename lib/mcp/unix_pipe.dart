import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../crypto/native_crypto.dart';
import '../runtime/feature_runtime.dart';
import '../runtime/native_platform.dart';
import '../runtime/platform_ports.dart';
import 'pipe_adapter.dart';

void _export(String id, int version, Uint8List? secret) {
  final key = id.toNativeUtf8();
  final data = calloc<Uint8>(40);
  try {
    final bytes = data.asTypedList(40);
    ByteData.sublistView(bytes).setUint64(0, version);
    if (secret != null) bytes.setRange(8, 40, secret);
    final grant = DynamicLibrary.open(unixLibraryPath('serverdeck_crypto'))
        .lookupFunction<
          Int32 Function(Pointer<Utf8>, Pointer<Uint8>, Int32),
          int Function(Pointer<Utf8>, Pointer<Uint8>, int)
        >('sd_grant');
    if (grant(key, data, secret == null ? 2 : 1) != 0)
      throw StateError('MCP vault unavailable');
  } finally {
    data.asTypedList(40).fillRange(0, 40, 0);
    secret?.fillRange(0, secret.length, 0);
    calloc.free(data);
    malloc.free(key);
  }
}

Stream<String> unixFrames(Stream<Uint8List> source) async* {
  final buffer = BytesBuilder();
  await for (final chunk in source) {
    int start = 0;
    for (var i = 0; i <= chunk.length; i++) {
      if (i < chunk.length && chunk[i] != 10) continue;
      if (buffer.length + i - start >= 2097152) throw const FormatException();
      buffer.add(Uint8List.sublistView(chunk, start, i));
      if (i < chunk.length) yield utf8.decode(buffer.takeBytes());
      start = i + 1;
    }
  }
  if (buffer.length != 0) throw const FormatException();
}

/// Exactly one flush at a time for this channel. Revocation fences queued
/// responses immediately and destroys any write still waiting on the peer.
final class UnixFrameWriter {
  UnixFrameWriter(
    this.write,
    this.destroy, {
    this.timeout = const Duration(seconds: 5),
  });
  final Future<void> Function(String) write;
  final void Function() destroy;
  final Duration timeout;
  Future<void> _tail = Future.value();
  bool _closed = false;
  int _pending = 0;
  static const denied = '{"kind":"error","code":"AUTH_REQUIRED"}';
  static const capacity = '{"kind":"error","code":"MCP_SESSION_LIMIT"}';
  static const receipt = '{"kind":"authDeniedAcknowledged","version":1}';
  Completer<void>? _receipt;
  bool consume(String frame) {
    final pending = _receipt;
    if (pending == null) return false;
    if (frame == receipt && !pending.isCompleted) pending.complete();
    // Never dispatch any additional payload after a terminal denial.
    return true;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    final pending = _receipt;
    if (pending != null && !pending.isCompleted) pending.complete();
    destroy();
  }

  Future<void> send(String frame) {
    if (_closed || _pending >= 16 || _receipt != null) {
      close();
      return Future.error(const SocketException('Closed'));
    }
    _pending++;
    final terminal = frame == denied || frame == capacity;
    if (terminal) _receipt = Completer<void>();
    final job = _tail
        .then((_) async {
          if (_closed) throw const SocketException('Closed');
          try {
            await write(frame).timeout(timeout);
            if (terminal) {
              await _receipt!.future.timeout(timeout);
            }
            if (_closed) throw const SocketException('Closed');
          } catch (_) {
            close();
            rethrow;
          }
        })
        .whenComplete(() => _pending--);
    _tail = job.catchError((Object _) {});
    return job;
  }
}

final class UnixPipe implements McpPipePort {
  UnixPipe(this.context, this.secrets);
  final PlatformContext context;
  final PlatformSecretPort secrets;
  final _events = StreamController<PlatformEvent>.broadcast();
  final _clients = <String, UnixFrameWriter>{};
  ServerSocket? _server;
  UnixFrameWriter? _refusal;
  int _seq = 0;
  String get _path => context.dataRoot + '/mcp.sock';
  @override
  Stream<PlatformEvent> get events => _events.stream;
  void _emit(String kind, String id, [String? frame]) => _events.add(
    PlatformEvent(context.epoch, ++_seq, kind, {
      'channelId': id,
      'userSid': context.userSid,
      'logonSid': context.logonSid,
      if (frame != null) 'frame': frame,
    }),
  );
  @override
  Future<void> publish() async {
    final type = await FileSystemEntity.type(_path, followLinks: false);
    if (type == FileSystemEntityType.unixDomainSock) {
      await File(_path).delete();
    } else if (type != FileSystemEntityType.notFound) {
      throw const FileSystemException();
    }
    final server = _server = await ServerSocket.bind(
      InternetAddress(_path, type: InternetAddressType.unix),
      0,
      backlog: 16,
    );
    server.listen(
      (socket) {
        if (_server != server) {
          socket.destroy();
          return;
        }
        if (_clients.length >= 16) {
          _emit('mcpCapacityDenied', '', '1');
          if (_refusal == null) {
            unawaited(_denyCapacity(socket));
          } else {
            socket.destroy();
          }
          return;
        }
        unawaited(_serve(socket));
      },
      onError: (Object error) {
        if (_server == server) _emit('mcpUnavailable', '');
      },
    );
  }

  Future<void> _denyCapacity(Socket socket) async {
    final writer = _refusal = UnixFrameWriter((line) async {
      socket.writeln(line);
      await socket.flush();
    }, socket.destroy);
    final sending = writer.send(UnixFrameWriter.capacity);
    final subscription = unixFrames(socket).listen(
      writer.consume,
      onDone: writer.close,
      onError: (Object _) => writer.close(),
    );
    try {
      await sending;
    } catch (_) {
      // The refused peer never owns a channel.
    } finally {
      writer.close();
      if (identical(_refusal, writer)) _refusal = null;
      await subscription.cancel();
    }
  }

  Future<void> _serve(Socket socket) async {
    final id = FeatureRuntime.newId();
    final writer = _clients[id] = UnixFrameWriter((line) async {
      socket.add(utf8.encode('$line\n'));
      await socket.flush();
    }, socket.destroy);
    _emit('mcpChannelOpened', id);
    try {
      await writer.send(context.epoch);
      await for (final frame in unixFrames(socket)) {
        if (!_clients.containsKey(id)) break;
        if (writer.consume(frame)) continue;
        _emit('mcpFrame', id, frame);
      }
    } catch (_) {
      // The channel is isolated from other clients and never logs wire data.
    } finally {
      await close(id);
      _emit('mcpChannelClosed', id);
    }
  }

  @override
  Future<void> remove() async {
    final server = _server;
    _server = null;
    _refusal?.close();
    for (final writer in _clients.values) {
      writer.close();
    }
    await server?.close();
  }

  @override
  Future<void> close(String channelId) async {
    _clients.remove(channelId)?.close();
  }

  @override
  Future<void> send(String channelId, String frame) async {
    final socket = _clients[channelId];
    if (socket == null) throw const SocketException('Closed');
    await socket.send(frame);
  }

  @override
  Future<void> acknowledge(String channelId) async {}
  @override
  Future<void> writeGrant(
    String clientId,
    int version,
    Uint8List protectedSecret,
  ) async {
    final secret = await secrets.unprotect(
      protectedSecret,
      'mcp-grant.v1:$clientId',
    );
    try {
      await Isolate.run(() => _export(clientId, version, secret));
    } finally {
      secret.fillRange(0, secret.length, 0);
    }
  }

  @override
  Future<void> deleteGrant(String clientId) =>
      Isolate.run(() => _export(clientId, 0, null));
}
