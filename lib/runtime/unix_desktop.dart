import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:ui' show AppExitType;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:pointycastle/export.dart';

import '../crypto/native_crypto.dart';
import '../storage/store_manifest.dart';
import '../updates/unix_updates.dart';

import 'catalog_import_read.dart';
import 'native_platform.dart';
import 'owned_work.dart';
import 'platform_ports.dart';
import 'update_activity.dart';

DynamicLibrary _library() =>
    DynamicLibrary.open(unixLibraryPath('serverdeck_crypto'));

int _pathCall(String name, String path) {
  final fn = _library()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>),
        int Function(Pointer<Utf8>)
      >(name);
  final arg = path.toNativeUtf8();
  try {
    final result = fn(arg);
    if (name == 'sd_acquire_lease') DesktopBusy.check(lease: result);
    if (result < 0) throw const StoreFailure('STORAGE_IO');
    return result;
  } finally {
    malloc.free(arg);
  }
}

Uint8List _readKey(bool create) {
  final read = _library()
      .lookupFunction<
        Int32 Function(Pointer<Uint8>, Int32),
        int Function(Pointer<Uint8>, int)
      >('sd_workspace_key');
  final buffer = calloc<Uint8>(32);
  try {
    if (read(buffer, create ? 1 : 0) != 0)
      throw const StoreFailure('PROTECTION_UNAVAILABLE');
    return Uint8List.fromList(buffer.asTypedList(32));
  } finally {
    buffer.asTypedList(32).fillRange(0, 32, 0);
    calloc.free(buffer);
  }
}

class UnixSecrets implements PlatformSecretPort {
  UnixSecrets(this._key, {Future<Uint8List> Function(bool) load = _loadKey})
    : _load = load;
  final Future<Uint8List> Function(bool) _load;
  bool _reload = false;

  /// A failed receipt authentication invalidates the in-memory key only.
  /// Retry under the original lease without ever creating a replacement.
  Future<Uint8List> openReceipt(Uint8List cipher) async {
    if (_closed) throw const StoreFailure('PROTECTION_UNAVAILABLE');
    if (_reload) {
      final restored = await _load(false);
      try {
        if (_closed || restored.length != 32)
          throw const StoreFailure('PROTECTION_UNAVAILABLE');
        _key.setAll(0, restored);
        _reload = false;
      } finally {
        restored.fillRange(0, restored.length, 0);
      }
    }
    try {
      return await unprotect(cipher, 'receipt-hmac.v1');
    } catch (_) {
      _key.fillRange(0, _key.length, 0);
      _reload = true;
      rethrow;
    }
  }

  final Uint8List _key;
  bool _closed = false;
  void dispose() {
    _closed = true;
    _key.fillRange(0, _key.length, 0);
  }

  Uint8List _process(bool encrypt, Uint8List input, String purpose) {
    if (_closed ||
        _reload ||
        _key.length != 32 ||
        purpose.isEmpty ||
        input.length > 1048576 + (encrypt ? 0 : 28) ||
        (!encrypt && input.length < 28)) {
      throw const StoreFailure('PROTECTION_UNAVAILABLE');
    }
    final random = Random.secure();
    final nonce = encrypt
        ? Uint8List.fromList(List.generate(12, (_) => random.nextInt(256)))
        : Uint8List.sublistView(input, 0, 12);
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        encrypt,
        AEADParameters(
          KeyParameter(_key),
          128,
          nonce,
          utf8.encode('serverdeck.preview.v1/$purpose'),
        ),
      );
    final start = encrypt ? 0 : 12;
    final output = Uint8List(
      cipher.getOutputSize(input.length - start) + (encrypt ? 12 : 0),
    );
    try {
      if (encrypt) output.setRange(0, 12, nonce);
      var n = encrypt ? 12 : 0;
      n += cipher.processBytes(input, start, input.length - start, output, n);
      n += cipher.doFinal(output, n);
      return Uint8List.sublistView(output, 0, n);
    } catch (_) {
      output.fillRange(0, output.length, 0);
      throw const StoreFailure('PROTECTION_UNAVAILABLE');
    }
  }

  @override
  Future<Uint8List> protect(Uint8List bytes, String purpose) async =>
      _process(true, bytes, purpose);
  @override
  Future<Uint8List> unprotect(Uint8List bytes, String purpose) async =>
      _process(false, bytes, purpose);
}

