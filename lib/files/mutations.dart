part of 'files_owner.dart';

Future<void> _absent(SftpClient client, String path) async {
  try {
    await client.stat(path, followLink: false);
  } on SftpStatusError catch (e) {
    if (e.code == SftpStatusCode.noSuchFile) return;
    rethrow;
  }
  throw const FileIssue('CONFLICT');
}

extension FileChanges on FilesOwner {
  Future<FileResult> mkdir() => _mutate(FileAction.mkdir, null);
  Future<FileResult> rename(FileEntry entry) =>
      _mutate(FileAction.rename, entry);
  Future<FileResult> remove(FileEntry entry) =>
      _mutate(FileAction.remove, entry);

  Future<FileResult> _mutate(FileAction action, FileEntry? entry) => _run(
    action,
    (work) async {
      final folder = _require(entry);
      final path = entry?.path ?? folder.path;
      SftpFileAttrs? original;
      if (entry != null) {
        final check = await work.connect();
        work.check();
        original = await inspectPath(check, path, expected: entry.attrs);
        await work.disconnect();
      }
      final name = await work.ask(
        path,
        name: action == FileAction.remove ? null : entry?.name ?? '',
      );
      work.check();
      final target = action == FileAction.remove
          ? null
          : childPath(folder.path, name);
      work.start();
      await work.reserve();
      final client = await work.connect();
      work.check();
      await inspectPath(client, folder.path, expected: folder.attrs);
      if (target != null) await _absent(client, target);
      if (original != null) {
        await inspectPath(client, path, expected: original);
        if (action == FileAction.remove && original.isDirectory) {
          await requireEmpty(client, path);
          await inspectPath(client, path, expected: original);
        }
      }
      await inspectPath(client, folder.path, expected: folder.attrs);
      await work.commit(
        client,
        folder.path,
        () => switch (action) {
          FileAction.mkdir => client.mkdir(
            target!,
            SftpFileAttrs(mode: const SftpFileMode.value(0x1c0)),
          ),
          FileAction.rename => client.renameNoReplace(path, target!),
          _ => original!.isDirectory ? client.rmdir(path) : client.remove(path),
        },
      );
    },
  );
}

extension _Commit on _FileWork {
  /// Only the first committed bytes of the *target* request can make
  /// its outcome uncertain. Temporary-file creation is tracked separately.
  Future<void> commit(
    SftpClient client,
    String directory,
    Future<void> Function() change,
  ) async {
    stage(FilePhase.publish);
    final current = lease!;
    current.onDataCommit = () {
      sent = true;
    };
    try {
      await change();
      confirmed = true;
      partial = false;
      temporary = null;
    } on SftpStatusError catch (e) {
      if (_definite(e)) sent = false;
      rethrow;
    } finally {
      current.onDataCommit = null;
    }
    refreshing = true;
    stage(FilePhase.refresh);
    final next = await readDirectory(client, directory);
    check();
    owner._publishDirectory(next);
    refreshing = false;
  }
}

bool _definite(SftpStatusError error) => switch (error.code) {
  SftpStatusCode.permissionDenied ||
  SftpStatusCode.noSuchFile ||
  SftpStatusCode.failure ||
  SftpStatusCode.opUnsupported => true,
  _ => false,
};
