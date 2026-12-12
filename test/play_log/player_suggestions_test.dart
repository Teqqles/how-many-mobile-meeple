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

void main() {
  group('regularPlayers', () {
    test('is empty without plays', () {
      expect(regularPlayers(const []), isEmpty);
    });

    test('orders by plays together, then by name', () {
      expect(
        regularPlayers([
          _play(['Zoe', 'Steve']),
          _play(['Steve', 'Adam']),
        ]),
        ['Steve', 'Adam', 'Zoe'],
      );
    });

    test('counts one person once however their name is cased or spaced', () {
      expect(
        regularPlayers([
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
        regularPlayers([
          _play(['Simon', 'Simon', 'Simon']),
          _play(['Steve']),
          _play(['Steve']),
        ]),
        ['Steve', 'Simon'],
      );
    });

    test('ignores blank names', () {
      expect(
        regularPlayers([
          _play(['', '  ', 'Steve']),
        ]),
        ['Steve'],
      );
    });
  });

  group('matchPlayers', () {
    const names = ['Steve', 'Simon', 'Anna Smith', 'Bob', 'Jess'];

    test('matches the start of any part of a name, keeping the order', () {
      expect(matchPlayers(names, 's'), ['Steve', 'Simon', 'Anna Smith']);
      expect(matchPlayers(names, 'SM'), ['Anna Smith']);
    });

    test('matches across a space', () {
      expect(matchPlayers(names, 'anna s'), ['Anna Smith']);
    });

    test('gives every name for a blank query', () {
      expect(matchPlayers(names, '  '), names);
    });

    test('gives nothing when no name matches', () {
      expect(matchPlayers(names, 'x'), isEmpty);
    });

    test('treats punctuation in the query as plain text', () {
      expect(matchPlayers(names, '.*('), isEmpty);
    });
  });
}
