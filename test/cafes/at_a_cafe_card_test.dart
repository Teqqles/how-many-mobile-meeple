@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/cafes/at_a_cafe_card.dart';
import 'package:how_many_mobile_meeple/cafes/last_cafe.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cafe_fixtures.dart';

void main() {
  late List<(String, Object?)> visited;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    visited = [];
  });

  Future<void> pump(WidgetTester tester) async {
    Widget visit(BuildContext _, GoRouterState state) {
      visited.add((state.uri.path, state.extra));
      return const Scaffold();
    }

    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              Scaffold(body: AtACafeCard(directory: cafeDirectory())),
        ),
        GoRoute(path: '/cafe', builder: visit),
        GoRoute(path: '/cafe/:id', builder: visit),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
  }

  testWidgets('opens the picker', (tester) async {
    await pump(tester);
    expect(find.textContaining('Back to'), findsNothing);
    await tester.tap(find.text('At a cafe?'));
    await tester.pumpAndSettle();
    expect(visited.last, ('/cafe', null));
  });

  testWidgets('offers the way back to the last cafe', (tester) async {
    await LastCafe.remember('leeds-cafe');
    await pump(tester);
    await tester.tap(find.text('Back to Café Leeds'));
    await tester.pumpAndSettle();
    expect(visited.last, ('/cafe/leeds-cafe', 'remembered'));
  });

  testWidgets('forgets a cafe that has left the list', (tester) async {
    await LastCafe.remember('closed-cafe');
    await pump(tester);
    expect(find.textContaining('Back to'), findsNothing);
    expect(await LastCafe.read(), isNull);
  });
}
