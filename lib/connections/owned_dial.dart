import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../domain/models.dart';
import '../runtime/owned_work.dart';

abstract interface class SshDialTask {
  Future<SSHSocket> get socket;

  /// Requests cancellation; socket completion is the acknowledgment.
  void cancel();
}

/// A failed factory must have no live resource. Until it returns a task, the
/// factory owns any platform handle and must deliver it even after cancellation.
typedef BeginSshDial = Future<SshDialTask> Function(String host, int port);

/// Starts synchronously at construction: construct INSIDE the owner's guarded
/// connect-admission effect. Root reserves one of its64 live slots beforehand.
/// No timeout here abandons a pending factory/socket. Owner's30s budget cancels
/// admission and5s cleanup deadline may quarantine this exact object until close.
final class OwnedSshDial {
  OwnedSshDial(String host, int port, {BeginSshDial? begin}) {
    _result.future.ignore();
    Future.sync(() => (begin ?? beginNativeSshDial)(host, port)).then(
      (task) {
        _task = task;
        try {
          _attachSocket();
        } catch (_) {
          _reject();
        }
        _factoryReady.complete();
      },
      onError: (Object _, StackTrace __) {
        _reject();
        _factoryReady.complete();
      },
    );
  }
  final _result = Completer<SSHSocket>();
  final _factoryReady = Completer<void>(), _socketReady = Completer<void>();
  SshDialTask? _task;
  SSHSocket? _socket;
  bool _delivered = false,
      _attached = false,
      _cancelled = false,
      _transferred = false,
      _closed = false;
  Future<void>? _closing;
  Future<SSHSocket> get socket => _result.future;
  bool get transferred => _transferred;

  void _reject() {
    if (!_result.isCompleted)
      _result.completeError(
        const OperationFailure(FailureCode.networkError, retryable: true),
      );
  }

  void _attachSocket() {
    if (_attached) return;
    final future =
        _task!.socket; // A throwing getter retains the task for retry.
    _attached = true;
    future.then(
      (socket) {
        _socket = socket;
        if (!_cancelled && !_result.isCompleted) {
          _delivered = true;
          _result.complete(socket);
        }
        _socketReady.complete();
      },
      onError: (Object _, StackTrace __) {
        _reject();
        _socketReady.complete();
      },
    );
  }

  /// Caller must record the returned exact handle before constructing SSH. Once
  /// transferred, caller owns every close path, including constructor failures.
  SSHSocket takeSocket() {
    if (_cancelled || _transferred || !_delivered || _socket == null)
      throw const WorkCancelled();
    _transferred = true;
    return _socket!;
  }

  Future<void> close() {
    if (_transferred || _closed) return Future<void>.value();
    _cancelled = true;
    if (!_result.isCompleted) _result.completeError(const WorkCancelled());
    return _closing ??= _close();
  }

  Future<void> _close() async {
    try {
      await _factoryReady.future;
      final task = _task;
      if (task == null) {
        _closed = true;
        return;
      }
      if (!_socketReady.isCompleted) task.cancel();
      _attachSocket();
      await _socketReady.future;
      final socket = _socket;
      if (socket != null) {
        try {
          socket.destroy();
        } catch (_) {
          /* close may still confirm cleanup. */
        }
        await socket.close();
        // done confirms the consumer has closed even when it reports an error.
        final done =
            socket.done; // Getter failure is not an exit acknowledgment.
        try {
          await done;
        } catch (_) {}
      }
      _closed = true;
    } catch (_) {
      throw const OperationFailure(
        FailureCode.cleanupRequired,
        retryable: true,
        reason: FailureReason.connectionCleanup,
      );
    } finally {
      _closing = null;
    }
  }
}

Future<SshDialTask> beginNativeSshDial(String host, int port) async =>
    _NativeDialTask(await RawSocket.startConnect(host, port));

final class _NativeDialTask implements SshDialTask {
  _NativeDialTask(this.task) {
    socket = task.socket.then<SSHSocket>((value) => NativeSshSocket(value));
    socket.ignore();
  }
  final ConnectionTask<RawSocket> task;
  @override
  late final Future<SSHSocket> socket;
  @override
  void cancel() => task.cancel();
}

