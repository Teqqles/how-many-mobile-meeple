import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/trade_pile.dart';

final _now = DateTime(2026, 6, 15);

Game _game(
  int id, {
  String? name,
  int min = 1,
  int max = 4,
  double rating = 0,
  double weight = 0,
  DateTime? owned,
}) => Game(
  id: id,
  name: name ?? 'Game $id',
  minPlayers: min,
  maxPlayers: max,
  maxPlaytime: 60,
  imageUrl: '',
  averageRating: rating,
  averageWeight: weight,
  lastModified: owned,
);

GamePlay _play(int gameId, DateTime? date, {int players = 0}) => GamePlay(
  gameId: gameId,
  name: 'Game $gameId',
  thumbnail: null,
  date: date,
  opponents: [for (var i = 1; i < players; i++) 'Friend $i'],
);

/// The pile, taking a game's play count from [plays].
List<TradeCandidate> _pile(
  List<Game> games, {
  List<GamePlay> plays = const [],
  Map<int, List<Game>> expansions = const {},
}) => tradePile(
  collection: games,
  plays: plays,
  playCount: (id) => plays.where((play) => play.gameId == id).length,
  expansionsFor: (id) => expansions[id] ?? const [],
  now: _now,
);

/// A recent four-player game of [weight], id 100: sets the usual taste and
/// player count, and is itself played too lately for the pile.
Game _favourite({double weight = 2}) =>
    _game(100, max: 6, weight: weight, rating: 9);
final _favouritePlay = _play(100, DateTime(2026, 6), players: 4);

List<String> _labels(TradeCandidate candidate) => [
  candidate.idleLabel,
  for (final reason in candidate.reasons) reason,
];

void main() {
  group('not played lately', () {
    // Two players only, so each also "doesn't seat 4".
    Game twoPlayer({DateTime? owned}) => _game(1, max: 2, owned: owned);
    List<TradeCandidate> pileOf(Game game, [List<GamePlay> plays = const []]) =>
        _pile([game, _favourite()], plays: [_favouritePlay, ...plays]);

    test('an unplayed game says how long it has been owned', () {
      final pile = pileOf(twoPlayer(owned: DateTime(2023, 1, 1)));
      expect(_labels(pile.single), ['Unplayed 3 yrs', "Doesn't seat 4"]);
    });

    test('an unplayed game with no ownership date still counts', () {
      expect(pileOf(twoPlayer()).single.idleLabel, 'Never played');
    });

    test('a game is left off until it has been owned a year', () {
      expect(pileOf(twoPlayer(owned: DateTime(2025, 6, 16))), isEmpty);
      expect(
        pileOf(twoPlayer(owned: DateTime(2025, 6, 15))).single.idleLabel,
        'Unplayed 1 yr',
      );
    });

    test('a played game counts from two years after its last play', () {
      final old = _play(1, DateTime(2020));
      expect(
        pileOf(twoPlayer(), [old, _play(1, DateTime(2024, 6, 16))]),
        isEmpty,
      );
      expect(
        pileOf(twoPlayer(), [
          old,
          _play(1, DateTime(2024, 6, 15)),
        ]).single.idleLabel,
        'Last played 2 yrs ago',
      );
    });

    test('a game with only undated plays is left off', () {
      expect(pileOf(twoPlayer(), [_play(1, null)]), isEmpty);
    });

    test('being unplayed alone is not enough', () {
      expect(pileOf(_game(1)), isEmpty);
    });
  });

  group('low rated', () {
    List<int> lowRated(List<double> ratings) => [
      for (final candidate in _pile([
        for (final (i, rating) in ratings.indexed) _game(i + 1, rating: rating),
      ]))
        if (candidate.reasons.contains('Low rated')) candidate.game.id,
    ];

    test('is the bottom quarter of the collection', () {
      expect(lowRated([8, 5, 7, 6, 9, 4, 8.5, 7.5]), unorderedEquals([2, 6]));
    });

    test('ignores games without a rating', () {
      expect(lowRated([0, 0, 8, 5, 7, 6]), [4]);
    });

    test('needs a spread of ratings', () {
      expect(lowRated([7, 7, 7, 7]), isEmpty);
      expect(lowRated([5, 8, 9]), isEmpty);
    });
  });

  group('off your taste', () {
    List<String> reasonsAt(double weight, {double played = 2.5}) => _pile(
      [_game(1, weight: weight), _favourite(weight: played)],
      plays: [_favouritePlay],
    ).expand((candidate) => candidate.reasons).toList();

    test('is more than 1.0 either side of the average weight played', () {
      expect(reasonsAt(3.5), isEmpty);
      expect(reasonsAt(3.6), ['Heavier than you play']);
      expect(reasonsAt(1.5), isEmpty);
      expect(reasonsAt(1.4), ['Lighter than you play']);
    });

    test('ignores a missing weight, on the game or on those played', () {
      expect(reasonsAt(0), isEmpty);
      expect(reasonsAt(4.5, played: 0), isEmpty);
    });

    test('averages each game once, and only those played in two years', () {
      final pile = _pile(
        [
          _game(1, weight: 3.4),
          _game(2, weight: 2),
          _game(3, weight: 3),
          _game(4, weight: 5),
        ],
        plays: [
          for (var day = 1; day <= 9; day++) _play(2, DateTime(2026, 5, day)),
          _play(3, DateTime(2026, 5)),
          _play(4, DateTime(2019)),
        ],
      );
      // Average 2.5: game 1 is within 1.0, game 4 well over.
      expect(pile.map((candidate) => candidate.game.id), [4]);
    });
  });

  group("doesn't fit your group", () {
    test('uses the most common player count of the last two years', () {
      final pile = _pile(
        [_game(1, max: 4), _game(2, max: 5), _favourite()],
        plays: [
          _play(100, DateTime(2026, 5, 1), players: 5),
          _play(100, DateTime(2026, 5, 2), players: 5),
          _play(100, DateTime(2026, 5, 3), players: 2),
          for (var day = 1; day <= 9; day++)
            _play(100, DateTime(2019, 1, day), players: 3),
        ],
      );
      expect(pile.single.game.id, 1);
      expect(pile.single.reasons, ["Doesn't seat 5"]);
    });

    test('counts the seats owned expansions add', () {
      expect(
        _pile(
          [_game(1, max: 2), _favourite()],
          plays: [_favouritePlay],
          expansions: {
            1: [_game(50, max: 4)],
          },
        ),
        isEmpty,
      );
    });

    test('says nothing without players on any play', () {
      expect(
        _pile(
          [_game(1, max: 2), _favourite()],
          plays: [_play(100, DateTime(2026, 5))],
        ),
        isEmpty,
      );
    });

    test('ignores a game with no player counts on record', () {
      expect(
        _pile(
          [_game(1, min: 0, max: 0), _favourite()],
          plays: [_favouritePlay],
        ),
        isEmpty,
      );
    });
  });

  test('sorts by number of reasons, then longest idle, then name', () {
    final pile = _pile(
      [
        _game(1, max: 2, name: 'No date B'),
        _game(2, max: 2, name: 'No date A'),
        _game(3, max: 2, owned: DateTime(2024)),
        _game(4, max: 2, owned: DateTime(2018)),
        _game(5, max: 2, weight: 4.5, owned: DateTime(2025)),
        _favourite(),
      ],
      plays: [_favouritePlay],
    );
    expect(pile.map((candidate) => candidate.game.id), [5, 4, 3, 2, 1]);
  });

  test('an empty collection has nothing to trade', () {
    expect(_pile([]), isEmpty);
  });
}
