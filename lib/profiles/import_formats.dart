import 'dart:convert';
import 'dart:typed_data';

import '../domain/models.dart';
import '../runtime/catalog_import_read.dart';
import '../runtime/owned_work.dart';
import '../runtime/platform_ports.dart';
import 'credential_input.dart';

export '../runtime/platform_ports.dart' show ImportFailure, ImportFailureKind;

/// A fresh, self-contained selection. No file path or registry key is part of
/// a candidate, a failure, or the state retained for confirming an import.
Future<List<ImportCandidate>?> readImportCandidates(
  PlatformCatalogImportPort port,
  CatalogImportSource source,
  WorkCancellation cancellation,
) async {
  CatalogImportInput? input;
  try {
    if (cancellation.isCancelled) return null;
    if (source == CatalogImportSource.putty && !port.supportsPutty) {
      throw const ImportFailure(ImportFailureKind.unsupported);
    }
    input = await boundedCatalogRead(
      cancellation,
      (token) => port.readCatalogImport(source, token),
      waitingForPicker: source != CatalogImportSource.putty,
    );
    if (input == null || cancellation.isCancelled) return null;
    return switch (input) {
      CatalogImportFile() => parseImportFile(source, input.bytes),
      CatalogPuttyInput() when source == CatalogImportSource.putty =>
        parsePuttySessions(input.sessions),
      _ => throw const ImportFailure(ImportFailureKind.read),
    };
  } catch (error) {
    if (cancellation.isCancelled) return null;
    if (error is ImportFailure) rethrow;
    throw const ImportFailure(ImportFailureKind.read);
  } finally {
    input?.dispose();
  }
}

final class ImportCandidate {
  const ImportCandidate({
    required this.sourceIndex,
    required this.displayName,
    required this.host,
    this.port,
    this.username,
    this.warnings = const [],
    this.errors = const [],
  });
  final int sourceIndex;
  final String displayName, host;
  String get normalizedHost => host.isEmpty ? '' : normalizeHost(host);
  final int? port;
  final String? username;
  final List<ImportDiagnostic> warnings, errors;
}

enum ImportField {
  displayName('Имя'),
  host('Адрес'),
  port('Порт'),
  username('Пользователь'),
  ssh('Параметры SSH'),
  protocol('Протокол'),
  proxy('Прокси'),
  family('Семейство адресов'),
  logHost('Имя узла для проверки'),
  preConnect('Команда перед подключением');

  const ImportField(this.label);
  final String label;
}

enum ImportReason {
  invalid('недопустимое значение'),
  literal('нужно одно непустое значение без подстановок'),
  unsupported('неподдерживаемая настройка подключения'),
  chooseLogin('выберите способ входа вручную'),
  direct('перенесены только реквизиты прямого подключения');

  const ImportReason(this.label);
  final String label;
}

final class ImportDiagnostic {
  const ImportDiagnostic(this.sourceIndex, this.field, this.reason);
  final int sourceIndex;
  final ImportField field;
  final ImportReason reason;
  String get message => '№$sourceIndex. ${field.label} — ${reason.label}.';
}

typedef _Issue = (ImportField, ImportReason);
final _forbidden = RegExp(r'[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]', unicode: true);
final _digits = RegExp(r'^[0-9]{1,5}$');

ImportCandidate _candidate(
  int index,
  String? name,
  String? host,
  String? port,
  String? user, {
  Iterable<_Issue> issues = const [],
  bool identity = false,
  bool putty = false,
}) {
  final errors = issues.toSet();

  T? checked<T>(ImportField field, String? value, T Function(String) validate) {
    if (value != null && !_forbidden.hasMatch(value)) {
      try {
        return validate(value);
      } on OperationFailure {
        // Only the field and the fixed reason cross the preview boundary.
      }
    }
    errors.add((field, ImportReason.invalid));
    return null;
  }

  final displayName = checked(
    ImportField.displayName,
    name,
    validateDisplayName,
  );
  final address = checked(ImportField.host, host, normalizeHost);
  final login = user == null
      ? null
      : checked(ImportField.username, user, validateUsername);
  final number = port == null
      ? null
      : checked(
          ImportField.port,
          port,
          (s) => validatePort(_digits.hasMatch(s) ? int.parse(s) : 0),
        );
  return ImportCandidate(
    sourceIndex: index,
    displayName: displayName ?? '',
    host: address == null ? '' : host!,
    port: number,
    username: login,
    errors: List.unmodifiable(
      errors.map((issue) => ImportDiagnostic(index, issue.$1, issue.$2)),
    ),
    warnings: List.unmodifiable([
      if (identity)
        ImportDiagnostic(index, ImportField.ssh, ImportReason.chooseLogin),
      if (putty && errors.isEmpty)
        ImportDiagnostic(index, ImportField.ssh, ImportReason.direct),
    ]),
  );
}

