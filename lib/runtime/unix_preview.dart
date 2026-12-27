import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:pointycastle/export.dart';

import '../crypto/native_crypto.dart';
import '../storage/store_manifest.dart';
import 'native_platform.dart';
import 'platform_ports.dart';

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
      >('sd_preview_key');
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

class PreviewSecrets implements PlatformSecretPort {
  PreviewSecrets(this._key, {Future<Uint8List> Function(bool) load = _loadKey})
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

Future<Uint8List> previewKeyForData(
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

final class PreviewPlatform implements RuntimePlatform, PlatformKeyPickerPort {
  PreviewPlatform(this.epoch);
  final String epoch;
  final root = '${Platform.environment['HOME']}/.serverdeck-preview';
  int? _lease;
  void _release(int handle) =>
      _library().lookupFunction<Void Function(Int32), void Function(int)>(
        'sd_release_lease',
      )(handle);
  PreviewSecrets? _secrets;
  @override
  final release = ValueNotifier<String?>(
    const String.fromEnvironment('PREVIEW_VERSION', defaultValue: 'Preview'),
  );
  @override
  Stream<PlatformEvent> get events => const Stream.empty();
  @override
  Future<PlatformSnapshot> snapshot({String? runtimeState}) async =>
      PlatformSnapshot(
        epoch: epoch,
        seq: 0,
        window: WindowState.visible,
        trayAvailable: false,
        osEnding: false,
      );

  Future<PreviewSecrets> acquire() async {
    if (_secrets case final secrets?) return secrets;
    if (!root.startsWith('/')) throw const StoreFailure('STORAGE_IO');
    await rejectLinks(root);
    _pathCall('sd_private_root', root);
    final lock = File('$root/owner.lock');
    await rejectLinks(lock.path);
    final handle = _pathCall('sd_acquire_lease', lock.path);
    try {
      final key = await previewKeyForData('$root/data', _loadKey);
      _lease = handle;
      return _secrets = PreviewSecrets(key);
    } catch (_) {
      _release(handle);
      rethrow;
    }
  }

  late final metadata = PreviewMetadata(
    root,
    (path) => _pathCall('sd_sync_path', path),
  );

  @override
  Future<Uint8List?> pickPrivateKey() async {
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
  }

  @override
  Future<void> closeActivation() async {}
  @override
  Future<void> finishExit() async {
    _secrets?.dispose();
    if (_lease case final handle?) _release(handle);
    _lease = null;
  }

  @override
  Future<bool> restore({bool afterShutdownFailure = false}) async => false;
  @override
  Future<bool> retryTray() async => false;
  @override
  Future<bool> hideToTray() async => false;
  @override
  Future<bool> requestUpdateRestart(String version, String preparedId) async =>
      false;
}

/// CURRENT may already be visible after an unsuccessful directory sync.
/// Retry the barrier before WorkspaceStore can adopt that manifest.
final class PreviewMetadata {
  PreviewMetadata(this.root, this.syncPath);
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
