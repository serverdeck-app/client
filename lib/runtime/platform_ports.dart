import 'dart:typed_data';

import 'owned_work.dart';

/// Selected only by the native composition root, never by account/server input.
/// Android MVP has no desktop adapters; a false capability is not a no-op adapter.
enum PlatformCapabilities {
  windows(
    supportsFiles: true,
    supportsMcp: true,
    supportsMonitoring: true,
    supportsJournals: true,
    supportsConsole: true,
    supportsUpdates: true,
    supportsTray: true,
  ),
  unixDesktop(
    supportsFiles: true,
    supportsMcp: true,
    supportsMonitoring: true,
    supportsJournals: true,
    supportsConsole: true,
    supportsUpdates: true,
    supportsTray: true,
  ),
  android(
    supportsFiles: true,
    supportsMcp: false,
    supportsMonitoring: true,
    supportsJournals: false,
    supportsConsole: false,
    supportsUpdates: false,
    supportsTray: false,
  );

  const PlatformCapabilities({
    required this.supportsFiles,
    required this.supportsMcp,
    required this.supportsMonitoring,
    required this.supportsJournals,
    required this.supportsConsole,
    required this.supportsUpdates,
    required this.supportsTray,
  });

  final bool supportsMcp,
      supportsFiles,
      supportsMonitoring,
      supportsJournals,
      supportsConsole,
      supportsUpdates,
      supportsTray;
}

abstract interface class PlatformCapabilityPort {
  PlatformCapabilities get capabilities;
}

final class DesktopBusy implements Exception {
  const DesktopBusy();
  static void check({int? helperExit, int? lease}) {
    if (helperExit == 75 || lease == -2) throw const DesktopBusy();
  }
}

final class BundleMismatch implements Exception {
  const BundleMismatch();
}

abstract interface class AutomaticUpdatePlatform {
  Future<bool> reserveAutomaticUpdate(
    String version,
    String preparedId,
    int policyGeneration,
  );
  Future<bool> beginAutomaticShutdown();
  Future<void> cancelAutomaticUpdate({bool resumeOwner = false});
  Future<bool> recoverAutomaticShutdown();
}

/// Root-owned local protection; never exposed through public projections or MCP.
/// Inputs remain caller-owned; returned byte buffers are owned by the caller.
abstract interface class PlatformSecretPort {
  Future<Uint8List> protect(Uint8List bytes, String purpose);
  Future<Uint8List> unprotect(Uint8List bytes, String purpose);
}

abstract interface class CodedPlatformFailure implements Exception {
  String get code;
}

abstract interface class PlatformKeyPickerPort {
  /// Cancel is null. Original bytes <=1MiB; no persistent external URI/path.
  Future<Uint8List?> pickPrivateKey();
}

/// One explicit key selection for a confirmed batch. The caller owns and
/// wipes the returned original bytes. Cancel is null, including a stale plan.
abstract interface class PlatformImportKeyPort {
  Future<Uint8List?> pickImportKey(WorkCancellation cancellation);
}

enum CatalogImportSource {
  openSsh('OpenSSH'),
  csv('CSV'),
  putty('PuTTY');

  const CatalogImportSource(this.label);
  final String label;
}

abstract interface class PlatformCatalogImportPort {
  bool get supportsPutty;

  /// One explicit selection, no persistent external paths. Cancel is null.
  Future<CatalogImportInput?> readCatalogImport(
    CatalogImportSource source,
    WorkCancellation cancellation,
  );
}

sealed class CatalogImportInput {
  const CatalogImportInput();
  static const maxBytes = 1048576, maxLineBytes = 8192, maxRows = 500;
  void dispose() {}
}

final class CatalogImportFile extends CatalogImportInput {
  /// Ownership of this writable buffer passes to the parser.
  const CatalogImportFile(this.bytes);
  final Uint8List bytes;
  @override
  void dispose() => bytes.fillRange(0, bytes.length, 0);
}

final class CatalogPuttyInput extends CatalogImportInput {
  const CatalogPuttyInput(this.sessions);
  final List<PuttySession> sessions;
}

/// Only allowlisted fields. An invalid registry value is null. A missing
/// optional username is the empty string, as is a valid empty REG_SZ.
final class PuttySession {
  const PuttySession({
    required this.displayName,
    required this.protocol,
    required this.host,
    required this.port,
    required this.username,
    required this.proxyMethod,
    required this.addressFamily,
    required this.logHostEmpty,
    required this.preConnectEmpty,
  });
  final String? displayName, protocol, host, username;
  final int? port, proxyMethod, addressFamily;
  final bool logHostEmpty, preConnectEmpty;
}

enum ImportFailureKind {
  read('Не удалось прочитать источник. Повторите выбор.'),
  timeout('Не удалось прочитать источник за 30 секунд. Повторите попытку.'),
  unsupported('Источник недоступен на этом устройстве.'),
  bytes('Размер источника превышает 1 МиБ.'),
  lineBytes('Размер одной записи превышает 8192 байта.'),
  rows('В источнике больше 500 серверов.'),
  encoding(
    'Нужен файл UTF-8 без нулевых байтов с переводами строк LF или CRLF.',
  ),
  header('Ожидается заголовок displayName,host,port,username.'),
  csv('Проверьте кавычки и количество полей CSV.'),
  ssh(
    'Проверьте синтаксис OpenSSH. Поддерживаются только точные имена и Host *, без Include и Match.',
  );

  const ImportFailureKind(this.message);
  final String message;
}

final class ImportFailure implements Exception {
  const ImportFailure(this.reason, [this.line]);
  final ImportFailureKind reason;
  final int? line;
  String get message =>
      line == null ? reason.message : 'Строка $line. ${reason.message}';
  @override
  String toString() => message;
}

abstract interface class AuthTabPort {
  Future<void> cancelSignIn(String request);
  Future<String> signIn({required String origin, required String request});
}

abstract interface class PlatformBrowserPort {
  /// Enforce captured HTTPS origin and fixed account/activation paths before open.
  /// The only permitted activation query is user_code, never a credential/key.
  Future<void> openServicePage({required Uri serviceOrigin, required Uri page});
}

/// Library resolution only. Domain state remains in the one WorkspaceStore.
sealed class PlatformStorageLocation {
  const PlatformStorageLocation(this.dataRoot);
  final String dataRoot;
}

final class FileLibraryStorageLocation extends PlatformStorageLocation {
  const FileLibraryStorageLocation({
    required String dataRoot,
    required this.libraryPath,
  }) : super(dataRoot);

  final String libraryPath;
}

final class BundledLibraryStorageLocation extends PlatformStorageLocation {
  const BundledLibraryStorageLocation({required String dataRoot})
    : super(dataRoot);
}

abstract interface class PlatformStoragePort {
  Future<PlatformStorageLocation> prepareStorage();
  Future<void> flushAtomic(String path, Uint8List bytes);
  Future<int> availableStorageBytes();
}

enum PlatformLifecyclePhase { resumed, paused, detached }

abstract interface class PlatformLifecyclePort {
  PlatformLifecyclePhase get phase;
  Stream<PlatformLifecyclePhase> get changes;
}
