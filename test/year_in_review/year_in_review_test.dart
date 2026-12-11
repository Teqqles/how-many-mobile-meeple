@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review.dart';

GamePlay _play(
  int gameId,
  DateTime? date, {
  int minutes = 0,
  List<String> opponents = const [],
  String? thumbnail,
}) => GamePlay(
  gameId: gameId,
  name: 'Game $gameId',
  thumbnail: thumbnail,
  date: date,
  minutes: minutes,
  opponents: opponents,
);

YearInReview _review(List<GamePlay> plays, {Set<int> owned = const {}}) =>
    YearInReview.from(
      plays,
      year: 2026,
      now: DateTime(2026, 12, 11),
      collectionGameIds: owned,
    );

Game _owned(int id, DateTime? added) => Game(
  id: id,
  name: 'Owned $id',
  maxPlayers: 4,
  minPlayers: 1,
  maxPlaytime: 60,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  lastModified: added,
);

void main() {
  test('is empty for a year without plays', () {
    final review = _review([_play(1, DateTime(2025, 5, 1))]);

    expect(review.hasPlays, isFalse);
    expect(review.busiestMonth, isNull);
    expect(review.games, isEmpty);
  });

  test('counts plays and games in the year only', () {
    final review = _review([
      _play(1, DateTime(2026, 1, 3)),
      _play(1, DateTime(2026, 2, 3)),
      _play(2, DateTime(2026, 2, 4)),
      _play(3, DateTime(2025, 12, 31)),
      _play(4, null),
    ]);

    expect(review.totalPlays, 3);
    expect(review.distinctGames, 2);
  });

  test('ranks games by plays, then name', () {
    final review = _review([
      for (var i = 0; i < 3; i++) _play(2, DateTime(2026, 1, i + 1)),
      _play(3, DateTime(2026, 1, 1)),
      _play(1, DateTime(2026, 1, 1)),
    ]);

    expect(review.games.map((g) => (g.gameId, g.plays)), [
      (2, 3),
      (1, 1),
      (3, 1),
    ]);
  });

  test('keeps the top five', () {
    final review = _review([
      for (var id = 1; id <= 7; id++) _play(id, DateTime(2026, 1, 1)),
    ]);

    expect(review.topGames, hasLength(5));
  });

  test('takes the thumbnail any of a game\'s plays has', () {
    final review = _review([
      _play(1, DateTime(2026, 1, 1)),
      _play(1, DateTime(2026, 1, 2), thumbnail: 't.jpg'),
    ]);

    expect(review.games.single.thumbnail, 't.jpg');
  });

  test('totals plays by month and finds the busiest, later on a tie', () {
    final review = _review([
      _play(1, DateTime(2026, 3, 1)),
      _play(1, DateTime(2026, 3, 9)),
      _play(1, DateTime(2026, 7, 1)),
      _play(1, DateTime(2026, 7, 2)),
      _play(1, DateTime(2026, 12, 1)),
    ]);

    expect(review.monthPlays, [0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 0, 1]);
    expect(review.busiestMonth, 7);
  });

  test('new games are those first ever played this year', () {
    final review = _review([
      _play(1, DateTime(2025, 6, 1)),
      _play(1, DateTime(2026, 6, 1)),
      _play(2, DateTime(2026, 6, 1)),
      _play(2, DateTime(2026, 7, 1)),
      _play(3, DateTime(2026, 8, 1)),
    ]);

    expect(review.newGames.map((g) => g.gameId), [2, 3]);
  });

  test('a game with undated plays is not counted as new', () {
    final review = _review([_play(1, DateTime(2026, 6, 1)), _play(1, null)]);

    expect(review.newGames, isEmpty);
  });

  test('shelf first plays are the new games in the collection', () {
    final review = _review(
      [_play(1, DateTime(2026, 6, 1)), _play(2, DateTime(2026, 6, 1))],
      owned: {2},
    );

    expect(review.shelfFirstPlays.map((g) => g.gameId), [2]);
  });

  group('h-index', () {
    List<GamePlay> playsOf(List<int> counts) => [
      for (final (id, count) in counts.indexed)
        for (var i = 0; i < count; i++) _play(id, DateTime(2026, 1, 1 + i)),
    ];

    test('is 0 without plays', () {
      expect(_review([]).hIndex, 0);
    });

    test('is the largest N with N games of N plays or more', () {
      expect(_review(playsOf([5, 4, 3, 1])).hIndex, 3);
      expect(_review(playsOf([1, 1, 1])).hIndex, 1);
      expect(_review(playsOf([10])).hIndex, 1);
      expect(_review(playsOf([2, 2])).hIndex, 2);
    });

    test('lists the games behind it', () {
      final review = _review(playsOf([5, 4, 1]));

      expect(review.hIndexGames.map((g) => g.plays), [5, 4]);
    });
  });

  test('estimates untimed plays from the minimum playtime', () {
    final review = YearInReview.from(
      [
        _play(1, DateTime(2026, 1, 1), minutes: 90),
        _play(1, DateTime(2026, 1, 2)),
        _play(2, DateTime(2026, 1, 3)),
      ],
      year: 2026,
      now: DateTime(2026, 12, 11),
      minPlaytimeOf: (gameId) => gameId == 1 ? 45 : null,
    );

    expect(review.totalMinutes, 135);
    expect(review.estimatedMinutes, 45);
    expect(review.estimated, isTrue);
    expect(review.untimedGameIds, {2});
  });

  test('is exact when every play is timed', () {
    final review = _review([_play(1, DateTime(2026, 1, 1), minutes: 90)]);

    expect(review.estimated, isFalse);
    expect(review.untimedGameIds, isEmpty);
  });

  test('lists what joined the shelf in the year, newest first', () {
    final review = YearInReview.from(
      [_play(2, DateTime(2026, 3, 1)), _play(2, DateTime(2026, 4, 1))],
      year: 2026,
      now: DateTime(2026, 12, 11),
      ownedGames: [
        _owned(1, DateTime(2026, 2, 1)),
        _owned(2, DateTime(2026, 6, 1)),
        _owned(3, DateTime(2025, 6, 1)),
        _owned(4, null),
      ],
    );

    expect([for (final g in review.newOnShelf) g.gameId], [2, 1]);
    expect([for (final g in review.newOnShelf) g.plays], [2, 0]);
  });

  test('finds the games tied just outside the h-index', () {
    final review = _review([
      for (final (game, plays) in [(1, 3), (2, 2), (3, 2), (4, 2), (5, 1)])
        for (var i = 0; i < plays; i++) _play(game, DateTime(2026, 1, 1 + i)),
    ]);

    expect(review.hIndex, 2);
    expect([for (final g in review.hIndexTies) g.gameId], [3, 4]);
  });

  test('totals the minutes recorded', () {
    final review = _review([
      _play(1, DateTime(2026, 1, 1), minutes: 90),
      _play(1, DateTime(2026, 1, 2)),
      _play(1, DateTime(2026, 1, 3), minutes: 30),
    ]);

    expect(review.totalMinutes, 120);
  });

  test('ranks tablemates by plays together, ignoring case', () {
    final review = _review([
      _play(1, DateTime(2026, 1, 1), opponents: ['Ann', 'Bob']),
      _play(1, DateTime(2026, 1, 2), opponents: ['ann', ' ']),
      _play(1, DateTime(2026, 1, 3), opponents: ['Cal', 'Cal']),
    ]);

    expect(review.tablemates.map((t) => (t.name, t.plays)), [
      ('Ann', 2),
      ('Bob', 1),
      ('Cal', 1),
    ]);
  });

  test('the calendar covers the year', () {
    final review = _review([_play(1, DateTime(2026, 4, 1))]);

    expect(review.activity.start, DateTime(2026));
    expect(review.activity.daysPlayed, 1);
  });

  test('offers the years with dated plays, newest first', () {
    expect(
      YearInReview.yearsWithPlays([
        _play(1, DateTime(2024, 1, 1)),
        _play(1, DateTime(2026, 1, 1)),
        _play(1, null),
        _play(1, DateTime(2024, 5, 1)),
      ]),
      [2026, 2024],
    );
  });

  group('persona', () {
    String title(List<GamePlay> plays) => _review(plays).persona.title;
    List<GamePlay> days(int game, int n, {int minutes = 0, int start = 1}) => [
      for (var i = 0; i < n; i++)
        _play(game, DateTime(2026, 3, start + i * 2), minutes: minutes),
    ];

    test('a year dominated by one game is a devotee', () {
      expect(
        title([...days(1, 4), ...days(2, 3), ...days(3, 3)]),
        'The Devotee',
      );
    });

    test('a year of mostly new games is an explorer', () {
      expect(
        title([for (var g = 1; g <= 6; g++) ...days(g, 1)]),
        'The Explorer',
      );
    });

    test('a hundred hours is a marathoner', () {
      final plays = [
        for (var g = 1; g <= 4; g++) _play(g, DateTime(2024, 1, 1)),
        for (var g = 1; g <= 4; g++) ...days(g, 3, minutes: 600),
      ];
      expect(title(plays), 'The Marathoner');
    });

    test('a small year is a board gamer', () {
      expect(title(days(1, 1)), 'The Board Gamer');
    });
  });
}
