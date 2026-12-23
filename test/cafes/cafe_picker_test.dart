@Tags(['widget'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_directory.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_picker.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/play_log/places.dart';
import 'package:provider/provider.dart' hide Locator;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';
import '../helpers/sync_mock_client.dart';
import 'cafe_fixtures.dart';

const Position _inYork = (latitude: 53.9601, longitude: -1.0933, accuracy: 20);
const Position _inLeeds = (latitude: 53.7997, longitude: -1.5492, accuracy: 20);

void main() {
  late FakeAnalytics analytics;
  late List<Uri> opened;
  late List<(String, Object?)> visited;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HttpRetryClient.setTestClient(
      SyncMockClient((_) => http.Response('', 404)),
    );
    analytics = FakeAnalytics();
    opened = [];
    visited = [];
  });
  tearDown(HttpRetryClient.resetTestClient);

  Future<void> open(
    WidgetTester tester, {
    CafeDirectory? directory,
    Locator? locator,
    bool allowed = false,
  }) async {
    final model = AppModel();
    addTearDown(model.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Scaffold(
            body: CafePicker(
              directory: directory ?? cafeDirectory(),
              locator: locator,
              isLocationAllowed: () async => allowed,
              openLink: opened.add,
            ),
          ),
        ),
        GoRoute(
          path: '/cafe/:id',
          builder: (_, state) {
            visited.add((state.uri.path, state.extra));
            return const Scaffold(body: Text('Cafe page'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<Analytics>.value(value: analytics),
          ChangeNotifierProvider<AppModel>.value(value: model),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
  }

  /// Whether York's cafe is listed above Leeds's.
  bool yorkFirst(WidgetTester tester) =>
      tester.getTopLeft(find.text('York Dice')).dy <
      tester.getTopLeft(find.text('Café Leeds')).dy;

  testWidgets('lists cafes by town, and opens the one tapped', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isFalse);
    expect(find.text('Use my location'), findsNothing);
    expect(find.byTooltip('Use my location'), findsNothing);

    await tester.tap(find.text('York Dice'));
    await tester.pumpAndSettle();
    expect(visited.last, ('/cafe/york-cafe', 'picker'));
  });

  testWidgets('waits for the list, and can retry it', (tester) async {
    final first = Completer<http.Response>();
    var asked = 0;
    await open(
      tester,
      directory: CafeDirectory(
        client: _FutureClient(
          () => asked++ == 0 ? first.future : Future.value(cafeListResponse()),
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    first.complete(http.Response('', 500));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load cafes"), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('York Dice'), findsOneWidget);
  });

  testWidgets('puts the nearest first once asked where you are', (
    tester,
  ) async {
    await open(tester, locator: () async => _inYork);
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isFalse);

    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isTrue);
    expect(find.text('0.4 km'), findsOneWidget);
    expect(analytics.events.single.$1, 'cafe_location_used');
    expect(analytics.events.single.$2, isEmpty);
  });

  testWidgets('can be asked again from the search box as you move', (
    tester,
  ) async {
    final found = [
      Completer<Position>(),
      Completer<Position>()..complete(_inYork),
    ];
    var asked = 0;
    await open(tester, locator: () => found[asked++].future);
    await tester.pumpAndSettle();
    final button = find.descendant(
      of: find.byType(TextField),
      matching: find.byTooltip('Use my location'),
    );

    await tester.tap(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump();
    expect(asked, 1, reason: 'one search for the user at a time');

    found.first.complete(_inLeeds);
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isFalse);
    expect(find.text('Use my location'), findsNothing);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isTrue);
    expect(analytics.events.map((event) => event.$1), [
      'cafe_location_used',
      'cafe_location_used',
    ]);
  });

  testWidgets('puts the nearest first untouched when already allowed', (
    tester,
  ) async {
    await open(tester, locator: () async => _inYork, allowed: true);
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isTrue);
    expect(analytics.events, isEmpty);
  });

  testWidgets('keeps the town order when location is refused', (tester) async {
    await open(tester, locator: () async => throw Exception('refused'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();
    expect(yorkFirst(tester), isFalse);
    expect(find.textContaining("Couldn't find where you are"), findsOneWidget);
  });

  testWidgets('searches by name or town, and offers to suggest one', (
    tester,
  ) async {
    await open(tester);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'cafe l');
    await tester.pump();
    expect(find.text('Café Leeds'), findsOneWidget);
    expect(find.text('York Dice'), findsNothing);

    await tester.enterText(find.byType(TextField), 'atlantis');
    await tester.pump();
    expect(find.text('No cafes match'), findsOneWidget);
    await tester.tap(find.text('Suggest a cafe'));
    expect(opened, [CafePicker.suggestLink]);
  });
}

class _FutureClient extends SyncMockClient {
  final Future<http.Response> Function() _answer;

  _FutureClient(this._answer) : super((_) => http.Response('', 500));

  @override
  Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _answer();
}
