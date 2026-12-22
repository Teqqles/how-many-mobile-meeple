@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/posthog_analytics.dart';

class _FakeBridge implements PostHogBridge {
  final List<(String, int)> variantRequests = [];
  Future<String?> Function(String flag) onVariant = (_) async => null;

  @override
  Future<String?> variant(String flag, int timeoutMs) {
    variantRequests.add((flag, timeoutMs));
    return onVariant(flag);
  }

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

  group('variant', () {
    test('starts PostHog and asks the page for the flag', () async {
      bridge.onVariant = (_) async => 'advanced';

      final variant = await analytics.variant('home-default-mode');

      expect(variant, 'advanced');
      expect(bridge.started, ['phc_test']);
      expect(bridge.variantRequests, [
        ('home-default-mode', PostHogAnalytics.variantTimeout.inMilliseconds),
      ]);
    });

    test('a bridge failure reads as no variant', () async {
      bridge.onVariant = (_) => Future.error(StateError('blocked'));

      expect(await analytics.variant('home-default-mode'), isNull);
    });

    test('a bridge that throws synchronously reads as no variant', () async {
      bridge.onVariant = (_) => throw StateError('blocked');

      expect(await analytics.variant('home-default-mode'), isNull);
    });
  });
}
