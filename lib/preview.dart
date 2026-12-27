import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppExitResponse, AppExitType;

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'crypto/native_crypto.dart';
import 'domain/mutation_receipts.dart';
import 'runtime/capability.dart';
import 'runtime/feature_runtime.dart';
import 'runtime/platform_ports.dart';
import 'runtime/runtime_coordinator.dart';
import 'runtime/unix_preview.dart';
import 'storage/domain_repository.dart';
import 'storage/workspace_store.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (!Platform.isLinux && !Platform.isMacOS)
    throw UnsupportedError('Unix preview only');
  final platform = PreviewPlatform(FeatureRuntime.newId());
  final store = _PreviewStore(platform);
  const capabilities = PlatformCapabilities.unixPreview;
  final runtime = RuntimeCoordinator(
    platform: platform,
    store: store,
    epoch: platform.epoch,
    capabilities: capabilities,
  );
  store.running = () => runtime.acceptsOperations;
  runtime.register(store);
  final binding = WidgetsBinding.instance;
  binding.addObserver(
    PreviewExit(runtime, () async {
      await binding.exitApplication(AppExitType.required);
    }),
  );
  runApp(
    ServerDeckApp(
      runtime: runtime,
      store: store,
      features: () => store.features,
      capabilities: capabilities,
    ),
  );
  unawaited(runtime.start());
}

/// A retry from the blocked-shutdown screen has no pending OS exit request.
class PreviewExit with WidgetsBindingObserver {
  PreviewExit(this.runtime, this.closeWindow) {
    runtime.addListener(_changed);
  }
  final RuntimeCoordinator runtime;
  final Future<void> Function() closeWindow;
  int _pending = 0;
  void _changed() {
    if (runtime.state != RuntimeState.terminated) return;
    runtime.removeListener(_changed);
    if (_pending == 0) unawaited(closeWindow());
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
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

class _PreviewStore implements RuntimeStore, RuntimeCapability {
  _PreviewStore(this.platform);
  final PreviewPlatform platform;
  WorkspaceStore? _store;
  FeatureRuntime? features;
  late bool Function() running;
  bool _stopped = false;
  @override
  String get id => 'unix-preview';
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
        features = FeatureRuntime.unixPreview(
          secrets: secrets,
          keyPicker: platform,
          ownerEpoch: platform.epoch,
          dataRoot: platform.root,
          repository: repo,
          signer: ReceiptSigner(key),
          isRunning: running,
          cryptoPath: unixLibraryPath('serverdeck_crypto'),
        );
      } finally {
        cipher.fillRange(0, cipher.length, 0);
        key?.fillRange(0, key.length, 0);
        if (features == null) repo.disposeNotifications();
      }
    }
    await features!.initialize();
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
