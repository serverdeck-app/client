import 'package:dartssh2/dartssh2.dart';

const fileChunkLimit = 16384;
const fileTransferLimit = 67108864;
const filePreviewLimit = 1048576;

final class FileIssue implements Exception {
  const FileIssue(this.code);
  final String code;
  @override
  String toString() => 'File operation failed';
}

enum FileAction {
  list,
  preview,
  config,
  download,
  upload,
  mkdir,
  rename,
  remove,
}

enum FilePhase {
  check,
  pick,
  confirm,
  connecting,
  read,
  write,
  closing,
  publish,
  refresh,
  retiring,
}

enum FileOutcome { ok, cancelled, failed, unknown }

final class FileEntry {
  const FileEntry(this.path, this.attrs, {this.unavailableIndex});
  final String? path;
  final SftpFileAttrs attrs;
  final int? unavailableIndex;
  String? get name => path?.split('/').last;
  SftpFileType get type => attrs.mode?.type ?? SftpFileType.unknown;
  bool get available =>
      path != null &&
      switch (type) {
        SftpFileType.regularFile ||
        SftpFileType.directory ||
        SftpFileType.unknown => true,
        _ => false,
      };
}

final class FileDirectory {
  FileDirectory(this.path, this.attrs, List<FileEntry> entries)
    : entries = List.unmodifiable(entries);
  final String path;
  final SftpFileAttrs attrs;
  final List<FileEntry> entries;
}

final class FilePreview {
  const FilePreview(
    this.path,
    this.attrs, {
    this.text,
    this.bom = false,
    this.reason,
  });
  final String path;
  final SftpFileAttrs attrs;
  final String? text, reason;
  final bool bom;
  bool get canDownload =>
      attrs.size != null &&
      attrs.size! >= 0 &&
      attrs.size! <= fileTransferLimit;
}

final class FileResult {
  const FileResult(
    this.action,
    this.outcome, {
    this.issue,
    this.refreshFailed = false,
    this.partial = false,
    this.temporaryPath,
    this.documentName,
    this.redacted = false,
    this.existingDestination = false,
    this.missingSourceSize = false,
    this.localFailure = false,
    this.phase,
    this.bytes = 0,
  });
  final FileAction action;
  final FileOutcome outcome;
  final String? issue, temporaryPath, documentName;
  final bool refreshFailed, partial, redacted, existingDestination;
  final bool missingSourceSize;
  final bool localFailure;
  final FilePhase? phase;
  final int bytes;
}
