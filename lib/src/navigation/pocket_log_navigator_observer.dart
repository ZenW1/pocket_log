import 'package:flutter/widgets.dart';

import '../core/observable_list.dart';

/// Names a route for the debug tool. Return `null` to use the default.
typedef PocketLogRouteLabel = String? Function(Route<dynamic> route);

/// Tracks the app's route stack for the debug tool's Navigation page, and
/// tells the network log which screen made each request.
///
/// Register it on your app's navigator:
///
/// ```dart
/// MaterialApp(navigatorObservers: [PocketLog.instance.navigatorObserver])
/// ```
class PocketLogNavigatorObserver extends NavigatorObserver {
  /// Creates an observer that names routes with [routeLabel] when given.
  PocketLogNavigatorObserver({this.routeLabel});

  /// Overrides how a route is named; by default its `settings.name`, or its
  /// type when it has none.
  PocketLogRouteLabel? routeLabel;

  /// The active routes, bottom first.
  final ObservableList<Route<dynamic>> routes = ObservableList();

  /// The route on top, dialogs and sheets included; `null` while there is none.
  Route<dynamic>? get currentRoute =>
      routes.isEmpty ? null : routes[routes.length - 1];

  /// The label of the route on top, ignoring dialogs and sheets above it.
  String? get currentPageLabel {
    for (final route in routes.items.reversed) {
      if (!isOverlayRoute(route)) return labelOf(route);
    }
    return currentRoute == null ? null : labelOf(currentRoute!);
  }

  /// The name the debug tool shows for [route].
  String labelOf(Route<dynamic> route) =>
      routeLabel?.call(route) ??
      route.settings.name ??
      route.runtimeType.toString();

  /// Whether [route] is a dialog, sheet or menu rather than a page.
  bool isOverlayRoute(Route<dynamic> route) => route is PopupRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    routes.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute == null) {
      if (oldRoute != null) routes.remove(oldRoute);
      return;
    }
    final index = oldRoute == null ? -1 : routes.items.indexOf(oldRoute);
    if (index == -1) {
      routes.add(newRoute);
    } else {
      routes
        ..removeAt(index)
        ..insert(index, newRoute);
    }
  }
}
