@Tags(['widget'])
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_page.dart';
import 'package:how_many_mobile_meeple/cafes/last_cafe.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/storage/stored_preferences.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';
import '../helpers/sync_mock_client.dart';
import 'cafe_fixtures.dart';

Map<String, Object> _game(int id, String name, double rating) => {
  'id': id,
  'name': name,
  'minplayers': 2,
  'maxplayers': 4,
  'maxplaytime': 45,
  'stats': {'average': rating},
};

void main() {
  late FakeAnalytics analytics;
  late AppModel model;
  late List<http.BaseRequest> requests;

  /// What each of the cafe's geeklists answers.
  late http.Response Function(String listId) answer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PartialLoads.instance.reset();
    analytics = FakeAnalytics();
    requests = [];
    answer = (listId) => http.Response(
      jsonEncode(
        listId == '111'
            ? [_game(1, 'Azul', 7.7), _game(2, 'Catan', 7.1)]
            : [_game(2, 'Catan', 7.1), _game(3, 'Brass', 8.6)],
      ),
      200,
    );
    HttpRetryClient.setTestClient(
      SyncMockClient((request) {
        final path = request.url.pathSegments;
        if (path.first != 'geeklist') return http.Response('', 404);
        requests.add(request);
        return answer(path.last);
      }),
    );
  });
  tearDown(() {
    HttpRetryClient.resetTestClient();
    PartialLoads.instance.reset();
  });

  Future<void> open(
    WidgetTester tester, {
    String id = 'leeds-cafe',
    CafeEntry via = CafeEntry.link,
    bool settle = true,
  }) async {
    model = AppModel();
    addTearDown(model.dispose);
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => CafePage(
            cafeId: id,
            openedVia: via,
            directory: cafeDirectory(),
            random: Random(1),
          ),
        ),
        GoRoute(
          path: '/cafe',
          builder: (_, _) => const Scaffold(body: Text('Picker')),
        ),
        GoRoute(
          path: '/game/:name/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Game ${state.pathParameters['id']}')),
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
    if (settle) await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) =>
      tester.getTopLeft(find.text(text)).dy;

  testWidgets('shows the cafe, and starts loading while the table answers', (
    tester,
  ) async {
    await open(tester, via: CafeEntry.picker);

    expect(find.text('Leeds'), findsOneWidget);
    expect(find.text('Show games'), findsOneWidget);
    expect(requests.map((r) => r.url.path), ['/geeklist/111', '/geeklist/222']);
    expect(await LastCafe.read(), 'leeds-cafe');
    // Never which cafe.
    expect(analytics.events.single.$1, 'cafe_opened');
    expect(analytics.events.single.$2, {'via': 'picker'});

    await tester.tap(find.text('Change cafe'));
    await tester.pumpAndSettle();
    expect(find.text('Picker'), findsOneWidget);
  });

  testWidgets('lists games from every list once, best rated first', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, '3'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Up to an hour'));
    await tester.pump();
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();

    expect(requests.last.headers['Bgg-Filter-Player-Count'], '3');
    expect(requests.last.headers['Bgg-Filter-Max-Duration'], '60');
    expect(find.text('3 players · Up to an hour'), findsOneWidget);
    expect(find.text('Catan'), findsOneWidget);
    expect(top(tester, 'Brass'), lessThan(top(tester, 'Azul')));
    expect(top(tester, 'Azul'), lessThan(top(tester, 'Catan')));

    await tester.tap(find.text('Brass'));
    await tester.pumpAndSettle();
    expect(find.text('Game 3'), findsOneWidget);
  });

  testWidgets('unchanged answers use the games already loaded', (tester) async {
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(requests, hasLength(2));

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Show games'), findsOneWidget);
  });

  testWidgets('Quick Pick offers one game, then a different one', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Quick Pick'));
    await tester.pumpAndSettle();

    String shown() => [
      'Azul',
      'Catan',
      'Brass',
    ].where((name) => find.text(name).evaluate().isNotEmpty).single;
    for (var i = 0; i < 5; i++) {
      final before = shown();
      await tester.tap(find.text('Pick another'));
      await tester.pumpAndSettle();
      expect(shown(), isNot(before));
    }
  });

  testWidgets('says when more games are on the way', (tester) async {
    answer = (_) => http.Response(
      jsonEncode([_game(1, 'Azul', 7.7)]),
      200,
      headers: {'bgg-complete': 'false', 'bgg-progress': '1/9'},
    );
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pump();

    expect(find.text('Azul'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PartialLoadStrip),
        matching: find.byType(LinearProgressIndicator),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('says when no games fit', (tester) async {
    answer = (_) => http.Response('[]', 200);
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(find.text('No games fit'), findsOneWidget);
  });

  testWidgets('can retry games that would not load', (tester) async {
    final works = answer;
    answer = (_) => http.Response('', 500);
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load this cafe's games"), findsOneWidget);

    answer = works;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Brass'), findsOneWidget);
  });

  testWidgets('sends an unknown cafe to the picker', (tester) async {
    await open(tester, id: 'nowhere');
    expect(find.text("We don't know that cafe"), findsOneWidget);
    expect(analytics.events, isEmpty);
    expect(await LastCafe.read(), isNull);

    await tester.tap(find.text('Find a cafe'));
    await tester.pumpAndSettle();
    expect(find.text('Picker'), findsOneWidget);
  });

  testWidgets("leaves the user's own sources and filters alone", (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final store = StoredPreferences(prefs);
    await store.saveItems(Items([Item('teqqles')]), 5);
    Map<String, Object?> saved() => {
      for (final key in prefs.getKeys())
        if (key.startsWith(Items.itemStoreNamePrefix)) key: prefs.get(key),
    };
    final before = saved();
    expect(before, isNotEmpty);

    await open(tester);
    final settings = model.settings.toString();
    await tester.tap(find.widgetWithText(ChoiceChip, '2'));
    await tester.pump();
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    expect(model.items.itemList, [Item('teqqles')]);
    expect(model.settings.toString(), settings);
    expect(saved(), before);
  });
}
