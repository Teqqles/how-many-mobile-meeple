@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_consent.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('is on by default', () async {
    SharedPreferences.setMockInitialValues({});

    final consent = await AnalyticsConsent.load();

    expect(consent.enabled, isTrue);
  });

  test('an opt-out survives a reload', () async {
    SharedPreferences.setMockInitialValues({});
    final consent = await AnalyticsConsent.load();

    await consent.setEnabled(false);
    final reloaded = await AnalyticsConsent.load();

    expect(reloaded.enabled, isFalse);
  });

  test('notifies listeners only on a real change', () async {
    SharedPreferences.setMockInitialValues({});
    final consent = await AnalyticsConsent.load();
    var notified = 0;
    consent.addListener(() => notified++);

    await consent.setEnabled(true);
    await consent.setEnabled(false);
    await consent.setEnabled(false);

    expect(notified, 1);
  });
}
