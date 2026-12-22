@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game.dart';

Map<String, dynamic> _gameJson({Object? lastmodified = _absent}) => {
  'id': 174430,
  'name': 'Gloomhaven',
  'minplayers': 1,
  'maxplayers': 4,
  'maxplaytime': 120,
  'image': 'http://example.com/gloom.jpg',
  'thumbnail': 'http://example.com/gloom_t.jpg',
  'stats': {'average': 8.6, 'averageweight': 3.9},
  if (!identical(lastmodified, _absent)) 'lastmodified': lastmodified,
};

const Object _absent = Object();

void main() {
  group('Game.fromJson lastModified', () {
    test('parses a YYYY-MM-DD string into a DateTime', () {
      final game = Game.fromJson(_gameJson(lastmodified: '2022-03-15'));

      expect(game.lastModified, DateTime(2022, 3, 15));
    });

    test('is null when the field is explicitly null', () {
      final game = Game.fromJson(_gameJson(lastmodified: null));

      expect(game.lastModified, isNull);
    });

    test('is null when the field is absent (whitelist omitted it)', () {
      final game = Game.fromJson(_gameJson());

      expect(game.lastModified, isNull);
    });

    test('is null when the field is a blank string', () {
      final game = Game.fromJson(_gameJson(lastmodified: ''));

      expect(game.lastModified, isNull);
    });

    test('is null for an unparseable date', () {
      final game = Game.fromJson(_gameJson(lastmodified: 'not-a-date'));

      expect(game.lastModified, isNull);
    });

    test('parses the other fields alongside lastModified', () {
      final game = Game.fromJson(_gameJson(lastmodified: '2022-03-15'));

      expect(game.id, 174430);
      expect(game.name, 'Gloomhaven');
      expect(game.averageRating, 8.6);
    });
  });

  group('Game.fromJson ownedExpansions', () {
    test("reads the owner's expansion count", () {
      final game = Game.fromJson({..._gameJson(), 'owned_expansions': 3});
      expect(game.ownedExpansions, 3);
    });

    test('is zero when the field is absent or not a number', () {
      expect(Game.fromJson(_gameJson()).ownedExpansions, 0);
      expect(
        Game.fromJson({..._gameJson(), 'owned_expansions': null})
            .ownedExpansions,
        0,
      );
    });
  });

  group('Game.fromJson expansion fields', () {
    test('reads the expansion flag and the base games it expands', () {
      final game = Game.fromJson({
        ..._gameJson(),
        'expansion': true,
        'expands': [68448, 92539],
      });
      expect(game.isExpansion, isTrue);
      expect(game.expands, [68448, 92539]);
    });

    test('defaults to a base game expanding nothing when absent', () {
      final game = Game.fromJson(_gameJson());
      expect(game.isExpansion, isFalse);
      expect(game.expands, isEmpty);
    });

    test('ignores malformed expands entries', () {
      final game = Game.fromJson({
        ..._gameJson(),
        'expansion': 'yes',
        'expands': [1, 'two', null, 3],
      });
      expect(game.isExpansion, isFalse);
      expect(game.expands, [1, 3]);
    });
  });
}
