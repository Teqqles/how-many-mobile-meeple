@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';
import 'package:how_many_mobile_meeple/game_night/game_night_content.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

Map<String, dynamic> _gameJson(
  int id,
  String name,
  int maxPlaytime, {
  double weight = 2.5,
}) => {
  'id': id,
  'name': name,
  'minplayers': 2,
  'maxplayers': 4,
  'maxplaytime': maxPlaytime,
  'image': '',
  'thumbnail': null,
  'stats': {'average': 7.5, 'averageweight': weight},
};

void main() {
  late bool bobReady;
  late int bobCalls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaysService.clearCache();
    HttpRetryClient.setDelayFunction((_) => Future.value());
    bobReady = false;
    bobCalls = 0;
    HttpRetryClient.setTestClient(
      SyncMockClient((request) {
        final path = request.url.path;
        if (path.startsWith('/plays/')) {
          return http.Response(
            jsonEncode({
              'plays': [],
              'meta': {'complete': true},
            }),
            200,
          );
        }
        if (path.endsWith('/collection/alice')) {
          return http.Response(
            jsonEncode([
              _gameJson(1, 'Warmup', 20),
              _gameJson(2, 'Centrepiece', 90),
            ]),
            200,
          );
        }
        if (path.endsWith('/collection/bob')) {
          bobCalls++;
          return bobReady
              ? http.Response(
                  jsonEncode([_gameJson(3, 'Alternative', 80, weight: 4.0)]),
                  200,
                )
              : http.Response('processing', 202);
        }
        return http.Response('Not found', 404);
      }),
    );
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    PlaysService.clearCache();
    PartialLoads.instance.reset();
    IgnoredGamesService.resetForTesting();
    FavouritesService.resetForTesting();
  });

  Future<AppModel> pumpGameNight(WidgetTester tester) async {
    final model = AppModel()
      ..hasLoadedPersistedData = true
      ..items.itemList.addAll([
        Item('alice', itemType: ItemType.collection),
        Item('bob', itemType: ItemType.collection),
      ]);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(
          home: Scaffold(
            body: GameNightContent(
              model: model,
              planner: GameNightPlanner(pick: (_) => 0),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return model;
  }

  testWidgets('plans from the sources that are ready, then adds the rest', (
    tester,
  ) async {
    await pumpGameNight(tester);

    expect(find.text('Warmup'), findsOneWidget);
    expect(find.text('Centrepiece'), findsOneWidget);
    expect(find.text('Alternative'), findsNothing);
    expect(
      find.text('Still loading from BoardGameGeek: more games on the way'),
      findsOneWidget,
    );

    bobReady = true;
    await tester.pump(PartialLoads.firstTopUp);
    await tester.pump();
    await tester.pump();

    // The lineup shown stays; the new game fills the empty backup slot.
    expect(find.text('Warmup'), findsOneWidget);
    expect(find.text('Centrepiece'), findsOneWidget);
    expect(find.text('Alternative'), findsOneWidget);
    expect(find.textContaining('Still loading'), findsNothing);
  });

  testWidgets('stops coming back once every source has loaded', (tester) async {
    bobReady = true;
    await pumpGameNight(tester);
    final calls = bobCalls;

    await tester.pump(const Duration(minutes: 1));

    expect(bobCalls, calls);
  });

  testWidgets('stops coming back once the page closes', (tester) async {
    await pumpGameNight(tester);
    final calls = bobCalls;

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));

    expect(bobCalls, calls);
  });
}
