import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/mutation_receipts.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/sftp_port.dart';
import 'package:serverdeck/files/local_file_port.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/write_access.dart';
import 'package:serverdeck/runtime/android_runtime.dart';
import 'package:serverdeck/runtime/feature_runtime.dart';
import 'package:serverdeck/runtime/platform_ports.dart';

import '../files/fakes.dart';
import '../connections/connection_owner_test.dart' as ssh show Harness, id;
import '../files/test_server.dart';
import '../fixtures/domain_repository.dart';

class _Mobile extends Fake
    implements PlatformSecretPort, PlatformKeyPickerPort {}

void main() {
  test(
    'desktop hiding to tray leaves accepted transfer and update fence intact',
    () async {
      final server = TestServer();
      final h = server.host;
      final owner = h.owner();
      addTearDown(owner.dispose);
      server.files['/home/a'] = Uint8List.fromList([97, 98]);
      await owner.enter(h.profile);
      h.local.writing = Completer<void>();
      final download = owner.download(owner.directory!.entries.single);
      await tick();
      owner.confirm(owner.prompt!);
      await tick();
      expect(owner.phase, FilePhase.write);
      owner.lifecycle(AppLifecycleState.inactive);
      owner.lifecycle(AppLifecycleState.hidden);
      h.clock.advance(const Duration(seconds: 4));
      expect(h.updates.blocker, isNotNull);
      expect(owner.busy, isTrue);
      expect(h.local.events, isNot(contains('cancel')));
      h.local.writing!.complete();
      expect((await download).outcome, FileOutcome.ok);
      expect(h.local.out.toBytes(), [97, 98]);
      expect(h.updates.blocker, isNull);
      expect(server.applied, 0);
    },
  );
  for (final quarantine in [true, false]) {
    test(
      'existing session denies files for ${quarantine ? 'quarantine' : 'blocked import'}',
      () async {
        final h = ssh.Harness(), id = ssh.id(1);
        addTearDown(h.dispose);
        final transport = await h.connected();
        final p = h.repository.state.profiles[id]!;
        final shown = ProfileView(
          profileId: id,
          revision: p.profileRevision,
          connectionRevision: p.connectionRevision,
          endpointId: p.endpointId,
          displayName: p.displayName,
          host: p.originalHost,
          port: p.port,
          username: p.username,
          authKind: AuthKind.password,
          hasCredential: true,
        );
        if (quarantine) {
          transport.failClose = true;
          await h.owner.disconnect(
            h.actors.ui,
            id,
            sessionId: h.owner.connection(id).sessionId!,
          );
          expect(h.owner.isQuarantined(p.endpointId), isTrue);
        } else {
          p.syncAutoBlocked = true;
          expect(h.owner.isSyncAutoBlocked(id), isTrue);
        }
        final local = TestLocal();
        final owner = FilesOwner(
          local: local,
          newId: () => fileId(33),
          sources: FileSources(
            actor: h.actors.ui,
            port: h.owner,
            admitted: () => true,
            matches: (profile) => profile.revision == p.profileRevision,
            session: (id) => h.owner.connection(id).sessionId,
            getCard: (_) async => null,
            card: (_) => null,
            changes: [h.owner.changes],
          ),
        );
        addTearDown(owner.dispose);
        final denied = await owner.enter(shown);
        expect(denied.issue, anyOf('NOT_CONNECTED', 'REVOKED'));
        expect(owner.attached, isFalse);
        expect(owner.directory, isNull);
        expect(local.events, isEmpty);
        expect(p.syncAutoBlocked, !quarantine);
        expect(h.dials, hasLength(1));
        expect(h.sessions, hasLength(1));
      },
    );
  }
  test('files capability on every platform and Android without MCP', () async {
    for (final platform in PlatformCapabilities.values) {
      expect(platform.supportsFiles, isTrue);
    }
    final platform = _Mobile();
    final runtime = FeatureRuntime.android(
      secrets: platform,
      keyPicker: platform,
      ownerEpoch: fileId(1),
      dataRoot: 'synthetic',
      repository: MemoryDomainRepository(),
      signer: ReceiptSigner(Uint8List(32)),
      isRunning: () => true,
    );
    addTearDown(runtime.dispose);
    await runtime.initialize();
    expect(runtime.capabilities.supportsMcp, isFalse);
    expect(runtime.files.writes, isA<LocalFileWriteAccess>());
    expect(runtime.files.local, isA<PlatformLocalFiles>());
    expect(runtime.files.sources.actor, same(runtime.actors.ui));
    expect(runtime.files.visible, isFalse);
    await runtime.stopAdmission();
    expect((await runtime.files.enter(testProfile())).issue, 'SHUTTING_DOWN');
  });
  testWidgets('Android receives raw states separately from monitoring', (
    tester,
  ) async {
    final s = TestServer();
    final o = s.host.owner(android: true);
    final state = AndroidFilesLifecycle(o);
    addTearDown(o.dispose);
    addTearDown(state.dispose);
    state.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(o.visible, isTrue);
    state.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(o.visible, isFalse);
    state.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(o.visible, isTrue);
  });
  test('inactive masks without cancelling, hidden clears session', () async {
    final s = TestServer(), h = s.host;
    final o = h.owner(android: true);
    addTearDown(o.dispose);
    expect((await o.enter(h.profile)).issue, 'REVOKED');
    o.lifecycle(AppLifecycleState.resumed);
    await o.enter(h.profile);
    expect(o.directory, isNotNull);
    o.lifecycle(AppLifecycleState.inactive);
    expect(o.directory, isNull);
    expect((await o.list('/')).issue, 'REVOKED');
    o.lifecycle(AppLifecycleState.resumed);
    expect(o.directory!.path, '/home');
    s.beforeList = Completer<void>();
    final open = o.list('/');
    await tick();
    o.lifecycle(AppLifecycleState.hidden);
    expect((await open).outcome, FileOutcome.cancelled);
    o.lifecycle(AppLifecycleState.resumed);
    s.beforeList!.complete();
    await tick();
    expect(o.directory, isNull);
    expect(o.attached, isFalse);
  });
}