List<ImportCandidate> parsePuttySessions(List<PuttySession> sessions) {
  if (sessions.length > CatalogImportInput.maxRows)
    throw const ImportFailure(ImportFailureKind.rows);
  final rows = <ImportCandidate>[];
  for (final session in sessions) {
    rows.add(
      _candidate(
        rows.length + 1,
        session.displayName,
        session.host,
        session.port?.toString(),
        session.username == '' ? null : session.username,
        putty: true,
        issues: [
          if (session.port == null) (ImportField.port, ImportReason.invalid),
          if (session.username == null)
            (ImportField.username, ImportReason.invalid),
          if (session.protocol != 'ssh')
            (ImportField.protocol, ImportReason.unsupported),
          if (session.proxyMethod != 0)
            (ImportField.proxy, ImportReason.unsupported),
          if (session.addressFamily != 0)
            (ImportField.family, ImportReason.unsupported),
          if (!session.logHostEmpty)
            (ImportField.logHost, ImportReason.unsupported),
          if (!session.preConnectEmpty)
            (ImportField.preConnect, ImportReason.unsupported),
        ],
      ),
    );
  }
  return List.unmodifiable(rows);
}

typedef _Line = (int, String);

Iterable<_Line> _lines(Uint8List bytes) sync* {
  if (bytes.length > CatalogImportInput.maxBytes) {
    throw const ImportFailure(ImportFailureKind.bytes);
  }
  var start = 0, number = 1;
  for (var i = 0; i <= bytes.length; i++) {
    if (i < bytes.length) {
      final b = bytes[i];
      if (b == 0 ||
          (b == 13 && (i + 1 == bytes.length || bytes[i + 1] != 10))) {
        throw ImportFailure(ImportFailureKind.encoding, number);
      }
      if (b != 10) continue;
    }
    final end = i > start && bytes[i - 1] == 13 ? i - 1 : i;
    if (end - start > CatalogImportInput.maxLineBytes) {
      throw ImportFailure(ImportFailureKind.lineBytes, number);
    }
    // A decoder removes a BOM at the start of every slice. Only the very
    // first physical line may have one.
    if (start != 0 &&
        end - start >= 3 &&
        bytes[start] == 0xef &&
        bytes[start + 1] == 0xbb &&
        bytes[start + 2] == 0xbf) {
      throw ImportFailure(ImportFailureKind.encoding, number);
    }
    if (end > start || number == 1) {
      try {
        final value = utf8.decoder.convert(bytes, start, end);
        if (value.contains('\ufeff')) throw const FormatException();
        yield (number, value);
      } on FormatException {
        throw ImportFailure(ImportFailureKind.encoding, number);
      }
    }
    start = i + 1;
    number++;
  }
}

/// Parse atomically. Structural errors never return an earlier partial list.
List<ImportCandidate> parseImportFile(
  CatalogImportSource source,
  Uint8List bytes,
) => switch (source) {
  CatalogImportSource.openSsh => _openSsh(_lines(bytes)),
  CatalogImportSource.csv => _csv(_lines(bytes)),
  CatalogImportSource.putty => throw const ImportFailure(
    ImportFailureKind.read,
  ),
};

List<ImportCandidate> _csv(Iterable<_Line> lines) {
  final rows = <ImportCandidate>[];
  for (final (number, text) in lines) {
    if (number == 1) {
      if (text != 'displayName,host,port,username') {
        throw const ImportFailure(ImportFailureKind.header, 1);
      }
      continue;
    }
    if (rows.length >= CatalogImportInput.maxRows) {
      throw ImportFailure(ImportFailureKind.rows, number);
    }
    final error = ImportFailure(ImportFailureKind.csv, number);
    final fields = <String>[];
    var offset = 0;
    while (true) {
      if (fields.length == 4) throw error;
      if (text.startsWith('"', offset)) {
        offset++;
        final field = StringBuffer();
        while (true) {
          final quote = text.indexOf('"', offset);
          if (quote < 0) throw error;
          field.write(text.substring(offset, quote));
          offset = quote + 1;
          if (!text.startsWith('"', offset)) break;
          field.write('"');
          offset++;
        }
        fields.add(field.toString());
      } else {
        final comma = text.indexOf(',', offset);
        final end = comma < 0 ? text.length : comma;
        final field = text.substring(offset, end);
        if (field.contains('"')) throw error;
        fields.add(field);
        offset = end;
      }
      if (offset == text.length) break;
      if (text[offset++] != ',') throw error;
    }
    if (fields.length != 4) throw error;
    rows.add(
      _candidate(
        rows.length + 1,
        fields[0],
        fields[1],
        fields[2].isEmpty ? null : fields[2],
        fields[3].isEmpty ? null : fields[3],
      ),
    );
  }
  return List.unmodifiable(rows);
}

