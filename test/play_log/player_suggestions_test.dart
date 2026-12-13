@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/play_log/player_suggestions.dart';

GamePlay _play(List<String> opponents) => GamePlay(
  gameId: 1,
  name: 'Wingspan',
  thumbnail: null,
  date: DateTime(2026, 1, 1),
  opponents: opponents,
);

List<String> _regulars(List<GamePlay> plays) =>
    regularPlayers(plays, now: DateTime(2026, 2, 1));

void main() {
  group('regularPlayers', () {
    test('is empty without plays', () {
      expect(_regulars(const []), isEmpty);
    });

    test('orders by plays together, then by name', () {
      expect(
        _regulars([
          _play(['Zoe', 'Steve']),
          _play(['Steve', 'Adam']),
        ]),
        ['Steve', 'Adam', 'Zoe'],
      );
    });

    test('counts one person once however their name is cased or spaced', () {
      expect(
        _regulars([
          _play(['Simon']),
          _play(['Simon']),
          _play(['Steve']),
          _play(['steve ']),
          _play(['Steve']),
        ]),
        ['Steve', 'Simon'],
      );
    });

    test('counts a name once per play', () {
      expect(
        _regulars([
          _play(['Simon', 'Simon', 'Simon']),
          _play(['Steve']),
          _play(['Steve']),
        ]),
        ['Steve', 'Simon'],
      );
    });

    test('puts recent company ahead of old regulars', () {
      GamePlay on(DateTime? date, List<String> opponents) => GamePlay(
        gameId: 1,
        name: 'Wingspan',
        thumbnail: null,
        date: date,
        opponents: opponents,
      );
      expect(
        regularPlayers([
          for (var i = 0; i < 5; i++) on(DateTime(2019), ['Old']),
          for (var i = 0; i < 9; i++) on(null, ['Undated']),
          on(DateTime(2026, 6, 12), ['Edge', 'Often']),
          on(DateTime(2026, 11, 1), ['Often']),
          for (var i = 0; i < 3; i++) on(DateTime(2026, 6, 11), ['Just out']),
        ], now: DateTime(2026, 12, 12)),
        ['Often', 'Edge', 'Undated', 'Old', 'Just out'],
      );
    });

    test('ignores blank names', () {
      expect(
        _regulars([
          _play(['', '  ', 'Steve']),
        ]),
        ['Steve'],
      );
    });
  });

  group('matchNames', () {
    const names = ['Steve', 'Simon', 'Anna Smith', 'Bob', 'Jess'];

    test('matches the start of any part of a name, keeping the order', () {
      expect(matchNames(names, 's'), ['Steve', 'Simon', 'Anna Smith']);
      expect(matchNames(names, 'SM'), ['Anna Smith']);
    });

    test('matches across a space', () {
      expect(matchNames(names, 'anna s'), ['Anna Smith']);
    });

    test('gives every name for a blank query', () {
      expect(matchNames(names, '  '), names);
    });

    test('gives nothing when no name matches', () {
      expect(matchNames(names, 'x'), isEmpty);
    });

    test('treats punctuation in the query as plain text', () {
      expect(matchNames(names, '.*('), isEmpty);
    });
  });
}
