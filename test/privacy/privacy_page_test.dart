@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_consent.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/usage_stats_toggle.dart';
import 'package:how_many_mobile_meeple/privacy/privacy_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AnalyticsConsent> pumpPage(WidgetTester tester) async {
    final consent = await AnalyticsConsent.load();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: consent,
        child: const MaterialApp(home: PrivacyPage()),
      ),
    );
    return consent;
  }

  testWidgets('covers every section', (tester) async {
    await pumpPage(tester);

    for (final section in PrivacyPage.sections) {
      await tester.scrollUntilVisible(find.text(section.title), 200);
      expect(find.text(section.title), findsOneWidget);
    }
  });

  test('says the last cafe opened is kept', () {
    final kept = PrivacyPage.sections.firstWhere(
      (section) => section.title == 'Kept in your browser',
    );
    expect(kept.paragraphs.join(), contains('last cafe you opened'));
  });

  testWidgets('shows when it was last updated, and the BGG credit', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.textContaining(PrivacyPage.lastUpdated), findsOneWidget);
    expect(find.byType(BGGAttribution), findsOneWidget);
  });

  testWidgets('lets the reader opt out of usage stats on the page', (
    tester,
  ) async {
    final consent = await pumpPage(tester);

    final toggle = find.byType(Switch);
    await tester.dragUntilVisible(
      toggle,
      find.byType(ListView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(find.text(UsageStatsToggle.label), findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();

    expect(consent.enabled, isFalse);
  });
}
