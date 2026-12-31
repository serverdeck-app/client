import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/src/sftp/sftp_file_attrs.dart';
import 'package:dartssh2/src/ssh_message.dart';

class SftpName {
  final String filename;

  /// Original wire value, before malformed UTF-8 replacement or BOM removal.
  final Uint8List filenameBytes;

  final String longname;

  final SftpFileAttrs attr;

  SftpName({
    required this.filename,
    Uint8List? filenameBytes,
    required this.longname,
    required this.attr,
  }) : filenameBytes = filenameBytes ?? utf8.encode(filename);

  factory SftpName.readFrom(SSHMessageReader reader) {
    // Keep only this field, not a view retaining the whole response packet.
    final bytes = Uint8List.fromList(reader.readString());
    final longname = reader.readUtf8(allowMalformed: true);
    final attr = SftpFileAttrs.readFrom(reader);
    return SftpName(
      filename: utf8.decode(bytes, allowMalformed: true),
      filenameBytes: bytes,
      longname: longname,
      attr: attr,
    );
  }

  void writeTo(SSHMessageWriter writer) {
    writer.writeString(filenameBytes);
    writer.writeUtf8(longname);
    attr.writeTo(writer);
  }

  @override
  String toString() {
    return 'SftpName(filename: $filename, longname: $longname, attr: $attr)';
  }
}
