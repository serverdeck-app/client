import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'updates/update_owner.dart';
import 'mcp/unix_pipe.dart';
import 'crypto/native_crypto.dart';
import 'domain/mutation_receipts.dart';
import 'files/local_file_port.dart';
import 'runtime/capability.dart';
import 'runtime/feature_runtime.dart';
import 'runtime/platform_ports.dart';
import 'runtime/runtime_coordinator.dart';
import 'runtime/unix_desktop.dart';
import 'storage/domain_repository.dart';
import 'storage/workspace_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Platform.isLinux && !Platform.isMacOS)
    throw UnsupportedError('Unix desktop only');
  final platform = UnixPlatform(FeatureRuntime.newId());
  final store = _UnixStore(platform);
  const capabilities = PlatformCapabilities.unixDesktop;
  final runtime = RuntimeCoordinator(
    platform: platform,
    store: store,
    epoch: platform.epoch,
    capabilities: capabilities,
  );
  platform.updateActivity = runtime.updateActivity;
  store.runtime = runtime;
  startUnixOwnersWhenRunning(
    runtime,
    () => store.features!.updates,
    (value) => store.features!.monitoring.setActive(value),
  );
  runtime.register(store);
  final binding = WidgetsBinding.instance;
  binding.addObserver(
    UnixExit(runtime, () async {
      await binding.exitApplication(AppExitType.required);
    }, onQuit: () => platform.intent.observe('trayExit')),
  );
  runApp(
    ServerDeckApp(
      runtime: runtime,
      store: store,
      features: () => store.features,
      capabilities: capabilities,
    ),
  );
  unawaited(runtime.start().then((_) => platform.acknowledgeLaunch()));
}

/// A hidden Flutter window need not receive a frame after database open.
/// Activation is driven by the owner lifecycle, independently of RuntimeView.
void startUnixOwnersWhenRunning(
  RuntimeCoordinator runtime,
  UpdateOwner Function() updates,
  void Function(bool) monitoring,
) {
  bool active = false;
  void changed() {
    if (runtime.acceptsOperations && !active) {
      active = true;
      monitoring(true);
      unawaited(updates().start());
    } else if (!runtime.acceptsOperations && active) {
      runtime.removeListener(changed);
      active = false;
      monitoring(false);
    } else if (runtime.state == RuntimeState.terminated) {
      runtime.removeListener(changed);
    }
  }

  runtime.addListener(changed);
  changed();
}

/// A retry from the blocked-shutdown screen has no pending OS exit request.
class UnixExit with WidgetsBindingObserver {
  UnixExit(this.runtime, this.closeWindow, {this.onQuit}) {
    runtime.addListener(_changed);
  }
  final RuntimeCoordinator runtime;
  final Future<void> Function() closeWindow;
  final void Function()? onQuit;
  int _pending = 0;
  void _changed() {
    if (runtime.state != RuntimeState.terminated) return;
    runtime.removeListener(_changed);
    if (_pending == 0) unawaited(closeWindow());
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    onQuit?.call();
    _pending++;
    try {
      await runtime.requestExit();
      return runtime.state == RuntimeState.terminated
          ? AppExitResponse.exit
          : AppExitResponse.cancel;
    } finally {
      _pending--;
    }
  }
}

class _UnixStore implements RuntimeStore, RuntimeCapability {
  _UnixStore(this.platform);
  final UnixPlatform platform;
  WorkspaceStore? _store;
  FeatureRuntime? features;
  late RuntimeCoordinator runtime;
  bool _stopped = false;
  @override
  String get id => 'unix-desktop';
  @override
  String get theme => _store?.theme ?? 'dark';
  @override
  Future<void> open() async {
    final secrets = await platform.acquire();
    if (_stopped) return;
    final store = _store ??= WorkspaceStore(
      dataRoot: platform.root,
      libraryPath: unixLibraryPath('isar'),
      flushAtomic: platform.metadata.flushAtomic,
      protectReceiptKey: (key) => secrets.protect(key, 'receipt-hmac.v1'),
    );
    platform.metadata.finishPublication();
    await store.open();
    if (_stopped) {
      store.stopAdmission();
      return;
    }
    if (features == null) {
      final repo = WorkspaceDomainRepository(store);
      final cipher = Uint8List.fromList(
        repo.read((r) => r.security.protectedReceiptHmacKey),
      );
      Uint8List? key;
      try {
        key = await secrets.openReceipt(cipher);
        if (_stopped) return;
        features = FeatureRuntime.unixDesktop(
          filePort: PlatformLocalFiles(platform.epoch),
          secrets: secrets,
          keyPicker: platform,
          ownerEpoch: platform.epoch,
          dataRoot: platform.root,
          repository: repo,
          signer: ReceiptSigner(key),
          isRunning: () => runtime.admitsNewWork,
          context: platform.context,
          pipePort: UnixPipe(platform.context, secrets),
          updatePort: platform.updater,
          updateActivity: runtime.updateActivity,
          cryptoPath: unixLibraryPath('serverdeck_crypto'),
        );
        final clock = Stopwatch()..start();
        features!.configureSync(
          browser: platform,
          availableStorageBytes: platform.availableStorageBytes,
          monotonicMicros: () => clock.elapsedMicroseconds,
        );
      } finally {
        cipher.fillRange(0, cipher.length, 0);
        key?.fillRange(0, key.length, 0);
        if (features == null) repo.disposeNotifications();
      }
    }
    await features!.initialize();
    if (!_stopped)
      runtime.bindAutomaticUpdates(
        features!.updates,
        features!.automaticUpdateBlocker,
      );
  }

  @override
  Future<void> stopAdmission() async {
    _stopped = true;
    _store?.stopAdmission();
    await features?.stopAdmission();
  }

  @override
  Future<void> finishWrites() async => await _store?.finishWrites();
  @override
  Future<void> cancelPending() async => await features?.cancelPending();
  @override
  Future<void> closeSessions() async => await features?.closeSessions();
  @override
  Future<void> drain() async => await features?.drain();
  @override
  Future<void> dispose() async => await features?.dispose();
  @override
  Future<void> close() async => await _store?.close();
}
