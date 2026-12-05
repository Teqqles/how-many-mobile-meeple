@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/consent_gated_analytics.dart';

import '../helpers/fake_analytics.dart';

void main() {
  late FakeAnalytics inner;
  late bool enabled;
  late ConsentGatedAnalytics analytics;

  setUp(() {
    inner = FakeAnalytics();
    enabled = true;
    analytics = ConsentGatedAnalytics(inner, isEnabled: () => enabled);
  });

  test('forwards events and screens while enabled', () {
    analytics.track('search_shared', {'via': 'sheet'});
    analytics.screen('/list/:payload');

    expect(inner.events.single.$1, 'search_shared');
    expect(inner.events.single.$2, {'via': 'sheet'});
    expect(inner.screens, ['/list/:payload']);
  });

  test('sends nothing while disabled', () {
    enabled = false;

    analytics.track('search_shared');
    analytics.screen('/list/:payload');

    expect(inner.events, isEmpty);
    expect(inner.screens, isEmpty);
  });

  test('reads consent on every call, so a change applies at once', () {
    analytics.track('first');
    enabled = false;
    analytics.track('second');
    enabled = true;
    analytics.track('third');

    expect(inner.events.map((e) => e.$1), ['first', 'third']);
  });
}
