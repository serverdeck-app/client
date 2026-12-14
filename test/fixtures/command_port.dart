import 'dart:async';

import 'package:serverdeck/operations/file_port.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/operations/command_port.dart';

final class FakeCommands implements CommandPort {
  void Function()? checkBinding;
  FileLease Function(void Function())? startFiles;
  bool available = true, deferSend = false;
  final channels = <FakeCommand>[];
  @override
  CommandBinding bindCommand(Actor actor, String profileId) => CommandBinding(
    startFiles: startFiles,
    check: () => checkBinding?.call(),
    available: () => available,
    start: (command, sink, guard) {
      guard();
      final channel = FakeCommand(command, sink, guard, !deferSend);
      channels.add(channel);
      return channel;
    },
  );
}

final class FakeCommand implements CommandChannel {
  FakeCommand(this.command, this.sink, this.guard, this.sent);
  final void Function() guard;
  final String command;
  final CommandSink sink;
  final evidence = Completer<CommandEvidence>();
  final closed = Completer<void>();
  int stops = 0;
  @override
  bool sent;
  @override
  Future<CommandEvidence> get result => evidence.future;
  @override
  Future<void> get retired => closed.future;
  @override
  bool get isRetired => closed.isCompleted;
  @override
  void cancel() {
    stops++;
  }

  @override
  void abort() => finish(retire: retireOnAbort);
  bool retireOnAbort = true;
  void finish({
    int? exit,
    String? failure,
    bool retire = true,
    bool terminated = false,
    bool truncated = false,
  }) {
    if (!evidence.isCompleted)
      evidence.complete(
        CommandEvidence(
          sent: sent,
          failure: failure,
          exitCode: exit,
          terminated: terminated,
          truncated: truncated,
        ),
      );
    if (retire && !isRetired) closed.complete();
  }
}
