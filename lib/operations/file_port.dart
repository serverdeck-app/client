import 'package:dartssh2/dartssh2.dart';

abstract interface class FileLease {
  Future<SftpClient> get ready;
  Future<void> get retired;
  bool get isRetired;
  set onDataCommit(void Function()? callback);
  void abort();
}

abstract interface class FileTransport {
  FileLease startFiles(void Function() guard);
}

final class SshFileLease implements FileLease {
  SshFileLease(this.operation);
  final SSHOwnedSftp operation;
  @override
  Future<SftpClient> get ready => operation.ready;
  @override
  Future<void> get retired => operation.retired;
  @override
  bool get isRetired => operation.isRetired;
  @override
  set onDataCommit(void Function()? callback) =>
      operation.onDataCommit = callback;
  @override
  void abort() => operation.abort();
}
