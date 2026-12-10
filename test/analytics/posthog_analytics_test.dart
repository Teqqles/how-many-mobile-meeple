@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/posthog_analytics.dart';

class _FakeBridge implements PostHogBridge {
  final List<String> started = [];
  final List<(String, String)> captured = [];
  bool throwOnCapture = false;

  @override
  void start(String projectKey) => started.add(projectKey);

  @override
  void capture(String event, String propertiesJson) {
    if (throwOnCapture) throw StateError('blocked');
    captured.add((event, propertiesJson));
  }
}

void main() {
  late _FakeBridge bridge;
  late PostHogAnalytics analytics;

  setUp(() {
    bridge = _FakeBridge();
    analytics = PostHogAnalytics(bridge, projectKey: 'phc_test');
  });

  test('does not load PostHog before the first event', () {
    expect(bridge.started, isEmpty);
  });

  test('starts PostHog once, on the first event', () {
    analytics.track('a');
    analytics.track('b');
    analytics.screen('/');

    expect(bridge.started, ['phc_test']);
  });

  test('sends event properties as JSON', () {
    analytics.track('source_added', {'type': 'collection', 'count': 2});

    final (event, json) = bridge.captured.single;
    expect(event, 'source_added');
    expect(jsonDecode(json), {'type': 'collection', 'count': 2});
  });

  test('sends a screen as a \$screen event with the route pattern', () {
    analytics.screen('/list/:payload');

    final (event, json) = bridge.captured.single;
    expect(event, r'$screen');
    expect(jsonDecode(json), {r'$screen_name': '/list/:payload'});
  });

  test('swallows bridge failures so analytics never breaks the app', () {
    bridge.throwOnCapture = true;

    expect(() => analytics.track('a'), returnsNormally);
  });
}
