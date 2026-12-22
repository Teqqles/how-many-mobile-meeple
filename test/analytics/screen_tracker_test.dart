@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/screen_tracker.dart';

import '../helpers/fake_analytics.dart';

GoRouter _router() => GoRouter(
  routes: [
    GoRoute(path: '/', builder: (_, _) => const Text('home')),
    GoRoute(path: '/list', builder: (_, _) => const Text('list')),
    GoRoute(path: '/list/:payload', builder: (_, _) => const Text('list')),
    GoRoute(path: '/help', builder: (_, _) => const Text('help')),
  ],
);

void main() {
  late GoRouter router;
  late FakeAnalytics analytics;
  late ScreenTracker tracker;

  Future<void> pumpApp(WidgetTester tester) async {
    router = _router();
    analytics = FakeAnalytics();
    tracker = ScreenTracker(router, analytics)..start();
    addTearDown(tracker.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('reports the initial screen', (tester) async {
    await pumpApp(tester);

    expect(analytics.screens, ['/']);
  });

  testWidgets('reports the route pattern, never the username or filters', (
    tester,
  ) async {
    await pumpApp(tester);

    router.go('/list/teqqles+dragonc?filterNumberOfPlayers=2');
    await tester.pumpAndSettle();

    expect(analytics.screens.last, '/list/:payload');
    expect(analytics.screens.join(), isNot(contains('teqqles')));
    expect(analytics.screens.join(), isNot(contains('filter')));
  });

  testWidgets('skips repeats of the same screen', (tester) async {
    await pumpApp(tester);

    router.go('/list/teqqles');
    await tester.pumpAndSettle();
    router.go('/list/teqqles?filterNumberOfPlayers=3');
    await tester.pumpAndSettle();
    router.go('/help');
    await tester.pumpAndSettle();

    expect(analytics.screens, ['/', '/list/:payload', '/help']);
  });

  testWidgets('reports a pushed screen, and the one returned to', (
    tester,
  ) async {
    await pumpApp(tester);

    router.push('/help');
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();

    expect(analytics.screens, ['/', '/help', '/']);
  });

  testWidgets('reports a pushed route by pattern, through stacked pushes', (
    tester,
  ) async {
    await pumpApp(tester);

    router.push('/help');
    await tester.pumpAndSettle();
    router.push('/list/teqqles?filterNumberOfPlayers=2');
    await tester.pumpAndSettle();

    expect(analytics.screens, ['/', '/help', '/list/:payload']);
  });

  testWidgets('reports a screen that replaces another', (tester) async {
    await pumpApp(tester);

    router.pushReplacement('/list/teqqles');
    await tester.pumpAndSettle();

    expect(analytics.screens, ['/', '/list/:payload']);
  });

  testWidgets('stops reporting after dispose', (tester) async {
    await pumpApp(tester);
    tracker.dispose();

    router.go('/help');
    await tester.pumpAndSettle();

    expect(analytics.screens, ['/']);
  });
}
