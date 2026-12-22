@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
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

  test('passes variant requests through while enabled', () async {
    inner.onVariant = (_) async => 'advanced';

    expect(await analytics.variant('home-default-mode'), 'advanced');
    expect(inner.variantRequests, ['home-default-mode']);
  });

  test('gives no variant, and asks no one, while disabled', () async {
    enabled = false;
    inner.onVariant = (_) async => 'advanced';

    expect(await analytics.variant('home-default-mode'), isNull);
    expect(inner.variantRequests, isEmpty);
  });

  test('NoopAnalytics never has a variant', () async {
    expect(await const NoopAnalytics().variant('home-default-mode'), isNull);
  });
}