Future<Uint8List> unixKeyForData(
  String path,
  Future<Uint8List> Function(bool) provider, {
  Future<FileSystemEntityType> Function(String)? inspect,
}) async {
  final type = inspect == null
      ? await FileSystemEntity.type(path, followLinks: false)
      : await inspect(path);
  if (type == FileSystemEntityType.directory) return provider(false);
  if (type != FileSystemEntityType.notFound)
    throw const StoreFailure('STORAGE_IO');
  return provider(true);
}

Future<Uint8List> _loadKey(bool create) => Isolate.run(() => _readKey(create));

Future<String?> _chooseImportFile(
  WorkCancellation cancellation, {
  required bool key,
}) async {
  final mac = Platform.isMacOS;
  final title = key ? 'Выберите приватный ключ SSH' : 'Выберите файл серверов';
  final process = mac
      ? await Process.start('/usr/bin/osascript', [
          '-e',
          'POSIX path of (choose file with prompt "$title")',
        ])
      : await Process.start('/usr/bin/zenity', [
          '--file-selection',
          '--title=$title',
        ]);
  final detach = cancellation.listen(() {
    process.kill();
  });
  try {
    final (exit, output, error) = await (
      process.exitCode,
      process.stdout.transform(utf8.decoder).join(),
      process.stderr.transform(const Utf8Decoder(allowMalformed: true)).join(),
    ).wait;
    if (cancellation.isCancelled) return null;
    if (exit != 0) {
      if (mac ? error.contains('(-128)') : exit == 1 && error.isEmpty)
        return null;
      throw const ImportFailure(ImportFailureKind.read);
    }
    final path = output.replaceFirst(RegExp(r'\n$'), '');
    if (!path.startsWith('/') || path.contains(RegExp(r'[\r\n\x00]'))) {
      throw const ImportFailure(ImportFailureKind.read);
    }
    return path;
  } finally {
    detach();
  }
}

Future<Uint8List> _readUnixFile(
  String path,
  WorkCancellation token, {
  required bool key,
}) async {
  final cancel = _library()
      .lookupFunction<
        Void Function(Pointer<Int32>),
        void Function(Pointer<Int32>)
      >('sd_catalog_cancel');
  final flag = calloc<Int32>();
  final detach = token.listen(() => cancel(flag));
  try {
    return await _readUnixWorker(path, flag.address, key);
  } finally {
    detach();
    calloc.free(flag);
  }
}

// Pass only the path and an address. The owner keeps the cancellation word
// alive through worker exit. The worker opens, validates and closes one fd.
Future<Uint8List> _readUnixWorker(String path, int flag, bool key) =>
    Isolate.run(() {
      final library = _library();
      final arg = path.toNativeUtf8();
      final line = calloc<Int32>();
      const capacity = CatalogImportInput.maxBytes;
      final data = calloc<Uint8>(capacity);
      try {
        final cancelled = Pointer<Int32>.fromAddress(flag);
        final size = key
            ? library.lookupFunction<
                Int32 Function(
                  Pointer<Utf8>,
                  Pointer<Uint8>,
                  Int32,
                  Pointer<Int32>,
                ),
                int Function(Pointer<Utf8>, Pointer<Uint8>, int, Pointer<Int32>)
              >('sd_import_key_read')(arg, data, capacity, cancelled)
            : library.lookupFunction<
                Int32 Function(
                  Pointer<Utf8>,
                  Pointer<Uint8>,
                  Int32,
                  Pointer<Int32>,
                  Pointer<Int32>,
                ),
                int Function(
                  Pointer<Utf8>,
                  Pointer<Uint8>,
                  int,
                  Pointer<Int32>,
                  Pointer<Int32>,
                )
              >('sd_catalog_read')(arg, data, capacity, cancelled, line);
        if (size == -2 || size > capacity)
          throw const ImportFailure(ImportFailureKind.bytes);
        if (size == -3)
          throw ImportFailure(ImportFailureKind.lineBytes, line.value);
        if (size < 0) throw const ImportFailure(ImportFailureKind.read);
        return Uint8List.fromList(data.asTypedList(size));
      } finally {
        data.asTypedList(capacity).fillRange(0, capacity, 0);
        calloc.free(data);
        calloc.free(line);
        malloc.free(arg);
      }
    });

