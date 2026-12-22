@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/load_games.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';

import 'helpers/sync_mock_client.dart';

Map<String, dynamic> _json(int id, String name, int min, int max) => {
  'id': id,
  'name': name,
  'minplayers': min,
  'maxplayers': max,
  'maxplaytime': 60,
  'image': '',
  'stats': {'average': 7.0, 'averageweight': 2.0},
};

Game _extension(int id, int baseId, int min, int max) => Game(
  id: id,
  name: 'Extension $id',
  minPlayers: min,
  maxPlayers: max,
  maxPlaytime: 30,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  isExpansion: true,
  expands: [baseId],
);

final _playerHeader = Settings.filterNumberOfPlayers.header!;
final _recommendedHeader = Settings.filterUsingUserRecommendations.header!;

GameRequest _request({int? players = 6}) => GameRequest(
  items: Items([Item('testuser', itemType: ItemType.collection)]),
  headers: {
    'Bgg-Filter-Max-Time': '120',
    _recommendedHeader: 'true',
    if (players != null) _playerHeader: '$players',
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.BaseRequest> requests;

  /// Serves 6-player Party whenever the player filter is on, and every game -
  /// Party, 2-4 player Catan and 2-4 player Azul - when it is off.
  void serveCollection() {
    requests = [];
    HttpRetryClient.setTestClient(
      SyncMockClient((request) {
        requests.add(request);
        final filtered = request.headers.containsKey(_playerHeader);
        return http.Response(
          jsonEncode([
            _json(1, 'Party', 4, 8),
            if (!filtered) ...[_json(2, 'Catan', 2, 4), _json(3, 'Azul', 2, 4)],
          ]),
          200,
        );
      }),
    );
  }

  setUp(() {
    HttpRetryClient.setDelayFunction((_) async {});
    serveCollection();
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
  });

  group('LoadGames.fetchGamesWithExpansionSeats', () {
    test('adds a game an owned extension seats the group at', () async {
      final games = await LoadGames.fetchGamesWithExpansionSeats(_request(), {
        2: [_extension(20, 2, 5, 6)],
      });

      expect(
        games.games.map((g) => g.name),
        unorderedEquals(['Party', 'Catan']),
      );
    });

    test('drops the player filters, and only them, from the top-up', () async {
      await LoadGames.fetchGamesWithExpansionSeats(_request(), {
        2: [_extension(20, 2, 5, 6)],
      });

      expect(requests, hasLength(2));
      final topUp = requests[1].headers;
      expect(topUp.containsKey(_playerHeader), isFalse);
      expect(topUp.containsKey(_recommendedHeader), isFalse);
      expect(topUp['Bgg-Filter-Max-Time'], '120');
    });

    test('makes no second request when no extension seats the count', () async {
      final games = await LoadGames.fetchGamesWithExpansionSeats(_request(), {
        2: [_extension(20, 2, 5, 5)],
      });

      expect(requests, hasLength(1));
      expect(games.games.map((g) => g.name), ['Party']);
    });

    group('with the base games from the collection', () {
      Game base(int id, String name, int min, int max) =>
          Game.fromJson(_json(id, name, min, max));

      test('still adds a game its extension stretches to the count', () async {
        final games = await LoadGames.fetchGamesWithExpansionSeats(
          _request(),
          {
            2: [_extension(20, 2, 5, 6)],
          },
          ownedBaseGames: {2: base(2, 'Catan', 2, 4)},
        );

        expect(
          games.games.map((g) => g.name),
          unorderedEquals(['Party', 'Catan']),
        );
      });

      test('skips a game that seats the count on its own', () async {
        // A 2-6 game missing from a 6-player fetch was left out by another
        // filter, so fetching it again cannot help.
        await LoadGames.fetchGamesWithExpansionSeats(
          _request(),
          {
            2: [_extension(20, 2, 5, 6)],
          },
          ownedBaseGames: {2: base(2, 'Catan', 2, 6)},
        );

        expect(requests, hasLength(1));
      });
    });

    test('makes no second request without a player filter', () async {
      await LoadGames.fetchGamesWithExpansionSeats(_request(players: null), {
        2: [_extension(20, 2, 5, 6)],
      });

      expect(requests, hasLength(1));
    });

    test('makes no second request for a game already in the pool', () async {
      await LoadGames.fetchGamesWithExpansionSeats(_request(), {
        1: [_extension(10, 1, 5, 6)],
      });

      expect(requests, hasLength(1));
    });

    test('leaves out games it was not asked about', () async {
      final games = await LoadGames.fetchGamesWithExpansionSeats(_request(), {
        2: [_extension(20, 2, 5, 6)],
      });

      expect(games.games.map((g) => g.name), isNot(contains('Azul')));
    });
  });
}
