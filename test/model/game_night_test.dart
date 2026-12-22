@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/game_sources.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

Game _game(
  int id,
  int maxPlaytime, {
  double weight = 2.5,
  String? name,
  List<String> mechanics = const [],
  bool isExpansion = false,
  List<int> expands = const [],
}) => Game(
  id: id,
  name: name ?? 'Game $id',
  maxPlayers: 4,
  minPlayers: 2,
  maxPlaytime: maxPlaytime,
  imageUrl: '',
  averageRating: 7,
  averageWeight: weight,
  mechanics: mechanics,
  isExpansion: isExpansion,
  expands: expands,
);

Game _expansion(int id, List<int> expands) =>
    _game(id, 30, name: 'Expansion $id', isExpansion: true, expands: expands);

// Always pick the first candidate so slot selection is deterministic.
GameNightPlanner _planner() => GameNightPlanner(pick: (_) => 0);

void main() {
  group('GameNightPlanner.plan', () {
    test('picks a short game for the filler slot', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 90)],
        durationMinutes: 180,
      );

      expect(lineup.filler!.id, 1);
    });

    test('a 45-minute game still qualifies as a filler', () {
      final lineup = _planner().plan(
        pool: [_game(1, 45), _game(2, 90)],
        durationMinutes: 180,
      );

      expect(lineup.filler!.id, 1);
    });

    test('picks the longest fitting game as the main', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 60), _game(3, 120), _game(4, 400)],
        durationMinutes: 180,
      );

      // 400 exceeds the budget (180 - 15 filler = 165), so 120 wins.
      expect(lineup.main!.id, 3);
    });

    test('varies the main among the longest fitting games on regenerate', () {
      final pool = [_game(1, 120), _game(2, 110), _game(3, 100), _game(4, 15)];

      // The filler is the only short game, so both planners pick it; the main
      // is chosen from the long games, and a different index yields a different
      // centrepiece.
      final first = GameNightPlanner(pick: (_) => 0)
          .plan(pool: pool, durationMinutes: 180);
      final second = GameNightPlanner(pick: (count) => count > 1 ? 1 : 0)
          .plan(pool: pool, durationMinutes: 180);

      expect(first.main!.id, isNot(second.main!.id));
    });

    test('keeps filler plus main within the budget', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 200)],
        durationMinutes: 120,
      );

      expect(lineup.filler!.id, 1);
      expect(lineup.main, isNull); // 200 > 120 - 15
    });

    test('backup differs from the main on complexity band', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 95, weight: 3.5), // heavy, longest - becomes main
          _game(2, 90, weight: 3.6), // heavy, similar time
          _game(3, 92, weight: 1.5), // light, similar time - preferred backup
        ],
        durationMinutes: 240,
      );

      expect(lineup.main!.id, 1);
      expect(lineup.backup!.id, 3);
    });

    test(
      'falls back to any similar-time game when no band contrast exists',
      () {
        final lineup = _planner().plan(
          pool: [_game(1, 90, weight: 3.5), _game(2, 85, weight: 3.6)],
          durationMinutes: 240,
        );

        expect(lineup.main!.id, 1);
        expect(lineup.backup!.id, 2);
      },
    );

    test('no backup when nothing shares the main playtime', () {
      final lineup = _planner().plan(
        pool: [_game(1, 90), _game(2, 20)],
        durationMinutes: 240,
      );

      expect(lineup.main!.id, 1);
      expect(lineup.backup, isNull); // 20 is outside the tolerance of 90
    });

    test('honours pinned slots and never reuses a pinned game', () {
      final pinnedMain = _game(3, 120);
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 60), pinnedMain],
        durationMinutes: 180,
        pinned: {GameNightSlot.main: pinnedMain},
      );

      expect(lineup.main!.id, 3);
      expect(lineup.filler!.id, 1);
      expect(lineup.backup?.id, isNot(3));
    });

    test('empty pool yields an empty lineup', () {
      final lineup = _planner().plan(pool: [], durationMinutes: 180);
      expect(lineup.isEmpty, isTrue);
    });

    test('a slot mechanic narrows that slot to matching games', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 120, mechanics: ['Worker Placement']),
          _game(2, 118, mechanics: ['Dice Rolling']),
          _game(3, 15),
        ],
        durationMinutes: 240,
        slotMechanics: {GameNightSlot.main: 'Dice Rolling'},
      );

      // Both long games fit, but only game 2 carries the chosen mechanic.
      expect(lineup.main!.id, 2);
    });

    test('a slot with no mechanic match is left empty', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 15),
          _game(2, 120, mechanics: ['Worker Placement']),
        ],
        durationMinutes: 240,
        slotMechanics: {GameNightSlot.main: 'Legacy Game'},
      );

      expect(lineup.filler!.id, 1);
      expect(lineup.main, isNull);
    });

    test('mechanic on one slot does not constrain the others', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 15, mechanics: ['Dice Rolling']),
          _game(2, 120, mechanics: ['Worker Placement']),
        ],
        durationMinutes: 240,
        slotMechanics: {GameNightSlot.filler: 'Dice Rolling'},
      );

      expect(lineup.filler!.id, 1);
      expect(lineup.main!.id, 2); // unconstrained slot still fills
    });

    test('reserves setup and teardown overhead against the budget', () {
      // A 90-min heavy game costs 90 + 15 overhead = 105. With a 15-min light
      // filler costing 15 + 5 = 20, the pair needs 125 minutes.
      final justFits = _planner().plan(
        pool: [_game(1, 15, weight: 1.5), _game(2, 90, weight: 3.5)],
        durationMinutes: 125,
      );
      expect(justFits.main!.id, 2);

      final justShort = _planner().plan(
        pool: [_game(1, 15, weight: 1.5), _game(2, 90, weight: 3.5)],
        durationMinutes: 124,
      );
      expect(justShort.main, isNull); // one minute short once overhead counts
    });

    test('weights a favourite into extra draw slots', () {
      // Two equally valid mains; index 1 of the raw list is game 2, but game 1
      // is a favourite, so its repeats push game 2 down the weighted list.
      final lineup = GameNightPlanner(pick: (count) => count > 1 ? 1 : 0).plan(
        pool: [_game(1, 120), _game(2, 118)],
        durationMinutes: 240,
        favouriteIds: {1},
      );

      expect(lineup.main!.id, 1);
    });

    test('a favourite never crowds out the rest of the pool', () {
      // The last weighted slot still belongs to the non-favourite, so it can
      // win when the draw lands there.
      final lineup = GameNightPlanner(pick: (count) => count - 1).plan(
        pool: [_game(1, 120), _game(2, 118)],
        durationMinutes: 240,
        favouriteIds: {1},
      );

      expect(lineup.main!.id, 2);
    });

    test('adds a wind-down outro on a long night with time to spare', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 120), _game(3, 20)],
        durationMinutes: 240,
      );

      // Filler 15 + main 120 leaves 105 minutes, so the short game closes out.
      expect(lineup.main!.id, 2);
      expect(lineup.outro!.id, 3);
    });

    test('no outro on a short night', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 90), _game(3, 20)],
        durationMinutes: 120,
      );

      expect(lineup.outro, isNull);
    });

    test('no outro when the main leaves no room for a closer', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 120), _game(3, 20)],
        durationMinutes: 160,
      );

      // Filler cost 25 + main cost 130 = 155, leaving 5 minutes - far short of
      // the cheapest closer (a 20-min game costs 30 with its overhead).
      expect(lineup.main!.id, 2);
      expect(lineup.outro, isNull);
    });

    test('includeOutro false suppresses the closer', () {
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 120), _game(3, 20)],
        durationMinutes: 240,
        includeOutro: false,
      );

      expect(lineup.outro, isNull);
    });

    test('falls back to a well-played game when no short closer fits', () {
      // Filler 15 + main 120 leaves 80 minutes, but the only unused games run
      // past the 45-min closer ceiling. The one played most fills the slot.
      final lineup = _planner().plan(
        pool: [
          _game(1, 15, weight: 2.0),
          _game(2, 120, weight: 3.5),
          _game(3, 60, weight: 2.5),
          _game(4, 50, weight: 2.5),
        ],
        durationMinutes: 240,
        playCounts: {3: 5, 4: 1},
      );

      expect(lineup.main!.id, 2);
      expect(lineup.outro!.id, 3);
    });

    test('the empty-slot fallback prefers the shortest game with no plays', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 15, weight: 2.0),
          _game(2, 120, weight: 3.5),
          _game(3, 60, weight: 2.5),
          _game(4, 50, weight: 2.5),
        ],
        durationMinutes: 240,
      );

      // No play history, so the shorter of the two oversized games wins.
      expect(lineup.outro!.id, 4);
    });

    test('a fitting short closer still wins over the fallback', () {
      final lineup = _planner().plan(
        pool: [
          _game(1, 15, weight: 2.0),
          _game(2, 120, weight: 3.5),
          _game(3, 20, weight: 2.0),
          _game(4, 60, weight: 2.5),
        ],
        durationMinutes: 240,
        playCounts: {4: 9},
      );

      // Game 3 fits the closer ceiling, so it is used even though game 4 is
      // played far more - the fallback only fires for an empty slot.
      expect(lineup.outro!.id, 3);
    });

    test('a pinned outro is kept and never reused elsewhere', () {
      final pinnedOutro = _game(3, 20);
      final lineup = _planner().plan(
        pool: [_game(1, 15), _game(2, 120), pinnedOutro],
        durationMinutes: 240,
        pinned: {GameNightSlot.outro: pinnedOutro},
      );

      expect(lineup.outro!.id, 3);
      expect(lineup.filler?.id, isNot(3));
    });
  });

  group('GameNightPlanner overhead and spare', () {
    test('overhead scales with the weight band', () {
      expect(GameNightPlanner.overheadFor(_game(1, 30, weight: 1.5)), 5);
      expect(GameNightPlanner.overheadFor(_game(2, 30, weight: 2.5)), 10);
      expect(GameNightPlanner.overheadFor(_game(3, 30, weight: 3.5)), 15);
    });

    test('spare time is the budget less playtime and overhead', () {
      // filler 15 light (cost 20) + main 90 heavy (cost 105) = 125 of 180.
      final spare = GameNightPlanner.spareMinutes(
        durationMinutes: 180,
        filler: _game(1, 15, weight: 1.5),
        main: _game(2, 90, weight: 3.5),
      );

      expect(spare, 55);
    });

    test('spare time never goes negative', () {
      final spare = GameNightPlanner.spareMinutes(
        durationMinutes: 60,
        main: _game(1, 90, weight: 3.5),
      );

      expect(spare, 0);
    });

    test('the backup does not count against spare time', () {
      final withoutBackup = GameNightPlanner.spareMinutes(
        durationMinutes: 180,
        main: _game(1, 90, weight: 2.5),
      );

      expect(withoutBackup, 80); // 180 - (90 + 10), backup ignored entirely
    });
  });

  group('GameNightPermalink', () {
    test('round-trips a full lineup by slot', () {
      final lineup = GameNightLineup(
        filler: _game(12, 20),
        main: _game(45, 90),
        backup: _game(7, 80),
        outro: _game(8, 25),
      );

      final decoded = GameNightPermalink.decode(
        GameNightPermalink.encode(lineup),
      );

      expect(decoded, {
        GameNightSlot.filler: 12,
        GameNightSlot.main: 45,
        GameNightSlot.backup: 7,
        GameNightSlot.outro: 8,
      });
    });

    test('encodes an empty slot as zero and drops it on decode', () {
      final lineup = GameNightLineup(main: _game(45, 90));

      final token = GameNightPermalink.encode(lineup);
      expect(token, '0-45-0-0');
      expect(GameNightPermalink.decode(token), {GameNightSlot.main: 45});
    });

    test('a malformed token yields no pins', () {
      expect(GameNightPermalink.decode('nonsense'), isEmpty);
      expect(GameNightPermalink.decode('1-2-3'), isEmpty);
    });

    test('bakes a per-slot source token into the link', () {
      final lineup = GameNightLineup(
        filler: _game(12, 20),
        main: _game(45, 90),
        outro: _game(8, 25),
      );
      final token = GameNightPermalink.encode(
        lineup,
        slotSources: {
          GameNightSlot.filler: Item('alice', itemType: ItemType.collection),
          GameNightSlot.outro: Item('99', itemType: ItemType.geekList),
        },
      );

      // filler carries a source, main has none, backup is empty, outro carries
      // a geeklist source.
      expect(token, '12~alice-45-0-8~99');
    });

    test('round-trips slot sources, including a username with a hyphen', () {
      final lineup = GameNightLineup(
        filler: _game(12, 20),
        main: _game(45, 90),
      );
      final aliceBob = Item('alice-bob', itemType: ItemType.collection);
      final geeklist = Item('12345', itemType: ItemType.geekList);

      final token = GameNightPermalink.encode(
        lineup,
        slotSources: {
          GameNightSlot.filler: aliceBob,
          GameNightSlot.main: geeklist,
        },
      );

      // The hyphen in the username must not be read as a slot separator.
      expect(GameNightPermalink.decode(token), {
        GameNightSlot.filler: 12,
        GameNightSlot.main: 45,
      });
      expect(GameNightPermalink.decodeSources(token), {
        GameNightSlot.filler: aliceBob,
        GameNightSlot.main: geeklist,
      });
    });

    test('encodes no source token when a slot has none', () {
      final lineup = GameNightLineup(main: _game(45, 90));

      final token = GameNightPermalink.encode(lineup);

      expect(token, '0-45-0-0');
      expect(GameNightPermalink.decodeSources(token), isEmpty);
    });

    test('accepts an old sourceless link and reads no sources from it', () {
      const token = '12-45-0-8';

      expect(GameNightPermalink.decode(token), {
        GameNightSlot.filler: 12,
        GameNightSlot.main: 45,
        GameNightSlot.outro: 8,
      });
      expect(GameNightPermalink.decodeSources(token), isEmpty);
    });

    test('reads sources only from the segments that carry one', () {
      const token = '12~alice-45-0-8';

      expect(GameNightPermalink.decodeSources(token), {
        GameNightSlot.filler: Item('alice', itemType: ItemType.collection),
      });
    });
  });

  group('GameNightPlanner.pickExpansions', () {
    List<int> ids(List<Game> games) => games.map((g) => g.id).toList();

    test('keeps only expansions for the main', () {
      final picked = _planner().pickExpansions(_game(10, 120), [
        _expansion(20, [99]),
        _expansion(21, [10]),
      ]);
      expect(ids(picked), [21]);
    });

    test('an expansion for several base games fits each of them', () {
      final picked = _planner().pickExpansions(_game(10, 120), [
        _expansion(20, [5, 10]),
      ]);
      expect(ids(picked), [20]);
    });

    test('draws up to three to the front, the rest keep their order', () {
      final main = _game(10, 120);
      final expansions = [
        for (var id = 20; id < 26; id++) _expansion(id, [10]),
      ];

      // Always draw the last remaining: 25, 24, 23, then 20..22 in order.
      final picked = GameNightPlanner(pick: (count) => count - 1)
          .pickExpansions(main, expansions);

      expect(GameNightPlanner.maxSuggestedExpansions, 3);
      expect(ids(picked), [25, 24, 23, 20, 21, 22]);
    });

    test('fewer than three are all drawn', () {
      final picked = GameNightPlanner(pick: (count) => count - 1)
          .pickExpansions(_game(10, 120), [
            _expansion(20, [10]),
            _expansion(21, [10]),
          ]);
      expect(ids(picked), [21, 20]);
    });

    test('none when no expansion fits the main', () {
      expect(
        _planner().pickExpansions(_game(10, 120), [
          _expansion(20, [99]),
        ]),
        isEmpty,
      );
      expect(_planner().pickExpansions(_game(10, 120), const []), isEmpty);
    });

    test('none without a main', () {
      expect(
        _planner().pickExpansions(null, [
          _expansion(20, [10]),
        ]),
        isEmpty,
      );
    });
  });

  group('splitOwnedExpansions', () {
    final collection = Item('alice', itemType: ItemType.collection);
    final hot = Item('hot', itemType: ItemType.hotList);

    test('keeps base games in the pool and owned expansions apart', () {
      final base = _game(10, 120);
      final owned = _expansion(20, [10]);
      final split = splitOwnedExpansions(
        [base, owned],
        GameSources.fromSources([
          (item: collection, games: [base, owned]),
        ]),
      );
      expect(split.pool.map((g) => g.id), [10]);
      expect(split.expansions.map((g) => g.id), [20]);
    });

    test('drops expansions only a hotlist carries', () {
      final trending = _expansion(30, [10]);
      final split = splitOwnedExpansions(
        [trending],
        GameSources.fromSources([
          (item: hot, games: [trending]),
        ]),
      );
      expect(split.pool, isEmpty);
      expect(split.expansions, isEmpty);
    });
  });
}
