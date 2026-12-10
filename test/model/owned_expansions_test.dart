import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/owned_expansions.dart';
import 'package:how_many_mobile_meeple/model/game.dart';

Game _expansion(
  int id,
  String name,
  List<int> expands, {
  int minPlayers = 1,
  int maxPlayers = 4,
}) => Game(
  id: id,
  name: name,
  maxPlayers: maxPlayers,
  minPlayers: minPlayers,
  maxPlaytime: 60,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  isExpansion: true,
  expands: expands,
);

void main() {
  group('groupExpansionsByBase', () {
    test('groups expansions under the base game they expand', () {
      final grouped = groupExpansionsByBase([
        _expansion(1, 'Cities', [100]),
        _expansion(2, 'Inns', [200]),
      ]);

      expect(grouped.keys, unorderedEquals([100, 200]));
      expect(grouped[100]!.map((e) => e.id), [1]);
      expect(grouped[200]!.map((e) => e.id), [2]);
    });

    test('sorts each group by name, ignoring case', () {
      final grouped = groupExpansionsByBase([
        _expansion(1, 'leaders', [100]),
        _expansion(2, 'Armada', [100]),
        _expansion(3, 'Cities', [100]),
      ]);

      expect(grouped[100]!.map((e) => e.name), ['Armada', 'Cities', 'leaders']);
    });

    test('lists an expansion under every base game it expands', () {
      final grouped = groupExpansionsByBase([
        _expansion(1, 'Crossover', [100, 200]),
      ]);

      expect(grouped[100]!.single.id, 1);
      expect(grouped[200]!.single.id, 1);
    });

    test('lists an expansion once when a base game is named twice', () {
      final grouped = groupExpansionsByBase([
        _expansion(1, 'Cities', [100, 100]),
      ]);

      expect(grouped[100], hasLength(1));
    });

    test('leaves out an expansion that names no base game', () {
      expect(groupExpansionsByBase([_expansion(1, 'Orphan', [])]), isEmpty);
    });

    test('returns an empty map for no expansions', () {
      expect(groupExpansionsByBase(const []), isEmpty);
    });
  });

  Game base({int min = 2, int max = 4}) => Game(
    id: 100,
    name: 'Base',
    maxPlayers: max,
    minPlayers: min,
    maxPlaytime: 60,
    imageUrl: '',
    averageRating: 7,
    averageWeight: 2,
  );

  group('playerRangeWithExpansions', () {
    test("is the game's own range without expansions", () {
      expect(playerRangeWithExpansions(base(), const []), (min: 2, max: 4));
    });

    test("stretches up to an extension's maximum", () {
      final range = playerRangeWithExpansions(base(), [
        _expansion(1, '5-6 Player', [100], minPlayers: 5, maxPlayers: 6),
      ]);
      expect(range, (min: 2, max: 6));
    });

    test("stretches down to a solo expansion's minimum", () {
      final range = playerRangeWithExpansions(base(), [
        _expansion(1, 'Solo', [100], minPlayers: 1, maxPlayers: 1),
      ]);
      expect(range, (min: 1, max: 4));
    });

    test('ignores an expansion with no player counts on record', () {
      final range = playerRangeWithExpansions(base(), [
        _expansion(1, 'Unknown', [100], minPlayers: 0, maxPlayers: 0),
      ]);
      expect(range, (min: 2, max: 4));
    });

    test("takes an expansion minimum over a base game's missing one", () {
      final range = playerRangeWithExpansions(base(min: 0), [
        _expansion(1, 'Exp', [100], minPlayers: 2, maxPlayers: 4),
      ]);
      expect(range.min, 2);
    });
  });

  group('seatsWithExpansions', () {
    final extension = _expansion(
      1,
      '5-6 Player',
      [100],
      minPlayers: 5,
      maxPlayers: 6,
    );

    test('seats a count only an expansion reaches', () {
      expect(seatsWithExpansions(base(), [extension], 6), isTrue);
    });

    test('does not seat a count beyond every range', () {
      expect(seatsWithExpansions(base(), [extension], 7), isFalse);
    });

    test("seats the game's own counts", () {
      expect(seatsWithExpansions(base(), const [], 2), isTrue);
      expect(seatsWithExpansions(base(), const [], 5), isFalse);
    });
  });

  group('playerRangeLabel', () {
    test('writes a range with a dash', () {
      expect(playerRangeLabel((min: 2, max: 6)), '2-6p');
    });

    test('writes a single count once', () {
      expect(playerRangeLabel((min: 4, max: 4)), '4p');
    });
  });

  group('mostExpandedGames', () {
    test('ranks by expansion count, then by name', () {
      final ranked = mostExpandedGames(
        {
          1: [
            _expansion(10, 'a', [1]),
          ],
          2: [
            _expansion(20, 'a', [2]),
            _expansion(21, 'b', [2]),
          ],
          3: [
            _expansion(30, 'a', [3]),
          ],
        },
        {1: 'Zoo', 2: 'Middle', 3: 'Alpha'},
      );
      expect(ranked, [
        (name: 'Middle', count: 2),
        (name: 'Alpha', count: 1),
        (name: 'Zoo', count: 1),
      ]);
    });

    test('leaves out a base game not in the collection', () {
      final ranked = mostExpandedGames({
        1: [
          _expansion(10, 'a', [1]),
        ],
      }, const {});
      expect(ranked, isEmpty);
    });

    test('stops at the limit', () {
      final ranked = mostExpandedGames(
        {
          for (var i = 0; i < 8; i++)
            i: [
              _expansion(i * 10, 'a', [i]),
            ],
        },
        {for (var i = 0; i < 8; i++) i: 'Game $i'},
        limit: 3,
      );
      expect(ranked, hasLength(3));
    });
  });
}
