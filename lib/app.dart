import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'runtime/runtime_coordinator.dart';
import 'runtime/runtime_view.dart';
import 'runtime/capability.dart';
import 'theme/brand_theme.dart';
import 'runtime/feature_runtime.dart';
import 'runtime/platform_ports.dart';
import 'runtime/update_activity_scope.dart';

class ServerDeckApp extends StatefulWidget {
  const ServerDeckApp({
    super.key,
    required this.runtime,
    required this.store,
    this.features,
    this.capabilities = PlatformCapabilities.windows,
  });
  final RuntimeCoordinator runtime;
  final RuntimeStore store;
  final FeatureRuntime? Function()? features;
  final PlatformCapabilities capabilities;
  @override
  State<ServerDeckApp> createState() => _ServerDeckAppState();
}

class _ServerDeckAppState extends State<ServerDeckApp> {
  late UpdateDialogObserver _dialogs = _newObserver();
  UpdateDialogObserver _newObserver() => UpdateDialogObserver(
    widget.capabilities.supportsUpdates ? widget.runtime.updateActivity : null,
  );

  @override
  void didUpdateWidget(covariant ServerDeckApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.runtime != oldWidget.runtime ||
        widget.capabilities != oldWidget.capabilities) {
      _dialogs.dispose();
      _dialogs = _newObserver();
    }
  }

  @override
  void dispose() {
    _dialogs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.runtime,
    builder: (context, _) => MaterialApp(
      key: ObjectKey(widget.runtime),
      title: 'ServerDeck',
      debugShowCheckedModeBanner: false,
      theme: BrandTheme.light,
      darkTheme: BrandTheme.dark,
      themeMode: widget.store.theme == 'light'
          ? ThemeMode.light
          : ThemeMode.dark,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorObservers: [_dialogs],
      builder: (context, child) => widget.capabilities.supportsUpdates
          ? UpdateActivityScope(
              activity: widget.runtime.updateActivity,
              child: child!,
            )
          : widget.capabilities == PlatformCapabilities.unixPreview
          ? child!
          : MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: _AndroidTextScaler(
                  MediaQuery.textScalerOf(context),
                ),
              ),
              child: child!,
            ),
      home: RuntimeView(
        runtime: widget.runtime,
        features: widget.features?.call(),
        capabilities: widget.capabilities,
      ),
    ),
  );
}

/// Raise 12–13 sp captions to body size before Android applies its own scale.
final class _AndroidTextScaler extends TextScaler {
  const _AndroidTextScaler(this.system);
  final TextScaler system;

  @override
  double scale(double fontSize) => system.scale(
    fontSize < 12
        ? fontSize * 14 / 12
        : fontSize < 14
        ? 14
        : fontSize,
  );

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _AndroidTextScaler && other.system == system;

  @override
  int get hashCode => system.hashCode;
}
