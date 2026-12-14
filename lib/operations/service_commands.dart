import 'dart:convert';
import 'dart:typed_data';

import 'operation_store.dart';

/// The only variable in the remote command must be one validated unit token.
abstract final class ServiceCommands {
  static const pattern = r'^[A-Za-z0-9_][A-Za-z0-9_.@:-]*\.service$';
  static final _unit = RegExp(pattern);
  static bool valid(String unit) => unit.length <= 255 && _unit.hasMatch(unit);
  static const _prefix =
      'export LC_ALL=C SYSTEMD_COLORS=0 SYSTEMD_PAGER=cat; '
      'test "\$(uname -s)" = Linux && command -v systemctl >/dev/null 2>&1 || exit 127; '
      'exec systemctl --no-pager --no-ask-password ';
  static const list =
      '${_prefix}list-units --plain --type=service --no-legend --all';
  static String restart(String unit) {
    if (!valid(unit)) throw const OperationException('INVALID_ARGUMENT');
    return "${_prefix}restart -- '$unit'";
  }

  static String failure(int exit, String stderr) {
    if (exit == 127 ||
        stderr.contains('System has not been booted with systemd') ||
        stderr.contains(
          'Failed to connect to bus: No such file or directory',
        ) ||
        stderr.contains('unrecognized option'))
      return 'UNSUPPORTED';
    if (RegExp(
      r'(?:permission denied|access denied|interactive authentication required|authentication is required|operation not permitted)',
      caseSensitive: false,
    ).hasMatch(stderr))
      return 'PERMISSION_DENIED';
    return 'NON_ZERO_EXIT';
  }

  static List<Map<String, Object?>> parse(Uint8List bytes, String? filter) {
    final List<String> lines;
    try {
      lines = const LineSplitter().convert(utf8.decode(bytes));
    } on FormatException {
      throw const OperationException('INVALID_RESPONSE');
    }
    final result = <Map<String, Object?>>[];
    final seen = <String>{};
    final columns = RegExp(
      r'^([^\s]+)\s+([A-Za-z0-9_-]+)\s+([A-Za-z0-9_-]+)\s+([A-Za-z0-9_-]+)(?:\s|$)',
    );
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final m = columns.firstMatch(line.trimLeft());
      if (m == null) throw const OperationException('INVALID_RESPONSE');
      final name = m[1]!;
      if (!valid(name) || filter != null && filter != name) continue;
      if (!seen.add(name) || [2, 3, 4].any((n) => m[n]!.length > 255))
        throw const OperationException('INVALID_RESPONSE');
      result.add({'unit': name, 'load': m[2], 'active': m[3], 'sub': m[4]});
    }
    result.sort((a, b) => (a['unit'] as String).compareTo(b['unit'] as String));
    return result;
  }
}
