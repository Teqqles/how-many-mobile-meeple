import 'package:go_router/go_router.dart';

import 'analytics.dart';

/// Reports a screen view each time [router] settles on a new route.
///
/// Sends the matched route pattern (`/list/:payload`), never the location
/// (`/list/teqqles?...`), which carries usernames and filters. Repeat
/// notifications for the same pattern (e.g. a filter change rewriting the
/// query) aren't new screens and are skipped.
class ScreenTracker {
  final GoRouter router;
  final Analytics analytics;
  String? _lastPattern;

  ScreenTracker(this.router, this.analytics);

  void start() {
    router.routerDelegate.addListener(_report);
    _report();
  }

  void dispose() {
    router.routerDelegate.removeListener(_report);
  }

  void _report() {
    final pattern = _visiblePattern(router.routerDelegate.currentConfiguration);
    if (pattern.isEmpty || pattern == _lastPattern) return;
    _lastPattern = pattern;
    analytics.screen(pattern);
  }

  /// The pattern of the screen on top. A match list's own `fullPath` leaves out
  /// pushed routes, so for those it is read from the pushed match instead.
  static String _visiblePattern(RouteMatchList configuration) {
    if (configuration.isEmpty) return '';
    final top = configuration.matches.last;
    return top is ImperativeRouteMatch
        ? top.matches.fullPath
        : configuration.fullPath;
  }
}
