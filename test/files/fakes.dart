import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/files/local_file_port.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/sftp_port.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/runtime/update_activity.dart';
import 'package:serverdeck/operations/command_port.dart';
import 'package:serverdeck/operations/file_port.dart';
import 'package:serverdeck/software/software_models.dart';

import '../fixtures/feature_harness.dart' show FeatureClock;

Future<void> tick() => Future<void>.delayed(Duration.zero);

String fileId(int n) =>
    '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';
ProfileView testProfile({
  int revision = 1,
  String host = 'example.com',
  String user = 'ops',
  int id = 2,
}) => ProfileView(
  profileId: fileId(id),
  revision: revision,
  connectionRevision: 1,
  displayName: 'Host $revision',
  host: host,
  port: 22,
  username: user,
  authKind: AuthKind.password,
  hasCredential: true,
  endpointId: fileId(3),
);

final class TestFiles implements CommandPort {
  TestFiles(this.client);
  final SftpClient client;
  final actors = ActorAuthority(fileId(1));
  final clock = FeatureClock();
  final changes = StreamController<void>.broadcast(sync: true);
  ProfileView profile = testProfile();
  SoftwareCardView? card;
  String? session = fileId(4);
  McpActor? agent;
  bool allowed = true, available = true, delayRetire = false;
  int next = 100;
  String newId() => fileId(next++);
  final leases = <TestLease>[];
  TestLease get current => leases.last;
  Completer<void>? ready;
  void changed() => changes.add(null);
  final local = TestLocal();
  final updates = UpdateActivity();
  bool running = true;
  FilesOwner owner({
    bool android = false,
    Future<Duration> Function()? pickerClock,
  }) => FilesOwner(
    pickerClock: pickerClock,
    sources: FileSources(
      actor: actors.ui,
      port: this,
      admitted: () => running,
      session: (_) => session,
      matches: (p) =>
          p.profileId == profile.profileId &&
          p.revision == profile.revision &&
          p.connectionRevision == profile.connectionRevision,
      getCard: (_) async => card,
      card: (_) => card,
      changes: [changes.stream],
    ),
    android: android,
    local: local,
    newId: newId,
    now: clock.monotonic,
    schedule: clock.schedule,
    updateActivity: android ? null : updates,
  );
  @override
  CommandBinding bindCommand(Actor actor, String profileId) {
    final id = session;
    void check() {
      if (!allowed || actor != actors.ui && actor != agent)
        throw const FileIssue('REVOKED');
      if (session == null || id != session || profile.profileId != profileId)
        throw const FileIssue('NOT_CONNECTED');
    }

    check();
    return CommandBinding(
      check: check,
      available: () => available,
      start: (_, _, _) => throw StateError('unexpected command'),
      startFiles: (guard) {
        check();
        guard();
        final lease = TestLease(client, guard, delayRetire, ready);
        leases.add(lease);
        return lease;
      },
    );
  }
}

final class TestLease implements FileLease {
  TestLease(this.client, this.guard, this.delayRetire, this.open);
  final SftpClient client;
  final void Function() guard;
  final bool delayRetire;
  final Completer<void>? open;
  final _retired = Completer<void>();
  int aborts = 0, commits = 0;
  @override
  Future<SftpClient> get ready async {
    await open?.future;
    return client;
  }

  @override
  Future<void> get retired => _retired.future;
  @override
  bool get isRetired => _retired.isCompleted;
  @override
  void Function()? onDataCommit;
  void send() {
    guard();
    commits++;
    onDataCommit?.call();
  }

  void release() {
    if (!isRetired) _retired.complete();
  }

  @override
  void abort() {
    aborts++;
    if (!delayRetire) release();
  }
}

final class TestLocal implements LocalFilePort {
  final events = <String>[];
  final out = BytesBuilder();
  Uint8List input = Uint8List(0);
  Completer<void>? choosing, closing, writing;
  bool unknown = false, cancelPick = false;
  String documentName = 'test.txt';
  int? verified;
  String? verifyFailure, finishFailure, writeFailure;
  void Function()? beforeWrite;
  @override
  Future<LocalSelection?> pick(String id, {required bool upload}) async {
    events.add('pick');
    await choosing?.future;
    if (cancelPick) return null;
    return LocalSelection(
      '00000000000000000000000000000001',
      documentName,
      upload && !unknown ? input.length : null,
    );
  }

  @override
  Future<int?> verifySource(String id, String token) async {
    events.add('verify');
    if (verifyFailure != null) throw FileIssue(verifyFailure!);
    return verified ?? (unknown ? null : input.length);
  }

  @override
  Future<Uint8List?> read(
    String id,
    String token,
    int offset,
    int count,
  ) async {
    events.add('read');
    if (offset >= input.length) return null;
    return input.sublist(offset, (offset + count).clamp(0, input.length));
  }

  @override
  Future<void> write(
    String id,
    String token,
    int offset,
    Uint8List bytes,
  ) async {
    events.add('write');
    beforeWrite?.call();
    await writing?.future;
    if (writeFailure != null) throw FileIssue(writeFailure!);
    expectSync(out.length, offset);
    out.add(bytes);
  }

  @override
  Future<void> finish(String id, String token) async {
    events.add('finish');
    await closing?.future;
    if (finishFailure != null) throw FileIssue(finishFailure!);
  }

  @override
  Future<void> cancel(String id) async {
    events.add('cancel');
  }
}
