@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_directory.dart';
import 'package:how_many_mobile_meeple/cafes/last_cafe.dart';
import 'package:how_many_mobile_meeple/guided_flow/step1_select_source.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cafes/cafe_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CafeDirectory.instance = cafeDirectory();
  });
  tearDown(() => CafeDirectory.instance = CafeDirectory());

  Future<void> open(
    WidgetTester tester, {
    double width = 360,
    bool offerCafes = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(
              child: Step1SelectSource(offerCafes: offerCafes),
            ),
          ),
        ),
        GoRoute(
          path: '/cafe',
          builder: (_, _) => const Scaffold(body: Text('Picker')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppModel(),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the cafe tab opens the picker and asks for no source', (
    tester,
  ) async {
    await open(tester);
    expect(find.textContaining('add at least one source'), findsOneWidget);
    await tester.tap(find.text('BG Cafe'));
    await tester.pumpAndSettle();
    expect(find.textContaining('add at least one source'), findsNothing);
    await tester.tap(find.text('Find a Cafe'));
    await tester.pumpAndSettle();
    expect(find.text('Picker'), findsOneWidget);
  });

  testWidgets('every tab has the way back to the last cafe', (tester) async {
    await LastCafe.remember('leeds-cafe');
    await open(tester);
    for (final tab in ['Trending', 'Collection', 'Geeklist', 'BG Cafe']) {
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
      expect(find.text('Back to Café Leeds'), findsOneWidget, reason: tab);
    }
  });

  testWidgets('leaves cafes out where only sources will do', (tester) async {
    SharedPreferences.setMockInitialValues({
      'step1_selected_tab': 3,
      LastCafe.storageKey: 'leeds-cafe',
    });
    await open(tester, offerCafes: false);
    expect(find.text('BG Cafe'), findsNothing);
    expect(find.textContaining('Back to'), findsNothing);
    expect(find.text('Use Trending Games'), findsOneWidget);
  });

  for (final width in [320.0, 412.0, 1200.0]) {
    testWidgets('the tabs fit a screen $width wide', (tester) async {
      await open(tester, width: width);
      expect(tester.takeException(), isNull);
      expect(tester.getBottomRight(find.text('BG Cafe')).dx, lessThan(width));
    });
  }
}
