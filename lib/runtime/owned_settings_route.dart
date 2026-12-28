import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'update_activity.dart';
import 'update_activity_scope.dart';

/// A single owner-bound settings page. Its nested Navigator owns every child prompt.
class OwnedSettingsRoute {
  MaterialPageRoute<void>? _route;
  NavigatorState? _navigator;
  bool _retired = false;
  bool get isOpen => _route != null && !_retired;

  Future<void> show(
    BuildContext context, {
    required Widget child,
    String title = 'Настройки приложения',
    required VoidCallback onChanged,
    UpdateActivity? updateActivity,
  }) async {
    if (_retired || _route != null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final dialogs = UpdateDialogObserver(updateActivity);
    late final MaterialPageRoute<void> route;
    final nested = GlobalKey<NavigatorState>();
    final content = Navigator(
      key: nested,
      observers: [dialogs],
      onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => child),
    );
    void back() {
      if (route.isCurrent) navigator.maybePop();
    }

    route = MaterialPageRoute<void>(
      builder: (context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): back},
        child: Scaffold(
          appBar: AppBar(
            leading: BackButton(onPressed: back),
            title: Text(title),
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Padding(
                  padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width >= 840 ? 32 : 16,
                  ),
                  child: NavigatorPopHandler<void>(
                    onPopWithResult: (_) => nested.currentState?.maybePop(),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _route = route;
    _navigator = navigator;
    // The page can contain unsaved forms. Popup observers only cover prompts.
    final release = updateActivity?.begin(UpdateBlocker.dialog);
    onChanged();
    try {
      await navigator.push<void>(route);
    } finally {
      dialogs.dispose();
      release?.call();
      if (identical(_route, route)) {
        _route = null;
        _navigator = null;
        onChanged();
      }
    }
  }

  void retire() {
    _retired = true;
    final route = _route, navigator = _navigator;
    _route = null;
    _navigator = null;
    if (route == null || navigator == null) return;
    // Retirement also occurs during owner build/dispose: mutate Navigator later.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}
