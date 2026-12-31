import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../updates/update_owner.dart';
import 'catalog_import_read.dart';
import 'owned_work.dart';
import 'platform_ports.dart';
import 'update_activity.dart';
import '../sync/sync_wire.dart';

enum WindowState { visible, minimized, trayHidden }

class PlatformSnapshot {
  const PlatformSnapshot({
    required this.epoch,
    required this.seq,
    required this.window,
    required this.trayAvailable,
    required this.osEnding,
    this.exitRequested = false,
    this.updateRestartRequested = false,
    this.automaticUpdateShutdown = false,
    this.updateSessionRevision = 0,
  });
  final String epoch;
  final int seq;
  final WindowState window;
  final bool trayAvailable, osEnding;
  final bool exitRequested, updateRestartRequested;
  final bool automaticUpdateShutdown;
  final int updateSessionRevision;

  factory PlatformSnapshot.decode(Map<Object?, Object?> value) =>
      PlatformSnapshot(
        epoch: value['ownerEpoch'] as String,
        seq: value['seq'] as int,
        window: WindowState.values.byName(value['windowState'] as String),
        trayAvailable: value['trayAvailable'] as bool,
        osEnding: value['osEnding'] as bool,
        exitRequested: value['exitRequested'] == true,
        updateRestartRequested: value['updateRestartRequested'] == true,
        automaticUpdateShutdown: value['automaticUpdateShutdown'] == true,
        updateSessionRevision: value['updateSessionRevision'] as int? ?? 0,
      );
}

/// Restricted owner port: only version/boolean commands cross the channel.
/// Native code owns policy, URLs, paths, signature verification and file writes.
final class NativeUpdatePort implements UpdatePort, UpdateLifecyclePort {
  const NativeUpdatePort(this.platform);
  final NativePlatform platform;
  Future<bool> _accepted(String method, [Map<String, Object?>? extra]) async {
    final value = await platform._invoke<Object?>(method, extra);
    if (value is! bool) throw const FormatException('Invalid update admission');
    return value;
  }

  @override
  Future<UpdateSnapshot> snapshot() => _snapshot('updates.snapshot');

  Future<UpdateSnapshot> _snapshot(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    final value = await platform._invoke<Object?>(method, arguments);
    if (value is! Map<Object?, Object?>) {
      throw const FormatException('Invalid update snapshot');
    }
    return UpdateSnapshot.decode(value);
  }

  @override
  Future<bool> check(UpdateCheckOrigin origin) =>
      _accepted('updates.check', {'origin': origin.name});
  @override
  Future<bool> download(String version, String offerId) =>
      _accepted('updates.download', {'version': version, 'offerId': offerId});
  @override
  Future<void> cancel() => platform._invoke<void>('updates.cancel');
  @override
  Future<UpdateSnapshot> setMode(UpdateMode mode) =>
      _snapshot('updates.setMode', {'mode': mode.name});
  @override
  Future<UpdateSnapshot> retrySchedule() => _snapshot('updates.retrySchedule');
  @override
  Future<UpdateSnapshot> defer() => _snapshot('updates.defer');
  @override
  Future<void> stopAdmission() =>
      platform._invoke<void>('updates.stopAdmission');
  @override
  Future<void> drain() async {
    while (!await _accepted('updates.drained')) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }
}

class PlatformEvent {
  const PlatformEvent(
    this.epoch,
    this.seq,
    this.type, [
    this.payload = const {},
  ]);
  final String epoch, type;
  final int seq;
  final Map<Object?, Object?> payload;
}

class PlatformContext {
  const PlatformContext({
    required this.epoch,
    required this.dataRoot,
    required this.runtimeRoot,
    required this.exePath,
    required this.userSid,
    required this.logonSid,
    this.release = '',
  });
  final String epoch,
      dataRoot,
      runtimeRoot,
      exePath,
      userSid,
      logonSid,
      release;
}

abstract interface class RuntimePlatform {
  ValueListenable<String?> get release;
  Stream<PlatformEvent> get events;
  Future<PlatformSnapshot> snapshot({String? runtimeState});
  Future<bool> hideToTray();
  Future<bool> restore({bool afterShutdownFailure = false});
  Future<bool> retryTray();
  Future<void> closeActivation();
  Future<void> finishExit();
  Future<bool> requestUpdateRestart(String version, String preparedId);
}

