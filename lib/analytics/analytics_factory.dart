import 'analytics.dart';
import 'consent_gated_analytics.dart';
import 'posthog_analytics.dart';

export 'posthog_bridge_stub.dart'
    if (dart.library.js_interop) 'posthog_bridge_web.dart';

/// Picks the app's analytics: PostHog when there is a page bridge (web) and a
/// project key, gated by the user's opt-out setting; otherwise a no-op. Local
/// config carries no key, so development never sends events.
Analytics createAnalytics({
  required PostHogBridge? bridge,
  required String? projectKey,
  required bool Function() isEnabled,
}) {
  if (bridge == null || projectKey == null || projectKey.isEmpty) {
    return const NoopAnalytics();
  }
  return ConsentGatedAnalytics(
    PostHogAnalytics(bridge, projectKey: projectKey),
    isEnabled: isEnabled,
  );
}
