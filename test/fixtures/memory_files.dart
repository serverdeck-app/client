import 'dart:async';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/operations/file_port.dart';

final class MemoryFiles extends Fake implements SftpClient {
  final files = <String, Uint8List>{};
  final links = <String>{};
  bool denied = false, replace = true, lose = false, collide = false;
  int starts = 0, renames = 0;
  String? lastTemp;
  bool disappearOnOpen = false;
  Completer<void>? delay;
  void Function()? beforeRename;
  late MemoryLease lease;
  FileLease start(void Function() guard) {
    starts++;
    guard();
    return lease = MemoryLease(this, guard);
  }

  @override
  Future<SftpHandsake> get handshake async =>
      SftpHandsake(3, {if (replace) 'posix-rename@openssh.com': '1'});
  @override
  Future<SftpFileAttrs> stat(String path, {bool followLink = true}) async {
    expect(followLink, false);
    if (denied) throw SftpStatusError(3, 'hidden');
    if (links.contains(path))
      return SftpFileAttrs(mode: const SftpFileMode.value(0xa180));
    if (!files.containsKey(path)) throw SftpStatusError(2, 'missing');
    return SftpFileAttrs(
      size: files[path]!.length,
      mode: const SftpFileMode.value(0x8180),
    );
  }

  @override
  Future<SftpFile> open(
    String path, {
    SftpFileOpenMode mode = SftpFileOpenMode.read,
    SftpFileAttrs? attrs,
  }) async {
    if (mode.flag == 1 && disappearOnOpen) {
      files.remove(path);
      throw SftpStatusError(2, 'gone');
    }
    if (mode.flag != 1) {
      expect(mode.flag, 42);
      expect(attrs!.mode!.value, 0x180);
      lastTemp = path;
      if (collide) files[path] = Uint8List(3);
      if (files.containsKey(path)) throw SftpStatusError(4, 'exists');
      files[path] = Uint8List(0);
    }
    return _Handle(this, path);
  }

  @override
  Future<void> remove(String path) async {
    files.remove(path);
  }

  @override
  Future<void> renamePosix(String oldPath, String newPath) =>
      _rename(oldPath, newPath, true);
  @override
  Future<void> renameNoReplace(String oldPath, String newPath) =>
      _rename(oldPath, newPath, false);
  Future<void> _rename(String from, String to, bool replacing) async {
    final current = lease;
    final wait = delay;
    if (wait != null) await wait.future;
    current.guard();
    current.onDataCommit?.call();
    renames++;
    if (!replacing && files.containsKey(to)) throw SftpStatusError(4, 'exists');
    files[to] = files.remove(from)!;
    if (lose) throw SftpAbortError('lost');
  }
}

final class MemoryLease implements FileLease {
  MemoryLease(this.client, this.guard);
  final MemoryFiles client;
  final void Function() guard;
  final done = Completer<void>();
  @override
  Future<SftpClient> get ready async => client;
  @override
  bool get isRetired => done.isCompleted;
  @override
  Future<void> get retired => done.future;
  @override
  void Function()? onDataCommit;
  @override
  void abort() {
    if (!isRetired) done.complete();
  }
}

final class _Handle extends Fake implements SftpFile {
  _Handle(this.store, this.path);
  final MemoryFiles store;
  final String path;
  @override
  Future<SftpFileAttrs> stat() => store.stat(path, followLink: false);
  @override
  Future<Uint8List?> readChunk(int length, [int offset = 0]) async {
    final data = store.files[path]!;
    if (offset >= data.length) return null;
    return data.sublist(offset, (offset + length).clamp(0, data.length));
  }

  @override
  Future<void> writeBytes(
    Uint8List data, {
    int offset = 0,
    int chunkSize = 16384,
    int maxPendingRequests = 1,
  }) async {
    store.files[path] = Uint8List.fromList(data);
  }

  @override
  Future<void> close() async {
    if (path == store.lastTemp) store.beforeRename?.call();
  }
}
