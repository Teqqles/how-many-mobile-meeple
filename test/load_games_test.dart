@Tags(['unit'])
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/load_games.dart';
import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:test/test.dart';

import 'helpers/sync_mock_client.dart';

void main() {
  group('LoadGames.fetchGames', () {
    test('handles empty items list', () async {
      final request = GameRequest.from(Settings.defaultSettings(), Items([]));

      final games = await LoadGames.fetchGames(request);

      expect(games.games, isEmpty);
    });

    test('handles single item', () async {
      final request = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('testuser')]),
      );

      expect(() => LoadGames.fetchGames(request), returnsNormally);
    });

    test('handles multiple items for parallel processing', () async {
      final request = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('testuser1'), Item('testuser2'), Item('testuser3')]),
      );

      expect(() => LoadGames.fetchGames(request), returnsNormally);
    });
  });

  group('LoadGames without waiting on pending sources', () {
    late int bobCalls;

    setUp(() {
      bobCalls = 0;
      HttpRetryClient.setDelayFunction((_) async {});
      HttpRetryClient.setTestClient(
        SyncMockClient((request) {
          if (request.url.path.endsWith('/bob')) {
            bobCalls++;
            return http.Response('processing', 202);
          }
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'Catan',
                'minplayers': 3,
                'maxplayers': 4,
                'maxplaytime': 90,
                'image': '',
                'stats': {'average': 7.0, 'averageweight': 2.0},
              },
            ]),
            200,
          );
        }),
      );
    });

    tearDown(() {
      HttpRetryClient.resetTestClient();
      HttpRetryClient.resetDelayFunction();
      PartialLoads.instance.reset();
    });

    GameRequest request() => GameRequest(
      items: Items([
        Item('alice', itemType: ItemType.collection),
        Item('bob', itemType: ItemType.collection),
      ]),
      headers: const {},
    );

    test('serves the sources that are ready, marked incomplete', () async {
      final games = await LoadGames.fetchGames(
        request(),
        waitForPending: false,
      );

      expect(games.games.map((g) => g.name), ['Catan']);
      expect(games.complete, isFalse);
      expect(bobCalls, 1);
    });

    test('waits on pending sources by default', () async {
      var calls = 0;
      HttpRetryClient.setTestClient(
        SyncMockClient((request) {
          calls++;
          return calls < 3
              ? http.Response('processing', 202)
              : http.Response('[]', 200);
        }),
      );

      final games = await LoadGames.fetchGames(
        GameRequest(
          items: Items([Item('bob', itemType: ItemType.collection)]),
          headers: const {},
        ),
      );

      expect(calls, 3);
      expect(games.complete, isTrue);
    });
  });

  group('GameRequest geeklist routing', () {
    test('geeklist item type name is the geeklist URL path segment', () {
      expect(ItemType.geekList.name, 'geeklist');
    });

    test('collection item type name is the collection URL path segment', () {
      expect(ItemType.collection.name, 'collection');
    });

    test('GameRequest preserves geeklist item type', () {
      final item = Item('12345');
      final request = GameRequest.from(
        Settings.defaultSettings(),
        Items([item]),
      );

      expect(request.items.itemList.first.itemType, ItemType.geekList);
    });

    test('GameRequest preserves collection item type', () {
      final item = Item('testuser');
      final request = GameRequest.from(
        Settings.defaultSettings(),
        Items([item]),
      );

      expect(request.items.itemList.first.itemType, ItemType.collection);
    });

    test('GameRequest with mixed items preserves each item type', () {
      final geeklist = Item('12345');
      final collection = Item('testuser');
      final request = GameRequest.from(
        Settings.defaultSettings(),
        Items([geeklist, collection]),
      );

      expect(request.items.itemList[0].itemType, ItemType.geekList);
      expect(request.items.itemList[1].itemType, ItemType.collection);
    });

    test('two requests with same geeklist are equal', () {
      final r1 = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('12345')]),
      );
      final r2 = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('12345')]),
      );

      expect(r1, equals(r2));
    });

    test('geeklist and collection requests with same name are not equal', () {
      final r1 = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('12345', itemType: ItemType.geekList)]),
      );
      final r2 = GameRequest.from(
        Settings.defaultSettings(),
        Items([Item('12345', itemType: ItemType.collection)]),
      );

      expect(r1, isNot(equals(r2)));
    });
  });
}
