import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

final class TestServer extends Fake implements SftpClient {
  TestServer() {
    host = TestFiles(this);
  }
  late final TestFiles host;
  final folders = <String>{'/', '/home'};
  final files = <String, Uint8List>{};
  final attrs = <String, SftpFileAttrs>{};
  final calls = <String>[];
  int version = 3;
  Completer<void>? handshakeDelay, ack, sending, beforeList, beforeRead;
  bool lose = false, deny = false, failAfterCreation = false;
  int applied = 0;
  void Function(String)? onCall;
  void note(String op) {
    host.current.guard();
    calls.add(op);
    onCall?.call(op);
  }

  @override
  Future<SftpHandsake> get handshake async {
    await handshakeDelay?.future;
    return SftpHandsake(version, {});
  }

  SftpFileAttrs attributes(String path) {
    if (attrs.containsKey(path)) return attrs[path]!;
    if (folders.contains(path))
      return SftpFileAttrs(
        mode: const SftpFileMode.value(0x41c0),
        modifyTime: 10,
        userID: 10,
        groupID: 1,
      );
    if (files.containsKey(path))
      return SftpFileAttrs(
        size: files[path]!.length,
        mode: const SftpFileMode.value(0x8180),
        modifyTime: 10,
      );
    throw SftpStatusError(2, 'sensitive reason');
  }

  @override
  Future<SftpName> absoluteName(String path) async {
    note('home');
    return SftpName(filename: '/home', longname: '', attr: attributes('/home'));
  }

  @override
  Future<SftpFileAttrs> stat(String path, {bool followLink = true}) async {
    expectSync(followLink, isFalse);
    note('lstat $path');
    return attributes(path);
  }

  @override
  Stream<List<SftpName>> readdir(String path) async* {
    note('dir $path');
    await beforeList?.future;
    if (deny) throw SftpStatusError(3, 'secret');
    final prefix = path == '/' ? '/' : '$path/';
    final entries = [
      for (final key in {...folders, ...files.keys, ...attrs.keys})
        if (key.startsWith(prefix) &&
            key.length > prefix.length &&
            !key.substring(prefix.length).contains('/'))
          SftpName(
            filename: key.substring(prefix.length),
            longname: '',
            attr: attributes(key),
          ),
    ];
    if (entries.isNotEmpty) yield entries;
  }

  @override
  Future<SftpFile> open(
    String path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
    SftpFileAttrs? attrs,
  }) async {
    note('open $path');
    if (mode.flag != 1) {
      expectSync(mode.flag, 42);
      expectSync(attrs!.mode!.value, 0x180);
      host.current.send();
      if (files.containsKey(path)) throw SftpStatusError(4, 'exists');
      files[path] = Uint8List(0);
      if (failAfterCreation)
        throw SftpStatusError(SftpStatusCode.failure, 'cannot issue handle');
    }
    return _TestHandle(this, path);
  }

  Future<void> _change(String op, void Function() effect) async {
    final lease = host.current;
    note(op);
    await sending?.future;
    lease.send();
    if (deny) throw SftpStatusError(3, 'secret');
    effect();
    applied++;
    await ack?.future;
    if (lose) throw SftpAbortError('unconfirmed');
  }

  @override
  Future<void> mkdir(String path, [SftpFileAttrs? attrs]) {
    expectSync(attrs!.mode!.value, 0x1c0);
    return _change('mkdir $path', () => folders.add(path));
  }

  @override
  Future<void> remove(String filename) =>
      _change('remove $filename', () => files.remove(filename));
  @override
  Future<void> rmdir(String dirname) =>
      _change('rmdir $dirname', () => folders.remove(dirname));
  @override
  Future<void> renameNoReplace(String oldPath, String newPath) =>
      _change('rename $newPath', () {
        if (files.containsKey(newPath) || folders.contains(newPath))
          throw SftpStatusError(4, 'exists');
        if (folders.remove(oldPath))
          folders.add(newPath);
        else
          files[newPath] = files.remove(oldPath)!;
      });
}

final class _TestHandle extends Fake implements SftpFile {
  _TestHandle(this.server, this.path);
  final TestServer server;
  final String path;
  @override
  Future<SftpFileAttrs> stat() async {
    server.note('fstat');
    if (parts.length > 0)
      return SftpFileAttrs(
        size: parts.length,
        mode: const SftpFileMode.value(0x8180),
        modifyTime: 10,
      );
    return server.attributes(path);
  }

  @override
  Future<Uint8List?> readChunk(int length, [int offset = 0]) async {
    server.note('read');
    await server.beforeRead?.future;
    final data = server.files[path]!;
    return offset >= data.length
        ? null
        : data.sublist(offset, (offset + length).clamp(0, data.length));
  }

  final parts = BytesBuilder();
  @override
  Future<void> writeBytes(
    Uint8List data, {
    int offset = 0,
    int chunkSize = 16384,
    int maxPendingRequests = 1,
  }) async {
    expectSync(data.length, inInclusiveRange(1, 16384));
    expectSync(maxPendingRequests, 1);
    expectSync(offset, parts.length);
    server.note('write');
    parts.add(data);
  }

  @override
  Future<void> close() async {
    server.note('close');
    if (parts.length > 0) server.files[path] = parts.takeBytes();
  }
}
