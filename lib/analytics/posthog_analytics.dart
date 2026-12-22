import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'analytics.dart';

/// The page-side half of the PostHog integration (web/analytics.js).
abstract class PostHogBridge {
  /// Loads posthog-js and initialises it with [projectKey]. Idempotent.
  void start(String projectKey);

  void capture(String event, String propertiesJson);
}

/// Sends events to PostHog through [bridge].
///
/// posthog-js is only loaded on the first event, so a visitor who opted out
/// before doing anything never contacts PostHog. A bridge failure (an ad
/// blocker, a script error) is swallowed: analytics must never break the app.
class PostHogAnalytics implements Analytics {
  static const String screenEvent = r'$screen';
  static const String screenNameProperty = r'$screen_name';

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

  void _send(String event, Map<String, Object> properties) {
    try {
      if (!_started) {
        bridge.start(projectKey);
        _started = true;
      }
      bridge.capture(event, jsonEncode(properties));
    } catch (error) {
      debugPrint('Analytics: dropped "$event": $error');
    }
  }
}
