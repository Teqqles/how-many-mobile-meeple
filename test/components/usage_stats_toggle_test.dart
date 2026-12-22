@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_consent.dart';
import 'package:how_many_mobile_meeple/components/usage_stats_toggle.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the switch on by default', (tester) async {
    final consent = await AnalyticsConsent.load();
    await tester.pumpWidget(
      _wrap(
        ChangeNotifierProvider.value(
          value: consent,
          child: const UsageStatsToggle(),
        ),
      ),
    );

    expect(find.text(UsageStatsToggle.label), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('tapping it opts out at once', (tester) async {
    final consent = await AnalyticsConsent.load();
    await tester.pumpWidget(
      _wrap(
        ChangeNotifierProvider.value(
          value: consent,
          child: const UsageStatsToggle(),
        ),
      ),
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(consent.enabled, isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('renders nothing without consent provided', (tester) async {
    await tester.pumpWidget(_wrap(const UsageStatsToggle()));

    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('its info button opens the privacy page', (tester) async {
    final consent = await AnalyticsConsent.load();
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: ChangeNotifierProvider.value(
              value: consent,
              child: const UsageStatsToggle(),
            ),
          ),
        ),
        GoRoute(
          path: r.Router.privacyRoute,
          builder: (_, _) => const Text('privacy page'),
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.byTooltip(UsageStatsToggle.infoTooltip));
    await tester.pumpAndSettle();

    expect(find.text('privacy page'), findsOneWidget);
  });
}
