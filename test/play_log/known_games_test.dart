@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/play_log/known_games.dart';

GameRef _game(int id, String name, [String? thumbnail]) =>
    (id: id, name: name, thumbnail: thumbnail);

GamePlay _play(int id, String name, DateTime? date) =>
    GamePlay(gameId: id, name: name, thumbnail: null, date: date);

void main() {
  group('knownGames', () {
    test('is empty with nothing known', () {
      expect(knownGames(), isEmpty);
    });

    test('orders viewed, then newest plays, favourites, owned by name', () {
      final games = knownGames(
        viewed: [_game(1, 'Azul')],
        plays: [
          _play(2, 'Undated', null),
          _play(3, 'Old', DateTime(2025)),
          _play(4, 'New', DateTime(2026)),
        ],
        favourites: [_game(5, 'Favourite')],
        owned: [_game(6, 'zoo'), _game(7, 'Ark')],
      );
      expect(games.map((g) => g.id), [1, 4, 3, 2, 5, 7, 6]);
    });

    test('lists a game once, with a thumbnail from wherever has one', () {
      expect(
        knownGames(
          plays: [
            _play(1, 'Azul', DateTime(2026)),
            _play(1, 'Azul', DateTime(2025)),
          ],
          owned: [_game(1, 'Azul', 'azul.jpg')],
        ),
        [_game(1, 'Azul', 'azul.jpg')],
      );
    });
  });

  group('matchGames', () {
    final games = [
      _game(1, 'Through the Ages'),
      _game(2, 'Age of Steam'),
      _game(3, 'Age'),
      _game(4, 'Carnage'),
      _game(5, '7 Wonders: Age Pack'),
    ];

    test('puts the exact name first, then names starting with it', () {
      expect(matchGames(games, 'AGE').map((g) => g.id), [3, 2, 1, 5]);
    });

    test('matches after punctuation', () {
      final found = matchGames([_game(1, '(Un)Fair'), _game(2, 'X:Wing')], 'w');
      expect(found.map((g) => g.id), [2]);
    });

    test('does not treat an accented letter as the end of a word', () {
      expect(matchGames([_game(1, 'Orléans')], 'ans'), isEmpty);
    });

    test('treats punctuation in the query as plain text', () {
      expect(matchGames(games, '.*('), isEmpty);
    });

    test('gives every game for a blank query', () {
      expect(matchGames(games, ' '), games);
    });
  });
}
