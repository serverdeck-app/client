part of 'files_owner.dart';

void _size(int? size) {
  if (size == null) return;
  if (size < 0) throw const FileIssue('INVALID_RESPONSE');
  if (size > fileTransferLimit) throw const FileIssue('LIMIT');
}

extension FileTransfers on FilesOwner {
  Future<FileResult> download([FileEntry? entry]) => _run(FileAction.download, (
    work,
  ) async {
    if (entry != null) _require(entry);
    final source = entry?.path ?? _preview?.path;
    final expected = entry?.attrs ?? _preview?.attrs;
    if (source == null || expected == null || _stale)
      throw const FileIssue('STALE');
    final before = await work.connect();
    work.check();
    final initial = await inspectPath(before, source, expected: expected);
    work.check();
    if (!initial.isFile) throw const FileIssue('UNSUPPORTED_TYPE');
    if (initial.size == null) {
      work.missingSourceSize = true;
      throw const FileIssue('UNSUPPORTED');
    }
    _size(initial.size);
    work.total = initial.size;
    await work.disconnect();
    await work.ask(source, beforePick: true);
    final selection = await work.pick(upload: false);
    work.check();
    work.start(transmitting: true);
    final client = await work.connect();
    work.check();
    final attrs = await inspectPath(client, source, expected: initial);
    work.check();
    await readFileBytes(client, source, attrs, (chunk) async {
      work.stage(FilePhase.write);
      await work.writeDestination(
        () => local.write(work.id, selection.token, work.bytes, chunk),
      );
      work.progress(chunk.length);
      work.stage(FilePhase.read);
    });
    work.stage(FilePhase.closing);
    await work.writeDestination(() => local.finish(work.id, selection.token));
    work.localOpen = false;
    work.check();
    work.confirmed = true;
    work.partial = false;
  });

  Future<FileResult> upload() => _run(FileAction.upload, (work) async {
    final folder = _require();
    if (android) await work.ask(folder.path, beforePick: true);
    final selection = await work.pick(upload: true);
    work.check();
    _size(selection.size);
    work.total = selection.size;
    final name = await work.ask(
      folder.path,
      name: selection.name,
      source: selection.name,
    );
    work.check();
    final target = childPath(folder.path, name);
    final temp = childPath(folder.path, '.sd-${newId()}');
    if (temp == target) throw const FileIssue('INVALID_PATH');
    work.start(transmitting: true);
    work.stage(FilePhase.check);
    final size = await work.localCall(
      () => local.verifySource(work.id, selection.token),
    );
    work.check();
    _size(size);
    if (selection.size != null && selection.size != size)
      throw const FileIssue('CONFLICT');
    work.total = size;
    await _streamUpload(
      work,
      folder,
      target,
      temp,
      size,
      (count) => work.localCall(
        () => local.read(work.id, selection.token, work.bytes, count),
      ),
      () async {
        await work.localCall(() => local.finish(work.id, selection.token));
        work.localOpen = false;
      },
    );
  });

  Future<void> _streamUpload(
    _FileWork work,
    FileDirectory folder,
    String target,
    String temp,
    int? size,
    Future<Uint8List?> Function(int) read,
    Future<void> Function() finish,
  ) async {
    work.stage(FilePhase.check);
    await work.reserve();
    final client = await work.connect();
    work.check();
    await inspectPath(client, folder.path, expected: folder.attrs);
    await _absent(client, target);
    final prior = await inspectPath(
      client,
      folder.path,
      expected: folder.attrs,
    );
    work.stage(FilePhase.write);
    final file = await work.create(client, temp);
    late final SftpFileAttrs created, complete;
    try {
      _private(await file.stat(), 0);
      created = await inspectPath(
        client,
        folder.path,
        expected: prior,
        ownCreation: true,
      );
      while (true) {
        work.check();
        final count = work.bytes == fileTransferLimit
            ? 1
            : min(fileChunkLimit, fileTransferLimit - work.bytes);
        final data = await read(count);
        if (data == null) break;
        try {
          work.check();
          if (data.isEmpty || data.length > count)
            throw const FileIssue('INVALID_RESPONSE');
          final after = work.bytes + data.length;
          _size(after);
          if (size != null && after > size) throw const FileIssue('CONFLICT');
          await file.writeBytes(
            data,
            offset: work.bytes,
            chunkSize: fileChunkLimit,
            maxPendingRequests: 1,
          );
          work.progress(data.length);
        } finally {
          data.fillRange(0, data.length, 0);
        }
      }
      work.stage(FilePhase.closing);
      if (size != null && size != work.bytes) throw const FileIssue('CONFLICT');
      await finish();
      work.check();
      complete = await file.stat();
      _private(complete, work.bytes);
    } finally {
      await file.close();
    }
    work.check();
    await inspectPath(client, temp, expected: complete);
    await _absent(client, target);
    await inspectPath(client, folder.path, expected: created);
    await work.commit(
      client,
      folder.path,
      () => client.renameNoReplace(temp, target),
    );
  }
}

void _private(SftpFileAttrs attrs, int expected) {
  if (!attrs.isFile || attrs.size != expected)
    throw const FileIssue('CONFLICT');
  if ((attrs.mode!.value & 0xfff) != 0x180)
    throw const FileIssue('PERMISSION_DENIED');
}

extension _Destination on _FileWork {
  Future<void> writeDestination(Future<void> Function() perform) async {
    check();
    partial = true;
    try {
      await localCall(perform);
    } on FileIssue catch (error) {
      // Desktop checks the volume before exclusive creation. A rejected
      // volume or a name collision leaves no new file. SAF can already
      // have created an empty document in the picker.
      if (!owner.android &&
          bytes == 0 &&
          (error.code == 'CONFLICT' || error.code == 'UNSUPPORTED')) {
        partial = false;
        existingDestination = error.code == 'CONFLICT';
      }
      rethrow;
    }
  }
}

extension _Upload on _FileWork {
  Future<SftpFile> create(SftpClient client, String path) async {
    final channel = lease!;
    temporary = path;
    channel.onDataCommit = () {
      partial = true;
    };
    try {
      final file = await client.open(
        path,
        mode:
            SftpFileOpenMode.write |
            SftpFileOpenMode.create |
            SftpFileOpenMode.exclusive,
        attrs: SftpFileAttrs(mode: const SftpFileMode.value(0x180)),
      );
      partial = true;
      return file;
    } finally {
      // An OPEN failure can follow creation of the temporary file. Only
      // acknowledged publication clears the risk after an OPEN was sent.
      channel.onDataCommit = null;
    }
  }
}
