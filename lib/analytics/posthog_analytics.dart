import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'analytics.dart';

/// The page-side half of the PostHog integration (web/analytics.js).
abstract class PostHogBridge {
  /// Loads posthog-js and initialises it with [projectKey]. Idempotent.
  void start(String projectKey);

  void capture(String event, String propertiesJson);

  /// Resolves to the variant of [flag] once flags load, or null if they don't
  /// load within [timeoutMs]. After a timeout the page doesn't read the flag
  /// at all, so a late answer never records an exposure that wasn't acted on.
  Future<String?> variant(String flag, int timeoutMs);
}

/// Sends events to PostHog through [bridge].
///
/// posthog-js is only loaded on the first event, so a visitor who opted out
/// before doing anything never contacts PostHog. A bridge failure (an ad
/// blocker, a script error) is swallowed: analytics must never break the app.
class PostHogAnalytics implements Analytics {
  static const String screenEvent = r'$screen';
  static const String screenNameProperty = r'$screen_name';

  /// How long to wait for flags to load before giving up on a variant.
  static const Duration variantTimeout = Duration(milliseconds: 500);

  final PostHogBridge bridge;
  final String projectKey;
  bool _started = false;

  PostHogAnalytics(this.bridge, {required this.projectKey});

  @override
  void track(String event, [Map<String, Object> properties = const {}]) {
    _send(event, properties);
  }

  @override
  void screen(String routePattern) {
    _send(screenEvent, {screenNameProperty: routePattern});
  }

  @override
  Future<String?> variant(String flag) async {
    try {
      _ensureStarted();
      return await bridge.variant(flag, variantTimeout.inMilliseconds);
    } catch (error) {
      debugPrint('Analytics: no variant for "$flag": $error');
      return null;
    }
  }

  void _send(String event, Map<String, Object> properties) {
    try {
      _ensureStarted();
      bridge.capture(event, jsonEncode(properties));
    } catch (error) {
      debugPrint('Analytics: dropped "$event": $error');
    }
  }

  void _ensureStarted() {
    if (_started) return;
    bridge.start(projectKey);
    _started = true;
  }
}
