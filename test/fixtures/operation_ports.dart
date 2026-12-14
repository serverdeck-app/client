import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:serverdeck/mcp/pipe_adapter.dart';
import 'package:serverdeck/runtime/native_platform.dart';

import 'feature_harness.dart';

/// Synthetic owner, monotonic clock and fake credential transport shared with
/// existing grant tests. Never reads an installed grant or starts the client.
Future<String> issueOperationGrant(FeatureHarness harness) async {
  final id = (await harness.grants.issue(
    harness.actors.ui,
    'Fixture',
    confirmed: true,
  )).clientId;
  await harness.grants.setEnabled(harness.actors.ui, true);
  return id;
}

Map<String, dynamic> operationRegistry() =>
    jsonDecode(File('assets/mcp/tools.json').readAsStringSync())
        as Map<String, dynamic>;

final class PipePort implements McpPipePort {
  final controller = StreamController<PlatformEvent>.broadcast();
  final output = <String, List<Map<String, dynamic>>>{}, closed = <String>[];
  Completer<void>? holdClose;
  final heldWrites = <String, Completer<void>>{};
  bool published = false;
  int sequence = 0;
  @override
  Stream<PlatformEvent> get events => controller.stream;
  void event(
    String epoch,
    String type,
    String id, [
    Map<String, Object?> extra = const {},
  ]) => controller.add(
    PlatformEvent(epoch, ++sequence, type, {'channelId': id, ...extra}),
  );
  @override
  Future<void> publish() async {
    published = true;
  }

  @override
  Future<void> remove() async {
    published = false;
  }

  @override
  Future<void> send(String id, String frame) async {
    await heldWrites[id]?.future;
    output
        .putIfAbsent(id, () => [])
        .add(jsonDecode(frame) as Map<String, dynamic>);
  }

  @override
  Future<void> close(String id) async {
    closed.add(id);
    await holdClose?.future;
  }

  @override
  Future<void> acknowledge(String id) async {}

  @override
  Future<void> writeGrant(String id, int version, Uint8List bytes) async {}
  @override
  Future<void> deleteGrant(String id) async {}
}
