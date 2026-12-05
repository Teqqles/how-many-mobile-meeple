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
    final pattern = router.routerDelegate.currentConfiguration.fullPath;
    if (pattern.isEmpty || pattern == _lastPattern) return;
    _lastPattern = pattern;
    analytics.screen(pattern);
  }
}
