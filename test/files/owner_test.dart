import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/runtime/update_activity.dart';

import 'test_server.dart';
import 'fakes.dart';

void main() {
  late TestServer server;
  late TestFiles h;
  late FilesOwner owner;
  setUp(() {
    server = TestServer();
    h = server.host;
    owner = h.owner();
  });
  tearDown(() async {
    for (final l in h.leases) {
      l.release();
    }
    await owner.dispose();
    await h.changes.close();
  });
  test('open home with only a live session, no implicit reconnect', () async {
    h.session = null;
    expect((await owner.enter(h.profile)).issue, 'NOT_CONNECTED');
    h.session = fileId(5);
    h.changed();
    expect(h.leases, isEmpty);
    expect((await owner.enter(h.profile)).outcome, FileOutcome.ok);
    expect(owner.directory!.path, '/home');
    expect(h.current.aborts, 1);
    expect(h.updates.blocker, isNull);
    h.session = fileId(6);
    h.changed();
    expect(owner.directory, isNull);
    expect(h.leases, hasLength(1));
  });
  test('tenth channel busy, unsupported handshake and recovery', () async {
    h.available = false;
    expect((await owner.enter(h.profile)).issue, 'BUSY');
    expect(h.leases, isEmpty);
    h.available = true;
    server.version = 4;
    expect((await owner.enter(h.profile)).issue, 'UNSUPPORTED');
    expect(server.calls, isEmpty);
    server.version = 3;
    expect((await owner.enter(h.profile)).outcome, FileOutcome.ok);
  });
  for (final handshake in [false, true]) {
    test(
      'open budget includes handshake=$handshake and stops at five seconds',
      () async {
        final wait = Completer<void>();
        if (handshake)
          server.handshakeDelay = wait;
        else
          h.ready = wait;
        final open = owner.enter(h.profile);
        await tick();
        expect(h.updates.blocker, UpdateBlocker.data);
        h.clock.advance(const Duration(microseconds: 4999999));
        expect(h.current.aborts, 0);
        expect((await owner.enter(h.profile)).issue, 'BUSY');
        h.clock.advance(const Duration(microseconds: 1));
        expect((await open).issue, 'TIMEOUT');
        expect(h.current.aborts, 1);
        wait.complete();
        await tick();
        expect(server.calls, isEmpty);
        expect(owner.directory, isNull);
      },
    );
  }
  test('list timeout includes idle wait, late result cannot replace another generation', () async {
    final delayed = server.beforeList = Completer<void>();
    final open = owner.enter(h.profile);
    await tick();
    h.clock.advance(const Duration(seconds: 29));
    expect(h.current.aborts, 0);
    h.clock.advance(const Duration(seconds: 1));
    expect((await open).issue, 'TIMEOUT');
    server.beforeList = null;
    await owner.enter(h.profile);
    await owner.list('/');
    delayed.complete();
    await tick();
    expect(owner.directory!.path, '/');
  });
  test(
    'cancel retains physical channel, activity and busy until retired',
    () async {
      h.delayRetire = true;
      h.ready = Completer<void>();
      final open = owner.enter(h.profile);
      await tick();
      owner.cancel();
      expect((await open).outcome, FileOutcome.cancelled);
      h.clock.advance(const Duration(milliseconds: 4999));
      expect(owner.waitingForRelease, isFalse);
      h.clock.advance(const Duration(milliseconds: 1));
      expect(owner.waitingForRelease, isTrue);
      expect(h.updates.blocker, UpdateBlocker.data);
      expect((await owner.enter(h.profile)).issue, 'BUSY');
      h.current.release();
      h.ready!.complete();
      await tick();
      expect(owner.busy, isFalse);
      expect(h.updates.blocker, isNull);
    },
  );
  for (final issue in ['REVOKED', 'STALE', 'NOT_CONNECTED']) {
    test('pending packet $issue', () async {
      h.ready = Completer<void>();
      final open = owner.enter(h.profile);
      await tick();
      switch (issue) {
        case 'REVOKED':
          h.allowed = false;
        case 'STALE':
          h.profile = testProfile(revision: 2);
        case 'NOT_CONNECTED':
          h.session = fileId(9);
      }
      expect(h.current.guard, throwsA(isA<FileIssue>()));
      h.changed();
      expect((await open).issue, issue);
      h.ready!.complete();
      await tick();
      expect(server.calls, isEmpty);
      expect(owner.directory, isNull);
    });
  }
  test('scheduled restart stops admission, shutdown closes session', () async {
    h.updates.closeAdmission();
    expect((await owner.enter(h.profile)).issue, 'SHUTTING_DOWN');
    h.updates.resolveAdmission(true);
    await owner.enter(h.profile);
    await owner.stopAdmission();
    expect(owner.directory, isNull);
    expect((await owner.enter(h.profile)).issue, 'SHUTTING_DOWN');
  });
}