bool _space(int code) => code == 32 || code == 9;

(String, List<String>)? _directive(String text, int line) {
  final error = ImportFailure(ImportFailureKind.ssh, line);
  var i = 0;
  void spaces() {
    while (i < text.length && _space(text.codeUnitAt(i))) {
      i++;
    }
  }

  bool end() => i == text.length || text[i] == '#';
  spaces();
  if (end()) return null;
  final keyStart = i;
  while (!end() && !_space(text.codeUnitAt(i)) && text[i] != '=') {
    if (text[i] == '"' || text[i] == '\\') throw error;
    i++;
  }
  if (i == keyStart) throw error;
  final key = text.substring(keyStart, i).toLowerCase();
  if (key == 'include' || key == 'match') throw error;
  spaces();
  if (!end() && text[i] == '=') {
    i++;
    spaces();
    if (!end() && text[i] == '=') throw error;
  }
  final args = <String>[];
  while (!end()) {
    if (text[i] == '"') {
      final start = ++i;
      while (i < text.length && text[i] != '"') {
        if (text[i] == '\\') throw error;
        i++;
      }
      if (i == text.length) throw error;
      args.add(text.substring(start, i++));
      if (!end() && !_space(text.codeUnitAt(i))) throw error;
    } else {
      final start = i;
      while (!end() && !_space(text.codeUnitAt(i))) {
        if (text[i] == '"' || text[i] == '\\') throw error;
        i++;
      }
      args.add(text.substring(start, i));
    }
    spaces();
  }
  return (key, args);
}

final _alias = RegExp(r'^[A-Za-z0-9._:-]+$');
final _substitution = RegExp(r'[%$`]');

/// Keep just the first field per scope and a bounded set of issues. Folding
/// each section once avoids expanding many wildcard directives over all hosts.
final class _Options {
  final fields = <ImportField, (int, String?)>{};
  final issues = <_Issue>{};
  bool identity = false;

  void merge(_Options other) {
    identity |= other.identity;
    issues.addAll(other.issues);
    other.fields.forEach((field, value) {
      if (!fields.containsKey(field) || value.$1 < fields[field]!.$1) {
        fields[field] = value;
      }
    });
  }

  void apply(String key, List<String> args, int line) {
    if (key == 'identityfile' || key == 'identitiesonly') {
      identity = true;
      return;
    }
    final field = switch (key) {
      'hostname' => ImportField.host,
      'port' => ImportField.port,
      'user' => ImportField.username,
      _ => null,
    };
    if (field == null) {
      issues.add((ImportField.ssh, ImportReason.unsupported));
      return;
    }
    final literal =
        args.length == 1 &&
        args.single.isNotEmpty &&
        !_substitution.hasMatch(args.single);
    if (!literal) issues.add((field, ImportReason.literal));
    fields.putIfAbsent(field, () => (line, literal ? args.single : null));
  }

  ImportCandidate build(String name, int index) => _candidate(
    index,
    name,
    fields.containsKey(ImportField.host) ? fields[ImportField.host]!.$2 : name,
    fields[ImportField.port]?.$2,
    fields[ImportField.username]?.$2,
    issues: issues,
    identity: identity,
  );
}

List<ImportCandidate> _openSsh(Iterable<_Line> lines) {
  final hosts = <String, _Options>{};
  final defaults = _Options();
  var section = _Options();
  var aliases = <String>{};
  void flush() {
    if (aliases.isEmpty) {
      defaults.merge(section);
    } else {
      for (final alias in aliases) {
        hosts[alias]!.merge(section);
      }
    }
    section = _Options();
  }

  for (final (number, text) in lines) {
    final directive = _directive(text, number);
    if (directive == null) continue;
    final (key, args) = directive;
    if (key != 'host') {
      section.apply(key, args, number);
      continue;
    }
    flush();
    if (args.length == 1 && args.single == '*') {
      aliases = {};
      continue;
    }
    if (args.isEmpty || !args.every(_alias.hasMatch)) {
      throw ImportFailure(ImportFailureKind.ssh, number);
    }
    aliases = args.toSet();
    for (final alias in aliases) {
      hosts.putIfAbsent(alias, _Options.new);
      if (hosts.length > CatalogImportInput.maxRows) {
        throw ImportFailure(ImportFailureKind.rows, number);
      }
    }
  }
  flush();
  final rows = <ImportCandidate>[];
  hosts.forEach((name, options) {
    options.merge(defaults);
    rows.add(options.build(name, rows.length + 1));
  });
  return List.unmodifiable(rows);
}
