import 'analytics.dart';

/// Forwards to [inner] only while [isEnabled] returns true.
///
/// Checked on every call, so switching "Share anonymous usage stats" off stops
/// events at once, with no restart. Nothing is sent while it is off, and the
/// inner tracker never starts if the user opted out before the first event.
class ConsentGatedAnalytics implements Analytics {
  final Analytics inner;
  final bool Function() isEnabled;

  ConsentGatedAnalytics(this.inner, {required this.isEnabled});

  @override
  void track(String event, [Map<String, Object> properties = const {}]) {
    if (isEnabled()) inner.track(event, properties);
  }

  @override
  void screen(String routePattern) {
    if (isEnabled()) inner.screen(routePattern);
  }

  /// No variant while opted out, so the visitor gets the default experience
  /// and isn't counted in any experiment.
  @override
  Future<String?> variant(String flag) async =>
      isEnabled() ? inner.variant(flag) : null;
}
