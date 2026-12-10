import 'posthog_analytics.dart';

/// Off the web there is no posthog-js, so no bridge.
PostHogBridge? createPostHogBridge() => null;
