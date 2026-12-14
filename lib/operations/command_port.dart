import 'dart:typed_data';

import '../domain/actor.dart';
import 'file_port.dart';

typedef CommandSink = void Function(Uint8List bytes, bool stderr);
typedef BeginCommand = CommandChannel Function(
  String command,
  CommandSink sink,
  void Function() guard,
);

/// Captures a single authenticated connection generation. A reconnect always
/// yields a new binding and cannot take over a previously admitted dispatch.
final class CommandBinding {
  const CommandBinding({
    required this.check,
    required this.available,
    required this.start,
    this.startFiles,
  });
  final void Function() check;
  final bool Function() available;
  final BeginCommand start;
  final FileLease Function(void Function())? startFiles;
}

abstract interface class CommandPort {
  CommandBinding bindCommand(Actor actor, String profileId);
}

abstract interface class CommandTransport {
  bool get commandSlotAvailable;
  CommandChannel startCommand(
    String command,
    CommandSink sink,
    void Function() guard,
  );
}

final class CommandEvidence {
  const CommandEvidence({
    required this.sent,
    this.exitCode,
    this.failure,
    this.fileConfirmed = false,
    this.terminated = false,
    this.truncated = false,
  });
  final bool sent, terminated, truncated, fileConfirmed;
  final String? failure;
  final int? exitCode;
}

abstract interface class CommandChannel {
  Future<CommandEvidence> get result;
  bool get sent;
  bool get isRetired;
  Future<void> get retired;
  void cancel();
  void abort();
}