class NativePlatform
    implements
        RuntimePlatform,
        AutomaticUpdatePlatform,
        PlatformCapabilityPort,
        PlatformSecretPort,
        PlatformKeyPickerPort,
        PlatformImportKeyPort,
        PlatformCatalogImportPort,
        PlatformBrowserPort,
        PlatformStoragePort {
  @override
  PlatformCapabilities get capabilities => PlatformCapabilities.windows;

  @override
  Future<bool> reserveAutomaticUpdate(
    String version,
    String preparedId,
    int policyGeneration,
  ) async =>
      await _invoke<bool>('runtime.requestAutomaticUpdateRestart', {
        'version': version,
        'preparedId': preparedId,
        'policyGeneration': policyGeneration,
      }) ==
      true;

  @override
  Future<bool> beginAutomaticShutdown() async =>
      await _invoke<bool>('runtime.beginAutomaticUpdateShutdown') == true;

  @override
  Future<void> cancelAutomaticUpdate({bool resumeOwner = false}) =>
      _invoke<void>('runtime.cancelAutomaticUpdateRestart', {
        if (resumeOwner) 'resumeOwner': true,
      });

  @override
  Future<bool> recoverAutomaticShutdown() async =>
      await _invoke<bool>('runtime.recoverAutomaticUpdateShutdown') == true;

  @override
  Future<bool> requestUpdateRestart(String version, String preparedId) async =>
      await _invoke<bool>('runtime.requestUpdateRestart', {
        'version': version,
        'preparedId': preparedId,
      }) ==
      true;

  NativePlatform({required this.epoch, MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('serverdeck/platform.v1') {
    _channel.setMethodCallHandler(_onMethod);
  }

  final MethodChannel _channel;
  UpdateActivity? updateActivity;
  final String epoch;
  final _events = StreamController<PlatformEvent>.broadcast();
  PlatformContext? _context;
  final _release = ValueNotifier<String?>(null);
  PlatformContext get context => _context!;
  @override
  ValueListenable<String?> get release => _release;

  @override
  Stream<PlatformEvent> get events => _events.stream;

  Future<PlatformContext> initialize() async {
    final value = (await _channel.invokeMapMethod<Object?, Object?>(
      'initialize',
      {'ownerEpoch': epoch},
    ))!;
    _context = PlatformContext(
      epoch: value['ownerEpoch'] as String,
      dataRoot: value['dataRoot'] as String,
      runtimeRoot: value['runtimeRoot'] as String,
      exePath: value['exePath'] as String,
      userSid: value['userSid'] as String,
      logonSid: value['logonSid'] as String,
      release: value['release'] as String? ?? '',
    );
    _release.value = context.release.isEmpty ? null : context.release;
    return context;
  }

  Future<void> _onMethod(MethodCall call) async {
    if (call.method != 'platform.event') return;
    final value = call.arguments as Map<Object?, Object?>;
    if (value['version'] != 1) return;
    _events.add(
      PlatformEvent(
        value['ownerEpoch'] as String,
        value['seq'] as int,
        value['type'] as String,
        Map<Object?, Object?>.unmodifiable(value),
      ),
    );
  }

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? extra]) =>
      _channel.invokeMethod<T>(method, {'ownerEpoch': epoch, ...?extra});

  @override
  Future<PlatformSnapshot> snapshot({String? runtimeState}) async =>
      PlatformSnapshot.decode(
        (await _invoke<Map<Object?, Object?>>('runtime.snapshot', {
          if (runtimeState != null) 'runtimeState': runtimeState,
        }))!,
      );
  @override
  Future<bool> hideToTray() async =>
      await _invoke<bool>('window.hideToTray') ?? false;
  @override
  Future<bool> restore({bool afterShutdownFailure = false}) async =>
      await _invoke<bool>('window.restore', {
        if (afterShutdownFailure) 'afterShutdownFailure': true,
      }) ??
      false;
  @override
  Future<bool> retryTray() async => await _invoke<bool>('tray.retry') ?? false;
  @override
  Future<void> closeActivation() => _invoke<void>('runtime.closeActivation');
  @override
  Future<void> finishExit() =>
      _invoke<void>('runtime.finishExit', {'shutdownComplete': true});

  // Codec replies may be read-only views. Callers own and wipe these copies.
  @override
  Future<Uint8List> protect(Uint8List bytes, String purpose) async =>
      Uint8List.fromList(
        (await _invoke<Uint8List>('secret.protect', {
          'bytes': bytes,
          'purpose': purpose,
        }))!,
      );
  @override
  Future<Uint8List> unprotect(Uint8List bytes, String purpose) async =>
      Uint8List.fromList(
        (await _invoke<Uint8List>('secret.unprotect', {
          'bytes': bytes,
          'purpose': purpose,
        }))!,
      );
  @override
  Future<void> flushAtomic(String path, Uint8List bytes) =>
      _invoke<void>('file.flushAtomic', {'path': path, 'bytes': bytes});
  @override
  Future<PlatformStorageLocation> prepareStorage() async {
    final current = _context ?? await initialize();
    return FileLibraryStorageLocation(
      dataRoot: current.dataRoot,
      libraryPath: '${current.runtimeRoot}\\libisar.dll',
    );
  }

  @override
  Future<int> availableStorageBytes() async {
    final value = await _invoke<Object?>('storage.availableBytes');
    if (value is! int || value < 0 || value > 9007199254740991) {
      throw const FormatException('Invalid storage availability');
    }
    return value;
  }

  @override
  Future<void> openServicePage({
    required Uri serviceOrigin,
    required Uri page,
  }) {
    final target = validatedServicePage(serviceOrigin, page);
    final origin = SyncServiceOrigin(serviceOrigin.toString()).value;
    return _userDialog(
      () => _invoke<void>('browser.openServicePage', {
        'origin': origin,
        'page': target,
      }),
    );
  }

  Future<void> publishMcpOwner() => _invoke<void>('mcp.publishOwner');
  Future<void> removeMcpOwner() => _invoke<void>('mcp.removeOwner');
  Future<void> sendMcpFrame(String channelId, String frame) =>
      _invoke<void>('mcp.sendFrame', {'channelId': channelId, 'frame': frame});
  Future<void> closeMcpChannel(String channelId) =>
      _invoke<void>('mcp.closeChannel', {'channelId': channelId});
  Future<void> acknowledgeMcpFrame(String channelId) =>
      _invoke<void>('mcp.ackFrame', {'channelId': channelId});
  Future<void> writeMcpGrant(String clientId, int version, Uint8List bytes) =>
      _invoke<void>('mcp.writeGrantBlob', {
        'clientId': clientId,
        'grantVersion': version,
        'protectedSecret': bytes,
      });
  Future<void> deleteMcpGrant(String clientId) =>
      _invoke<void>('mcp.deleteGrantBlob', {'clientId': clientId});
  @override
  Future<Uint8List?> pickPrivateKey() => _userDialog(() async {
    final bytes = await _invoke<Uint8List>('credential.pickKey');
    return bytes == null ? null : Uint8List.fromList(bytes);
  });

  Future<T> _userDialog<T>(Future<T> Function() action) =>
      desktopUserDialog(updateActivity, action);

  int _catalogRequest = 0;

  @override
  bool get supportsPutty => true;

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
    if (source != CatalogImportSource.putty) {
      final bytes = await _pickImportFile(cancellation, key: false);
      return bytes == null ? null : CatalogImportFile(bytes);
    }
    return _importRequest(cancellation, (params, stop) async {
      final rows = await _invoke<List<Object?>>('catalog.putty', params);
      if (cancellation.isCancelled) return null;
      if (rows == null) throw const ImportFailure(ImportFailureKind.read);
      if (rows.length > CatalogImportInput.maxRows) {
        throw const ImportFailure(ImportFailureKind.rows);
      }
      return CatalogPuttyInput(List.unmodifiable(rows.map(_puttySession)));
    }, putty: true);
  }

  Future<Uint8List?> _pickImportFile(
    WorkCancellation cancellation, {
    required bool key,
  }) => _importRequest(
    cancellation,
    (params, stop) => readSelectedImportFile<Map<String, String>>(
      cancellation,
      choose: () async {
        final picked = await _invoke<bool>(
          key ? 'credential.importKey.pick' : 'catalog.pick',
          params,
        );
        if (picked == null) throw const ImportFailure(ImportFailureKind.read);
        return picked ? params : null;
      },
      read: (selected, token) async {
        final remove = token.listen(stop);
        final release = updateActivity?.begin(UpdateBlocker.data);
        Uint8List? bytes;
        try {
          if (token.isCancelled) return null;
          bytes = await _invoke<Uint8List>(
            key ? 'credential.importKey.file' : 'catalog.file',
            selected,
          );
          if (token.isCancelled) return null;
          if (bytes == null) throw const ImportFailure(ImportFailureKind.read);
          if (bytes.length > CatalogImportInput.maxBytes) {
            throw const ImportFailure(ImportFailureKind.bytes);
          }
          return Uint8List.fromList(bytes);
        } on PlatformException catch (error) {
          if (error.code == 'CANCELLED') return null;
          throw _catalogFailure(error);
        } finally {
          if (key && bytes != null) {
            try {
              bytes.fillRange(0, bytes.length, 0);
            } on UnsupportedError {
              // Some engine replies are read-only views. The returned copy
              // belongs to the caller, including disposal on a late response.
            }
          }
          remove();
          release?.call();
        }
      },
    ),
    key: key,
  );

  Future<T?> _importRequest<T>(
    WorkCancellation cancellation,
    Future<T?> Function(Map<String, String> params, VoidCallback stop) action, {
    bool key = false,
    bool putty = false,
  }) async {
    if (cancellation.isCancelled) return null;
    final params = {'request': (++_catalogRequest).toString()};
    var stopSent = false;
    Future<void> cancelNative() async {
      final release = updateActivity?.begin(UpdateBlocker.data);
      try {
        await _invoke<void>(
          key ? 'credential.importKey.cancel' : 'catalog.cancel',
          params,
        );
      } catch (_) {
        // The outstanding native call itself is also tracked until it exits.
      } finally {
        release?.call();
      }
    }

    void stop() {
      if (stopSent) return;
      stopSent = true;
      final stopped = cancelNative();
      cancellation.trackCleanup?.call(stopped);
    }

    try {
      return await _userDialog(() async {
        if (cancellation.isCancelled) return null;
        final detach = cancellation.listen(stop);
        try {
          return await action(params, stop);
        } catch (_) {
          // Also release a selected path when a channel read never started.
          if (!putty) stop();
          rethrow;
        } finally {
          detach();
        }
      });
    } on PlatformException catch (error) {
      if (cancellation.isCancelled || error.code == 'CANCELLED') return null;
      throw _catalogFailure(error);
    } on ImportFailure {
      rethrow;
    } catch (_) {
      if (cancellation.isCancelled) return null;
      throw const ImportFailure(ImportFailureKind.read);
    }
  }

  static ImportFailure _catalogFailure(PlatformException error) {
    final line = error.details;
    final reason = switch (error.code) {
      'IMPORT_LINE' => ImportFailureKind.lineBytes,
      'IMPORT_BYTES' => ImportFailureKind.bytes,
      'IMPORT_ROWS' => ImportFailureKind.rows,
      'IMPORT_TIMEOUT' => ImportFailureKind.timeout,
      _ => ImportFailureKind.read,
    };
    return ImportFailure(
      reason,
      line is int && line > 0 && line <= CatalogImportInput.maxBytes
          ? line
          : null,
    );
  }

  static PuttySession _puttySession(Object? value) {
    const keys = {
      'displayName',
      'protocol',
      'host',
      'port',
      'username',
      'proxyMethod',
      'addressFamily',
      'logHostEmpty',
      'preConnectEmpty',
    };
    if (value is! Map<Object?, Object?> ||
        value.length != keys.length ||
        !keys.every(value.containsKey)) {
      throw const ImportFailure(ImportFailureKind.read);
    }
    return PuttySession(
      displayName: value['displayName'] as String?,
      protocol: value['protocol'] as String?,
      host: value['host'] as String?,
      port: value['port'] as int?,
      username: value['username'] as String?,
      proxyMethod: value['proxyMethod'] as int?,
      addressFamily: value['addressFamily'] as int?,
      logHostEmpty: value['logHostEmpty'] as bool,
      preConnectEmpty: value['preConnectEmpty'] as bool,
    );
  }
}

Future<T> desktopUserDialog<T>(
  UpdateActivity? updateActivity,
  Future<T> Function() action,
) async {
  final pending = updateActivity?.pendingAdmission;
  if (pending != null && !await pending) {
    throw PlatformException(code: 'CANCELLED');
  }
  final release = updateActivity?.begin(UpdateBlocker.dialog);
  try {
    return await action();
  } finally {
    release?.call();
  }
}

String validatedServicePage(Uri serviceOrigin, Uri page) {
  final origin = SyncServiceOrigin(serviceOrigin.toString()).value;
  final target = page.toString();
  final activation = RegExp(
    '^${RegExp.escape(origin)}/activate\\?user_code=[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{10}\$',
  );
  if (target.length > 2048 ||
      ![
            '$origin/activate',
            '$origin/devices',
            '$origin/account',
          ].contains(target) &&
          !activation.hasMatch(target)) {
    throw const FormatException('Invalid service page');
  }
  return target;
}