final class UnixPlatform
    implements
        RuntimePlatform,
        PlatformKeyPickerPort,
        PlatformImportKeyPort,
        PlatformCatalogImportPort,
        PlatformBrowserPort,
        AutomaticUpdatePlatform {
  late final UpdateActivity updateActivity;
  final intent = UnixRestartIntent();
  bool _restoreTray = Platform.environment['SERVERDECK_RESTORE'] == 'tray';
  final UnixWindowIntent windowIntent = UnixWindowIntent();
  UnixPlatform(this.epoch) {
    if (_restoreTray)
      Timer(const Duration(seconds: 3), () {
        _restoreTray = false;
      });
    _tray.setMethodCallHandler((call) async {
      intent.observe(call.method);
      windowIntent.observe(call.method);
      if (call.method == 'trayOpen' || call.method == 'activationRequested')
        _restoreTray = false;
      switch (call.method) {
        case 'trayReady':
          _available = true;
        case 'trayLost':
          _available = false;
        case 'trayExit':
          _exiting = true;
      }
      _events.add(PlatformEvent(epoch, ++_seq, call.method));
      if (call.method == 'trayReady' && _restoreTray) {
        _restoreTray = false;
        _events.add(PlatformEvent(epoch, ++_seq, 'closeRequested'));
      }
    });
  }
  static const _tray = MethodChannel('ru.serverdeck/tray');
  final _events = StreamController<PlatformEvent>.broadcast();
  int _seq = 0;
  bool _available = false, _exiting = false;
  bool get _hidden => windowIntent.hidden;
  final String epoch;
  late final root = unixRoot();
  late final context = PlatformContext(
    epoch: epoch,
    dataRoot: root,
    runtimeRoot: helpers,
    exePath: '$helpers/serverdeck-mcp',
    userSid: uid,
    logonSid: uid,
    release: release.value!,
  );
  late final uid = DynamicLibrary.process()
      .lookupFunction<Uint32 Function(), int Function()>('geteuid')()
      .toString();
  late final helpers = Platform.isMacOS
      ? File(Platform.resolvedExecutable).parent.parent.path +
            '/Resources/serverdeck'
      : File(Platform.resolvedExecutable).parent.path;
  late final updater = UnixUpdates(root, helpers, release.value!);
  @override
  Future<void> openServicePage({
    required Uri serviceOrigin,
    required Uri page,
  }) => desktopUserDialog(updateActivity, () async {
    final url = validatedServicePage(serviceOrigin, page);
    final result = await Process.run(
      Platform.isMacOS ? '/usr/bin/open' : '/usr/bin/xdg-open',
      [url],
    );
    if (result.exitCode != 0) throw StateError('Browser unavailable');
  });

  Future<int> availableStorageBytes() async {
    final arg = root.toNativeUtf8();
    try {
      final bytes = _library()
          .lookupFunction<
            Int64 Function(Pointer<Utf8>),
            int Function(Pointer<Utf8>)
          >('sd_free_bytes')(arg);
      if (bytes < 0) throw const StoreFailure('STORAGE_IO');
      return bytes;
    } finally {
      malloc.free(arg);
    }
  }

  Future<void> acknowledgeLaunch() async {
    final token = Platform.environment['SERVERDECK_READY'];
    if (token == null ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(token) ||
        _lease == null)
      return;
    try {
      final deadline = Stopwatch()..start();
      final frame = WidgetsBinding.instance.waitUntilFirstFrameRasterized;
      while (_lease != null &&
          !_exiting &&
          deadline.elapsed < const Duration(seconds: 15)) {
        final hidden = _hidden && _available;
        if (!hidden) await frame.timeout(const Duration(seconds: 15));
        if (!_restoreTray &&
            await _tray.invokeMethod<bool>(
                  hidden ? 'trayPresented' : 'windowPresented',
                ) ==
                true) {
          if (_lease == null || _exiting) return;
          final file = File('$root/launch-$token/ready');
          await file.create(exclusive: true);
          await file.writeAsString('$token:$pid:${release.value}', flush: true);
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    } catch (_) {
      // The launcher alone records an expired or failed attempt.
    }
  }

  int? _lease;
  void _release(int handle) =>
      _library().lookupFunction<Void Function(Int32), void Function(int)>(
        'sd_release_lease',
      )(handle);
  UnixSecrets? _secrets;
  @override
  final release = ValueNotifier<String?>(
    const String.fromEnvironment('DESKTOP_VERSION', defaultValue: '0.0.0'),
  );
  @override
  Stream<PlatformEvent> get events => _events.stream;
  @override
  Future<PlatformSnapshot> snapshot({String? runtimeState}) async {
    await retryTray();
    if (_restoreTray && _available) {
      _restoreTray = false;
      await hideToTray();
    }
    return PlatformSnapshot(
      epoch: epoch,
      seq: _seq,
      window: _hidden ? WindowState.trayHidden : WindowState.visible,
      trayAvailable: _available,
      exitRequested: _exiting,
      osEnding: false,
    );
  }

  Future<UnixSecrets> acquire() async {
    if (_secrets case final secrets?) return secrets;
    if (!root.startsWith('/')) throw const StoreFailure('STORAGE_IO');
    await rejectLinks(root);
    _pathCall('sd_private_root', root);
    final lock = File('$root/owner.lock');
    await rejectLinks(lock.path);
    final exchanged = await updater.beforeOpen();
    final handle = _pathCall('sd_acquire_lease', lock.path);
    try {
      if (await updater.bindOrRelaunch(exchanged: exchanged)) {
        await WidgetsBinding.instance.exitApplication(AppExitType.required);
        throw const StoreFailure('STORAGE_IO');
      }
      final key = await unixKeyForData('$root/data', _loadKey);
      _lease = handle;
      return _secrets = UnixSecrets(key);
    } catch (error) {
      _release(handle);
      if (error is BundleMismatch) {
        _restoreTray = false;
        if (_hidden) await restore();
      }
      rethrow;
    }
  }

  late final metadata = UnixMetadata(
    root,
    (path) => _pathCall('sd_sync_path', path),
  );

  @override
  bool get supportsPutty => false;

  @override
  Future<Uint8List?> pickImportKey(WorkCancellation cancellation) =>
      guardImportKey(
        cancellation,
        (token) => _pickImportFile(token, key: true),
      );

  @override
  Future<CatalogImportInput?> readCatalogImport(
    CatalogImportSource source,
    WorkCancellation cancellation,
  ) async {
    if (source == CatalogImportSource.putty) {
      throw const ImportFailure(ImportFailureKind.unsupported);
    }
    final bytes = await _pickImportFile(cancellation, key: false);
    return bytes == null ? null : CatalogImportFile(bytes);
  }

  Future<Uint8List?> _pickImportFile(
    WorkCancellation cancellation, {
    required bool key,
  }) async {
    if (cancellation.isCancelled) return null;
    try {
      return await desktopUserDialog(
        updateActivity,
        () => readSelectedImportFile<String>(
          cancellation,
          choose: () => _chooseImportFile(cancellation, key: key),
          read: (path, token) async {
            final release = updateActivity.begin(UpdateBlocker.data);
            try {
              if (token.isCancelled) return null;
              return await _readUnixFile(path, token, key: key);
            } finally {
              release();
            }
          },
        ),
      );
    } on ImportFailure {
      rethrow;
    } catch (error) {
      if (cancellation.isCancelled ||
          (error is PlatformException && error.code == 'CANCELLED'))
        return null;
      throw const ImportFailure(ImportFailureKind.read);
    }
  }

  @override
  Future<Uint8List?> pickPrivateKey() =>
      desktopUserDialog(updateActivity, () async {
        final result = Platform.isMacOS
            ? await Process.run('/usr/bin/osascript', [
                '-e',
                'POSIX path of (choose file with prompt "Выберите закрытый ключ SSH")',
              ])
            : await Process.run('/usr/bin/zenity', [
                '--file-selection',
                '--title=Выберите закрытый ключ SSH',
              ]);
        if (result.exitCode != 0) return null;
        final path = (result.stdout as String).replaceFirst(RegExp(r'\n$'), '');
        if (!path.startsWith('/') ||
            await FileSystemEntity.type(path) != FileSystemEntityType.file)
          throw const StoreFailure('KEY_PICK_UNAVAILABLE');
        final handle = await File(path).open();
        try {
          final bytes = await handle.read(1048577);
          if (bytes.length > 1048576) {
            bytes.fillRange(0, bytes.length, 0);
            throw const StoreFailure('KEY_PICK_UNAVAILABLE');
          }
          return bytes;
        } finally {
          await handle.close();
        }
      });

  @override
  Future<void> closeActivation() async {
    intent.seal();
  }

  @override
  Future<void> finishExit() async {
    if (_lease != null) await updater.handoff(intent.value);
    _secrets?.dispose();
    if (_lease case final handle?) _release(handle);
    _lease = null;
  }

  @override
  Future<bool> restore({bool afterShutdownFailure = false}) async {
    return windowIntent.restore(() => _tray.invokeMethod<bool>('show'));
  }

  @override
  Future<bool> retryTray() async =>
      _available = await _tray.invokeMethod<bool>('available') == true;
  @override
  Future<bool> hideToTray() async =>
      windowIntent.hide(() => _tray.invokeMethod<bool>('hide'));
  @override
  Future<bool> requestUpdateRestart(String version, String preparedId) =>
      updater.reserve(version, preparedId, null);
  @override
  Future<bool> reserveAutomaticUpdate(
    String version,
    String preparedId,
    int policyGeneration,
  ) => updater.reserve(version, preparedId, policyGeneration);
  @override
  Future<bool> beginAutomaticShutdown() async {
    final revision = updater.reservationRevision;
    if (_exiting ||
        !await windowIntent.confirm(retryTray) ||
        _exiting ||
        !_hidden) {
      if (revision == updater.reservationRevision) updater.clearReservation();
      return false;
    }
    if (!updater.commitAutomatic(revision)) return false;
    intent.automatic = true;
    return true;
  }

  @override
  Future<void> cancelAutomaticUpdate({bool resumeOwner = false}) async =>
      updater.clearReservation();
  @override
  Future<bool> recoverAutomaticShutdown() async {
    updater.clearReservation();
    return restore();
  }
}

class UnixWindowIntent {
  bool _hidden = false;
  int _revision = 0;
  bool get hidden => _hidden;
  void observe(String event) {
    if (event == 'trayOpen' ||
        event == 'activationRequested' ||
        event == 'trayLost') {
      ++_revision;
      _hidden = false;
    }
  }

  Future<bool> restore(Future<bool?> Function() show) async {
    observe('trayOpen');
    return await show() == true;
  }

  Future<bool> hide(Future<bool?> Function() request) async {
    final revision = ++_revision;
    final accepted = await request() == true;
    if (revision != _revision) return false;
    return _hidden = accepted;
  }

  Future<bool> confirm(Future<bool> Function() available) async {
    final revision = _revision;
    return _hidden && await available() && revision == _revision && _hidden;
  }
}

class UnixRestartIntent {
  bool automatic = false, _quit = false, _opened = false, _sealed = false;
  String get value => _quit
      ? 'quit'
      : automatic && !_opened
      ? 'tray'
      : 'visible';
  void seal() {
    _sealed = true;
  }

  void observe(String event) {
    if (_sealed) return;
    if (event == 'trayExit') _quit = true;
    if (automatic &&
        (event == 'trayOpen' ||
            event == 'activationRequested' ||
            event == 'trayLost'))
      _opened = true;
  }
}

String unixRoot() {
  final home = Platform.environment['HOME'];
  if (home == null || !home.startsWith('/'))
    throw const StoreFailure('STORAGE_IO');
  final legacy = '$home/.serverdeck-preview';
  return FileSystemEntity.typeSync(legacy, followLinks: false) ==
          FileSystemEntityType.notFound
      ? '$home/.serverdeck'
      : legacy;
}

/// CURRENT may already be visible after an unsuccessful directory sync.
/// Retry the barrier before WorkspaceStore can adopt that manifest.
final class UnixMetadata {
  UnixMetadata(this.root, this.syncPath);
  final String root;
  final void Function(String) syncPath;
  bool _pending = false;
  void finishPublication() {
    if (!_pending) return;
    syncPath('$root/data');
    syncPath(root);
    _pending = false;
  }

  Future<void> flushAtomic(String path, Uint8List bytes) async {
    final data = '$root/data';
    final id = path.split('/').last;
    final staging = Directory('$data/staging-$id');
    if (path.startsWith('data/flush/')) {
      syncPath('${staging.path}/serverdeck.isar');
      syncPath(staging.path);
      return;
    }
    if (path.startsWith('data/publish/')) {
      final manifest = StoreManifest.decode(bytes);
      if (id != manifest.storeId) throw const StoreFailure('STORAGE_IO');
      final stores = Directory('$data/stores');
      await stores.create();
      if (await staging.exists())
        await staging.rename('$data/${manifest.relativeDirectory}');
      syncPath(stores.path);
    } else if (path != 'data/CURRENT.json') {
      throw const StoreFailure('STORAGE_IO');
    }
    final temp = File('$root/CURRENT.tmp');
    await rejectLinks(temp.path);
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename('$data/CURRENT.json');
    _pending = true;
    finishPublication();
  }
}
