@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_factory.dart';
import 'package:how_many_mobile_meeple/analytics/consent_gated_analytics.dart';
import 'package:how_many_mobile_meeple/analytics/posthog_analytics.dart';

class _FakeBridge implements PostHogBridge {
  final List<(String, int)> variantRequests = [];
  Future<String?> Function(String flag) onVariant = (_) async => null;

  @override
  Future<String?> variant(String flag, int timeoutMs) {
    variantRequests.add((flag, timeoutMs));
    return onVariant(flag);
  }

  final List<String> captured = [];

  @override
  void start(String projectKey) {}

  @override
  void capture(String event, String propertiesJson) => captured.add(event);
}

void main() {
  test('no page bridge (mobile, blocked script) means no analytics', () {
    final analytics = createAnalytics(
      bridge: null,
      projectKey: 'phc_test',
      isEnabled: () => true,
    );

    expect(analytics, isA<NoopAnalytics>());
  });

  test('no project key (local config) means no analytics', () {
    for (final key in [null, '']) {
      final analytics = createAnalytics(
        bridge: _FakeBridge(),
        projectKey: key,
        isEnabled: () => true,
      );

      expect(analytics, isA<NoopAnalytics>(), reason: 'key: $key');
    }
  });

  test('bridge and key give PostHog behind the consent gate', () {
    final bridge = _FakeBridge();
    var enabled = false;
    final analytics = createAnalytics(
      bridge: bridge,
      projectKey: 'phc_test',
      isEnabled: () => enabled,
    );

    expect(analytics, isA<ConsentGatedAnalytics>());
    analytics.track('ignored_while_off');
    enabled = true;
    analytics.track('sent');
    expect(bridge.captured, ['sent']);
  });

  test('off the web there is no bridge', () {
    expect(createPostHogBridge(), isNull);
  });
}
