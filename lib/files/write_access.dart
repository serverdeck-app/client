import 'models.dart';

typedef ReleaseFileWrite = Future<void> Function();

abstract interface class FileWriteAccess {
  Future<ReleaseFileWrite> reserveFileWrite(
    String profileId,
    void Function() check,
  );
}

/// Android does not construct an MCP operation owner.
final class LocalFileWriteAccess implements FileWriteAccess {
  bool _active = false;
  @override
  Future<ReleaseFileWrite> reserveFileWrite(
    String profileId,
    void Function() check,
  ) async {
    check();
    if (_active) throw const FileIssue('BUSY');
    _active = true;
    var released = false;
    return () async {
      if (released) return;
      released = true;
      _active = false;
    };
  }
}
