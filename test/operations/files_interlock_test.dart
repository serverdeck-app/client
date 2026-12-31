import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/write_access.dart';
import 'package:serverdeck/operations/operation_owner.dart';
import 'package:serverdeck/operations/operation_store.dart';

import '../files/fakes.dart';
import '../files/test_server.dart';
import '../fixtures/command_port.dart';
import '../fixtures/feature_harness.dart';
import '../fixtures/operation_ports.dart';

void main() {
  Matcher issue(String code) =>
      throwsA(isA<FileIssue>().having((e) => e.code, 'code', code));

  test('Android reserves locally and ignores a repeated release', () async {
    final access = LocalFileWriteAccess();
    final first = await access.reserveFileWrite('a', () {});
    await expectLater(access.reserveFileWrite('b', () {}), issue('BUSY'));
    await first();
    final second = await access.reserveFileWrite('b', () {});
    await first();
    await expectLater(access.reserveFileWrite('a', () {}), issue('BUSY'));
    await second();
    await expectLater(
      access.reserveFileWrite('a', () => throw const FileIssue('STALE')),
      issue('STALE'),
    );
    final release = await access.reserveFileWrite('a', () {});
    await release();
  });

  group('desktop UI and files.write', () {
    late FeatureHarness h;
    late String profile;
    late McpActor actor;
    late FakeCommands port;
    late OperationOwner commands;
    late TestServer server;
    late TestFiles host;
    late FilesOwner files;
    late List<TestLease> agentLeases;
    Future<Uint8List> copy(Uint8List bytes, String purpose) async =>
        Uint8List.fromList(bytes);

    setUp(() async {
      h = FeatureHarness(
        onClientInvalidated: (id) => commands.invalidateClient(id),
      );
      profile = await h.create();
      server = TestServer();
      host = server.host;
      host.profile = (await h.operations.getProfile(
        h.actors.ui,
        profile,
      )).value!.profile;
      host.local.input = Uint8List.fromList([42]);
      agentLeases = [];
      port = FakeCommands()
        ..startFiles = (guard) {
          guard();
          // Both writers see the same synthetic directory and commit boundary.
          final lease = TestLease(server, guard, host.delayRetire, null);
          host.leases.add(lease);
          agentLeases.add(lease);
          return lease;
        };
      final store = OperationStore(
        repository: h.repository,
        utcNow: host.clock.now,
        newId: h.newId,
        protect: copy,
        unprotect: copy,
      );
      await store.initialize();
      commands = OperationOwner(
        store: store,
        port: port,
        state: h.state,
        actors: h.actors,
        now: host.clock.monotonic,
        schedule: host.clock.schedule,
      );
      actor = h.actors.mcp(
        clientId: await issueOperationGrant(h),
        grantVersion: 1,
      );
      files = host.owner()..writes = commands;
      expect((await files.enter(host.profile)).outcome, FileOutcome.ok);
    });

    tearDown(() async {
      await commands.stopAdmission();
      files.cancel();
      if (server.ack?.isCompleted == false) server.ack!.complete();
      for (final lease in host.leases) {
        lease.release();
      }
      for (final channel in port.channels) {
        channel.abort();
      }
      await files.dispose();
      await host.changes.close();
      await commands.cancelPending();
      await commands.drain();
      await commands.dispose();
      commands.store.dispose();
      await h.dispose();
    });

    Future<String> write(String key, {String? target, String data = 'AQ=='}) =>
        commands.writeFile(actor, target ?? profile, {
          'path': '/home/agent',
          'expectedTag': null,
          'data': data,
        }, key);

    Future<FileResult> upload() async {
      final result = files.upload();
      await tick();
      files.confirm(files.prompt!, name: 'local');
      return result;
    }

    test(
      'earlier queued, running and retiring writes block another path',
      () async {
        port.available = false;
        final registration = write('earlier');
        // The UI request races the still uncommitted registration.
        await expectLater(
          commands.reserveFileWrite(profile, () {}),
          issue('BUSY'),
        );
        final id = await registration;
        await tick();
        expect(commands.read(actor, id).state, 'queued');
        expect((await upload()).issue, 'BUSY');
        expect(host.leases, hasLength(1)); // Initial directory only.
        expect(host.local.events, ['pick', 'verify', 'cancel']);

        port.available = true;
        host.delayRetire = true;
        server.ack = Completer<void>();
        host.clock.advance(const Duration(milliseconds: 100));
        await tick();
        expect(commands.read(actor, id).state, 'running');
        expect((await upload()).issue, 'BUSY');
        expect(host.leases, hasLength(2));
        server.ack!.complete();
        await tick();
        expect(commands.read(actor, id).state, 'completed');
        expect(agentLeases.single.isRetired, isFalse);
        host.clock.advance(const Duration(seconds: 5));
        expect((await upload()).issue, 'BUSY');
        expect(host.leases, hasLength(2));

        host.delayRetire = false;
        agentLeases.single.release();
        await tick();
        expect((await upload()).outcome, FileOutcome.ok);
        expect(server.files['/home/agent'], [1]);
        expect(server.files['/home/local'], [42]);
      },
    );

    test('later writes resume in order only after UI retirement', () async {
      host.delayRetire = true;
      server.ack = Completer<void>();
      final pending = upload();
      await tick();
      expect(server.applied, 1);
      final ui = host.current;
      final first = await write('first');
      final second = await write('second', data: 'Ag==');
      await tick();
      expect(commands.read(actor, first).state, 'queued');
      expect(commands.read(actor, second).state, 'queued');
      expect(agentLeases, isEmpty);
      server.ack!.complete();
      expect((await pending).outcome, FileOutcome.ok);
      host.clock.advance(const Duration(seconds: 5));
      await tick();
      expect(files.waitingForRelease, isTrue);
      expect(agentLeases, isEmpty);

      ui.release();
      await tick();
      expect(commands.read(actor, first).state, 'completed');
      expect(commands.read(actor, second).state, 'queued');
      expect(server.files['/home/agent'], [1]);
      host.delayRetire = false;
      agentLeases.single.release();
      await tick();
      expect(commands.read(actor, second).reason, 'REVISION_CONFLICT');
      expect(agentLeases, hasLength(2));
      expect(server.applied, 2);
    });

    test(
      'cancelled UI publication holds the profile until retirement',
      () async {
        host.delayRetire = true;
        server.ack = Completer<void>();
        final pending = files.upload();
        await tick();
        files.confirm(files.prompt!, name: 'agent');
        await tick();
        expect(server.files['/home/agent'], [42]);
        final ui = host.current;
        final id = await write('collision');
        files.cancel();
        expect((await pending).outcome, FileOutcome.unknown);
        expect(commands.read(actor, id).state, 'queued');
        expect(agentLeases, isEmpty);
        host.delayRetire = false;
        ui.release();
        await tick();
        expect(commands.read(actor, id).reason, 'REVISION_CONFLICT');
        server.ack!.complete();
        await tick();
        expect(files.result!.outcome, FileOutcome.unknown);
        expect(server.applied, 1);
        expect(server.files['/home/agent'], [42]);
      },
    );

    test('waiting behind UI consumes the ordinary MCP deadline', () async {
      host.delayRetire = true;
      expect((await upload()).outcome, FileOutcome.ok);
      final ui = host.current;
      final id = await write('expires');
      host.clock.advance(const Duration(milliseconds: 59999));
      await tick();
      expect(commands.read(actor, id).state, 'queued');
      host.clock.advance(const Duration(milliseconds: 1));
      await tick();
      final row = commands.read(actor, id);
      expect(row.state, 'cancelled');
      expect(row.reason, 'TIMEOUT');
      expect(row.durationMs, 60000);
      ui.release();
      await tick();
      expect(agentLeases, isEmpty);
      expect(server.files.keys, ['/home/local']);
    });

    test(
      'same-profile shell and another profile on the host can run',
      () async {
        final other = await h.create();
        final release = await commands.reserveFileWrite(profile, () {});
        final shell = await commands.execute(
          actor,
          profileId: profile,
          command: 'hostname',
        );
        final id = await write('other', target: other);
        await tick();
        expect(commands.read(actor, id).state, 'completed');
        expect(port.channels.single.command, 'hostname');
        port.channels.single.finish(exit: 0);
        await tick();
        expect(commands.read(actor, shell).state, 'completed');
        await release();
      },
    );

    test('revocation cancels the queued write without revoking UI', () async {
      server.ack = Completer<void>();
      final create = files.mkdir();
      files.confirm(files.prompt!, name: 'next');
      await tick();
      expect(server.applied, 1);
      final id = await write('revoked');
      await h.grants.revoke(h.actors.ui, actor.clientId, confirmed: true);
      await tick();
      expect(commands.read(h.actors.ui, id).state, 'cancelled');
      server.ack!.complete();
      expect((await create).outcome, FileOutcome.ok);
      await tick();
      expect(agentLeases, isEmpty);
    });

    test('a stale guard and shutdown prevent new UI reservations', () async {
      final pending = commands.reserveFileWrite(
        profile,
        () => throw const FileIssue('STALE'),
      );
      await expectLater(pending, issue('STALE'));
      final release = await commands.reserveFileWrite(profile, () {});
      await release();
      await commands.stopAdmission();
      await expectLater(
        commands.reserveFileWrite(profile, () {}),
        issue('SHUTTING_DOWN'),
      );
    });
  });
}
