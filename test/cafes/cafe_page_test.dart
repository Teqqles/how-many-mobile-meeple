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
import 'package:how_many_mobile_meeple/cafes/cafe_game_list.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_library.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_page.dart';
import 'package:how_many_mobile_meeple/cafes/last_cafe.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';
import 'package:how_many_mobile_meeple/components/qr_code_image.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/storage/stored_preferences.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../helpers/fake_analytics.dart';
import '../helpers/sync_mock_client.dart';
import 'cafe_fixtures.dart';

Map<String, Object> _game(int id, String name, double rating) => {
  'id': id,
  'name': name,
  'minplayers': 2,
  'maxplayers': 4,
  'maxplaytime': id * 30,
  'stats': {'average': rating, 'averageweight': 4 - id},
};

/// Storage that won't take the last cafe.
class _NoLastCafeStore extends InMemorySharedPreferencesStore {
  _NoLastCafeStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      key.endsWith(LastCafe.storageKey)
      ? Future.error(Exception('full'))
      : super.setValue(valueType, key, value);
}

void main() {
  late FakeAnalytics analytics;
  late AppModel model;
  late List<http.BaseRequest> requests;
  late List<Uri> opened;

  /// Requests for anything but the cafe's geeklists.
  late List<String> others;

  /// What each of the cafe's geeklists answers.
  late http.Response Function(String listId) answer;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PartialLoads.instance.reset();
    analytics = FakeAnalytics();
    CafeLibrary.forgetAll();
    requests = [];
    opened = [];
    others = [];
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
        if (path.first != 'geeklist') {
          others.add(request.url.path);
          return http.Response('', 404);
        }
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
            openLink: opened.add,
          ),
        ),
        GoRoute(
          path: '/cafe',
          builder: (_, _) => const Scaffold(body: Text('Picker')),
        ),
        GoRoute(
          path: '/cafe/:id/game/:gameId',
          builder: (_, state) =>
              Scaffold(body: Text('Game ${state.pathParameters['gameId']}')),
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

  testWidgets('asks for every game until told how many are playing', (
    tester,
  ) async {
    await open(tester);
    const playerCount = 'Bgg-Filter-Player-Count';
    expect(requests.last.headers.keys, isNot(contains(playerCount)));
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(find.text('Any number of players · Any length'), findsOneWidget);
  });

  testWidgets('shows each figure, and sorts by any of them', (tester) async {
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(find.text('2-4'), findsNWidgets(3));
    expect(find.text('90m'), findsOneWidget);
    expect(find.text('8.6'), findsOneWidget);
    expect(find.text('3.0'), findsOneWidget);

    List<String> order() =>
        ['Azul', 'Brass', 'Catan']
          ..sort((a, b) => top(tester, a).compareTo(top(tester, b)));
    Future<void> sort(String by) async {
      await tester.tap(find.byTooltip('Sort by $by'));
      await tester.pump();
    }

    await sort('time');
    expect(order(), ['Azul', 'Catan', 'Brass']);
    await sort('time');
    expect(order(), ['Brass', 'Catan', 'Azul']);
    await sort('difficulty');
    expect(order(), ['Brass', 'Catan', 'Azul']);
    await sort('name');
    expect(order(), ['Azul', 'Brass', 'Catan']);
    final sorted = analytics.events.where((e) => e.$1 == 'sort_changed');
    expect(sorted.first.$2, {'field': 'maxPlaytime', 'direction': 'asc'});
  });

  testWidgets('shows no rating for a game without one', (tester) async {
    answer = (_) => http.Response(jsonEncode([_game(1, 'Azul', 0)]), 200);
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(find.text('-'), findsOneWidget);
    expect(find.text('0.0'), findsNothing);
  });

  testWidgets('opens where the last cafe cannot be stored', (tester) async {
    SharedPreferencesStorePlatform.instance = _NoLastCafeStore();
    await open(tester);
    expect(find.text('Leeds'), findsOneWidget);
    expect(find.text('Show games'), findsOneWidget);
  });

  testWidgets('the list fills a wide screen', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CafeGameList)).width, 1600);
    expect(find.text('1h, 30m'), findsOneWidget);
  });

  testWidgets('fits a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await open(tester);
    await tester.tap(find.text('Quick Pick'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('How about…'), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all games'));
    await tester.pumpAndSettle();
    expect(find.text('Brass'), findsOneWidget);
  });

  testWidgets('links to the map and the website', (tester) async {
    await open(tester);
    await tester.tap(find.text('Map'));
    await tester.tap(find.text('Website'));
    expect(opened.first.host, 'www.google.com');
    expect(opened.first.queryParameters['query'], 'Café Leeds, Leeds');
    expect(opened.last, Uri.parse('https://cafe.example/'));

    await tester.pumpWidget(const SizedBox());
    await open(tester, id: 'york-cafe');
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Website'), findsNothing);
  });

  testWidgets("shows a QR code for the cafe's page", (tester) async {
    await open(tester);
    await tester.tap(find.text('QR code'));
    await tester.pumpAndSettle();
    expect(find.byType(QrCodeImage), findsOneWidget);
    expect(find.text('Save image'), findsOneWidget);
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
    // The user's own, which the cafe's page has nothing to do with.
    PartialLoads.instance.record(
      '/collection/teqqles',
      http.Response(
        '',
        200,
        headers: {'bgg-complete': 'false', 'bgg-progress': '3000/8172'},
      ),
    );
    await open(tester);
    await tester.tap(find.text('Show games'));
    await tester.pump();

    expect(find.text('Azul'), findsOneWidget);
    expect(find.textContaining('2 of 18 games'), findsOneWidget);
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
    await prefs.setString('primary_player', 'teqqles');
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
    expect(others, isEmpty);
  });
}
