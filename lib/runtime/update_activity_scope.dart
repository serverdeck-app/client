import 'package:flutter/widgets.dart';

import 'update_activity.dart';

class UpdateActivityScope extends InheritedWidget {
  const UpdateActivityScope({
    super.key,
    required this.activity,
    required super.child,
  });

  final UpdateActivity activity;

  static UpdateActivity? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<UpdateActivityScope>()
      ?.activity;

  @override
  bool updateShouldNotify(UpdateActivityScope oldWidget) =>
      activity != oldWidget.activity;
}

class UpdateDialogObserver extends NavigatorObserver {
  UpdateDialogObserver(this.activity);
  final UpdateActivity? activity;
  final _routes = <Route<dynamic>, VoidCallback>{};

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    final activity = this.activity;
    if (activity != null && route is PopupRoute<dynamic>) {
      _routes.putIfAbsent(route, () => activity.begin(UpdateBlocker.dialog));
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route)?.call();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _routes.remove(route)?.call();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _routes.remove(oldRoute)?.call();
    if (newRoute != null) didPush(newRoute, null);
  }

  void dispose() {
    for (final release in _routes.values) {
      release();
    }
    _routes.clear();
  }
}
