import 'dart:typed_data';

import '../domain/actor.dart';
import '../domain/app_operations.dart';
import '../domain/models.dart';
import '../runtime/owned_work.dart';

final class ConsoleInvalidation {
  const ConsoleInvalidation(this.profileId, {required this.clear});
  final String profileId;
  final bool clear;
}

abstract interface class ConsoleConnectionPort {
  Stream<ConsoleInvalidation> get consoleInvalidations;
  ConnectionView connection(String profileId);
  ConsoleConnectionBinding bindConsole(Actor actor, String profileId);
}

final class ConsoleConnectionBinding {
  const ConsoleConnectionBinding({
    required this.profileId,
    required this.connectionRevision,
    required this.sshSessionId,
    required this.fence,
    required this.check,
    required this.isTransportClosed,
    required this.open,
    required this.capacity,
  });
  final String profileId, sshSessionId;
  final ChannelCapacity Function() capacity;
  final int connectionRevision;
  final VersionFence fence;
  final void Function() check;
  final bool Function() isTransportClosed;
  final ConsoleOpening Function({
    String? path,
    required void Function(Uint8List) onData,
    required void Function() guard,
  })
  open;
}

typedef ChannelCapacity = ({int used, int limit, int closing});

abstract interface class ConsoleOpening {
  bool get channelConfirmed;
  bool get isRetired;
  Future<void> get retired;
  Future<ConsoleChannel> get opened;
  int? get exitCode;
  ConsoleOpenFailureCode? get failure;
  void cancel();
}

enum ConsoleOpenFailureCode {
  sshLocalCapacity,
  sshChannelLimit,
  sshChannelOpenTimeout,
  sshChannelOpenFailed,
  ptyDenied,
  shellDenied,
  timeout,
  cleanupRequired,
  unsupportedServer,
  networkError,
  cancelled;

  String get wire => switch (this) {
    sshLocalCapacity => 'SSH_LOCAL_CAPACITY',
    sshChannelLimit => 'SSH_CHANNEL_LIMIT',
    sshChannelOpenTimeout => 'SSH_CHANNEL_OPEN_TIMEOUT',
    sshChannelOpenFailed => 'SSH_CHANNEL_OPEN_FAILED',
    _ => name,
  };
}

final class ConsoleOpenFailure implements Exception {
  const ConsoleOpenFailure(this.code);
  final ConsoleOpenFailureCode code;
  @override
  String toString() => 'ConsoleOpenFailure(${code.name})';
}

final class ConsoleWriteOutcome {
  const ConsoleWriteOutcome(this.acceptedBytes, this.status);
  final int acceptedBytes;
  final String status;
}

abstract interface class ConsoleChannel {
  Future<void> get done;
  int? get exitCode;
  String? get failure;
  void abort();
  Future<ConsoleWriteOutcome> write(
    Uint8List bytes, {
    required void Function() guard,
    required WorkCancellation cancellation,
  });
  Future<void> resize(int columns, int rows, void Function() guard);
}

abstract interface class ConsoleSshConnection {
  ChannelCapacity get channelCapacity;
  ConsoleOpening openConsole({
    String? path,
    required void Function(Uint8List) onData,
    required void Function() guard,
  });
}
