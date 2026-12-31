import 'dart:async';

import 'package:flutter/services.dart';

import 'owned_work.dart';
import 'platform_ports.dart';

/// A pending picker can be cancelled but has no deadline. The desktop port
/// enters this guard again with a fresh 30 second clock once a file is chosen.
/// A registry read has no picker, so its clock starts at the caller.
Future<CatalogImportInput?> boundedCatalogRead(
  WorkCancellation owner,
  Future<CatalogImportInput?> Function(WorkCancellation) read, {
  bool waitingForPicker = false,
}) => _guard(
  owner,
  read,
  (input) => input.dispose(),
  waitingForPicker: waitingForPicker,
);

void _wipe(Uint8List bytes) => bytes.fillRange(0, bytes.length, 0);

/// Keep key bytes outside the catalog source types and the source parsers.
/// Only the credential worker interprets the original input.
Future<Uint8List?> guardImportKey(
  WorkCancellation owner,
  Future<Uint8List?> Function(WorkCancellation) select,
) async {
  try {
    final bytes = await _guard(owner, select, _wipe, waitingForPicker: true);
    if (bytes == null) return null;
    if (owner.isCancelled || bytes.isEmpty || bytes.length > 1048576) {
      _wipe(bytes);
      if (owner.isCancelled) return null;
      throw const ImportFailure(ImportFailureKind.read);
    }
    return bytes;
  } catch (_) {
    if (owner.isCancelled) return null;
    throw PlatformException(code: 'KEY_PICKER_FAILED');
  }
}

/// The choice is a native request on Windows or a local path on Unix. A
/// cancelled picker never grants permission to start a read.
Future<Uint8List?> readSelectedImportFile<T extends Object>(
  WorkCancellation owner, {
  required Future<T?> Function() choose,
  required Future<Uint8List?> Function(T, WorkCancellation) read,
}) async {
  if (owner.isCancelled) return null;
  final selection = await choose();
  if (selection == null || owner.isCancelled) return null;
  return _guard(owner, (token) => read(selection, token), _wipe);
}

Future<T?> _guard<T extends Object>(
  WorkCancellation owner,
  Future<T?> Function(WorkCancellation) read,
  void Function(T) dispose, {
  bool waitingForPicker = false,
}) async {
  if (owner.isCancelled) return null;
  final children = <Future<void>>[];
  final token = WorkCancellation(trackCleanup: children.add);
  final result = Completer<T?>();
  // Claim the result before notifying listeners. A platform stop can also
  // close the wizard synchronously while a timeout is being delivered.
  final detach = owner.listen(() {
    if (result.isCompleted) return;
    result.complete(null);
    token.cancel();
  });
  final timer = waitingForPicker
      ? null
      : Timer(const Duration(seconds: 30), () {
          if (result.isCompleted) return;
          result.completeError(const ImportFailure(ImportFailureKind.timeout));
          token.cancel();
        });
  // The result is for the wizard. The owner drains the actual picker/read,
  // including any nested read or cancellation registered before it returns.
  Future<void> run() async {
    try {
      if (token.isCancelled) return;
      final input = await read(token);
      if (result.isCompleted) {
        if (input != null) dispose(input);
      } else {
        result.complete(input);
      }
    } catch (error) {
      if (!result.isCompleted) {
        result.completeError(
          error is ImportFailure
              ? error
              : const ImportFailure(ImportFailureKind.read),
        );
      }
    } finally {
      await Future.wait(children);
    }
  }

  try {
    // Register before calling into the platform, even if it cancels
    // synchronously or the picker starts a worker after drain has begun.
    final closed = Completer<void>();
    owner.trackCleanup?.call(closed.future);
    closed.complete(run());
    return await result.future;
  } finally {
    timer?.cancel();
    detach();
  }
}
