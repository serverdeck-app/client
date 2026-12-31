import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/models.dart';

import 'fakes.dart';
import 'test_server.dart';

void main() {
  late TestServer server;
  late TestFiles h;
  late FilesOwner owner;
  setUp(() async {
    server = TestServer();
    h = server.host;
    server.files['/home/a'] = Uint8List.fromList([97]);
    server.files['/home/existing'] = Uint8List(0);
    server.folders.add('/home/dir');
    owner = h.owner();
    await owner.enter(h.profile);
  });
  tearDown(() async {
    await owner.dispose();
  });
  Future<void> approve({String name = ''}) async {
    await tick();
    final p = owner.prompt!;
    owner.confirm(p, name: name);
    owner.confirm(p, name: name);
  }

  FileEntry find(String name) =>
      owner.directory!.entries.firstWhere((e) => e.name == name);
  test(
    'mkdir and rename file and folder, remove only confirmed target',
    () async {
      final make = owner.mkdir();
      await tick();
      for (final invalid in ['', '..', 'other/child']) {
        expect(owner.prompt!.accepts(invalid), isFalse);
      }
      await approve(name: 'test');
      expect((await make).outcome, FileOutcome.ok);
      final move = owner.rename(find('test'));
      await approve(name: 'new');
      expect((await move).outcome, FileOutcome.ok);
      final remove = owner.remove(find('new'));
      await approve();
      expect((await remove).outcome, FileOutcome.ok);
      final rename = owner.rename(find('a'));
      await approve(name: 'b');
      expect((await rename).outcome, FileOutcome.ok);
      final discard = owner.remove(find('b'));
      await approve();
      expect((await discard).outcome, FileOutcome.ok);
      expect(server.applied, 5);
      expect(server.files.keys, ['/home/existing']);
    },
  );
  test('collision preserves both files', () async {
    final move = owner.rename(find('a'));
    await approve(name: 'existing');
    expect((await move).issue, 'CONFLICT');
    expect(server.applied, 0);
    expect(server.files['/home/a'], [97]);
  });
  test('never recurse or delete a symlink', () async {
    server.files['/home/dir/.hidden'] = Uint8List(0);
    server.attrs['/home/link'] = SftpFileAttrs(
      mode: const SftpFileMode.value(0xa180),
    );
    await owner.list('/home');
    expect((await owner.remove(find('link'))).issue, 'UNSUPPORTED_TYPE');
    final remove = owner.remove(find('dir'));
    await approve();
    expect((await remove).issue, 'NOT_EMPTY');
    expect(server.applied, 0);
  });
  for (final action in ['mkdir', 'remove', 'rename']) {
    test('parent changed at $action confirmation', () async {
      final change = switch (action) {
        'mkdir' => owner.mkdir(),
        'remove' => owner.remove(find('a')),
        _ => owner.rename(find('a')),
      };
      await tick();
      server.attrs['/home'] = SftpFileAttrs(
        mode: const SftpFileMode.value(0x41c0),
        modifyTime: 10,
        userID: 11,
        groupID: 1,
      );
      await approve(name: 'b');
      expect((await change).issue, 'CONFLICT');
      expect(owner.stale, isTrue);
      expect(server.applied, 0);
    });
  }
  test('source change after decision blocks remove', () async {
    final remove = owner.remove(find('a'));
    await tick();
    server.files['/home/a'] = Uint8List(2);
    await approve();
    expect((await remove).issue, 'CONFLICT');
    expect(server.applied, 0);
  });
  test('decline and replay cannot remove', () async {
    final remove = owner.remove(find('a'));
    await tick();
    final old = owner.prompt!;
    owner.cancel();
    expect((await remove).outcome, FileOutcome.cancelled);
    owner.confirm(old);
    expect(server.applied, 0);
  });
  test('profile renamed with same session while packet delayed', () async {
    server.sending = Completer<void>();
    final remove = owner.remove(find('a'));
    await approve();
    await tick();
    h.profile = testProfile(revision: 2);
    server.sending!.complete();
    expect((await remove).issue, 'STALE');
    expect(server.applied, 0);
    expect(owner.directory, isNull);
  });
  test('cancel before send or after send, never retry unknown', () async {
    server.sending = Completer<void>();
    final remove = owner.remove(find('a'));
    await approve();
    await tick();
    owner.cancel();
    expect((await remove).outcome, FileOutcome.cancelled);
    server.sending!.complete();
    await tick();
    expect(server.applied, 0);
    server.ack = Completer<void>();
    final accepted = owner.remove(find('a'));
    await approve();
    await tick();
    expect(server.applied, 1);
    owner.cancel();
    expect((await accepted).outcome, FileOutcome.unknown);
    expect(owner.stale, isTrue);
    expect((await owner.mkdir()).issue, 'STALE');
    server.ack!.complete();
    await tick();
    expect(server.applied, 1);
  });
  test('confirmed effect survives refresh failure', () async {
    final create = owner.mkdir();
    server.onCall = (op) {
      if (op == 'dir /home') server.deny = true;
    };
    await approve(name: 'temp');
    final result = await create;
    expect(result.outcome, FileOutcome.ok);
    expect(result.refreshFailed, isTrue);
    expect(owner.stale, isTrue);
    expect(server.applied, 1);
  });
}