/// Owns the descriptor independently of IOSink flush/consumer completion.
/// RawSocket.close acknowledges physical closure even after a blocked write.
final class NativeSshSocket implements SSHSocket {
  NativeSshSocket(this.socket) {
    _input = StreamController<Uint8List>(
      onListen: () => socket.readEventsEnabled = true,
      onPause: () => socket.readEventsEnabled = false,
      onResume: () => socket.readEventsEnabled = true,
      onCancel: () {
        socket.readEventsEnabled = false;
      },
    );
    _sink = _NativeSshSink(this);
    _done.future.ignore();
    socket.readEventsEnabled = false;
    socket.writeEventsEnabled = false;
    socket.listen(
      _event,
      onError: (Object error, StackTrace stack) {
        if (!_input.isClosed) _input.addError(error, stack);
        destroy();
      },
      onDone: () {
        destroy();
      },
    );
  }
  final RawSocket socket;
  late final StreamController<Uint8List> _input;
  late final _NativeSshSink _sink;
  final _done = Completer<void>();
  final _writes = Queue<Uint8List>();
  final _flushes = <Completer<void>>[];
  Future<void>? _closing;
  int _offset = 0;
  bool _stopped = false, _awaitingWrite = false;

  @override
  Stream<Uint8List> get stream => _input.stream;
  @override
  StreamSink<List<int>> get sink => _sink;
  @override
  Future<void> get done => _done.future;

  void _event(RawSocketEvent event) {
    if (_stopped) return;
    try {
      if (event == RawSocketEvent.read) {
        final bytes = socket.read();
        if (bytes != null && !_input.isClosed) _input.add(bytes);
      } else if (event == RawSocketEvent.write) {
        // Windows writes can consume the whole buffer before the OS completes
        // them. Only the next write event acknowledges that pending write.
        _awaitingWrite = false;
        if (_writes.isNotEmpty && _offset == _writes.first.length) {
          _writes.removeFirst();
          _offset = 0;
        }
        _pump();
      } else if (event == RawSocketEvent.readClosed) {
        socket.readEventsEnabled = false;
        if (!_input.isClosed) _input.close().ignore();
      } else if (event == RawSocketEvent.closed) {
        destroy();
      }
    } catch (error, stack) {
      if (!_input.isClosed) _input.addError(error, stack);
      destroy();
    }
  }

  void _add(List<int> bytes) {
    if (_stopped) throw const WorkCancelled();
    if (bytes.isEmpty) return;
    _writes.add(Uint8List.fromList(bytes));
    _pump();
  }

  void _pump() {
    if (_stopped || _awaitingWrite) return;
    if (_writes.isEmpty) {
      for (final waiter in _flushes) {
        waiter.complete();
      }
      _flushes.clear();
      return;
    }
    final bytes = _writes.first;
    final written = socket.write(bytes, _offset, bytes.length - _offset);
    _offset += written;
    // Keep the entire backing store until the next write event or confirmed close.
    _awaitingWrite = true;
    socket.writeEventsEnabled = true;
  }

  @override
  Future<void> flush() {
    if (_stopped) return Future.error(const WorkCancelled());
    if (_writes.isEmpty && !_awaitingWrite) return Future<void>.value();
    final waiter = Completer<void>();
    _flushes.add(waiter);
    return waiter.future;
  }

  @override
  Future<void> close() {
    if (_done.isCompleted) return _done.future;
    if (!_stopped) {
      _stopped = true;
      for (final waiter in _flushes) {
        waiter.completeError(const WorkCancelled());
      }
      _flushes.clear();
    }
    return _closing ??= _close();
  }

  Future<void> _close() async {
    try {
      await Future<RawSocket>.sync(socket.close);
      _writes.clear();
      if (!_input.isClosed) _input.close().ignore();
      _done.complete();
    } catch (_) {
      throw const OperationFailure(
        FailureCode.cleanupRequired,
        retryable: true,
        reason: FailureReason.connectionCleanup,
      );
    } finally {
      _closing = null;
    }
  }

  @override
  void destroy() => close().ignore();
}

final class _NativeSshSink implements StreamSink<List<int>> {
  _NativeSshSink(this.owner);
  final NativeSshSocket owner;
  @override
  void add(List<int> data) => owner._add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) => owner.destroy();
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final bytes in stream) {
      add(bytes);
      await owner.flush();
    }
  }

  @override
  Future<void> close() => owner.close();
  @override
  Future<void> get done => owner.done;
}
