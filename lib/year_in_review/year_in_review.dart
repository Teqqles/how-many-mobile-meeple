import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/play_ranking.dart';
import 'package:how_many_mobile_meeple/play_log/play_date_format.dart';
import 'package:how_many_mobile_meeple/model/play_activity.dart';

/// A game's plays across the year.
class GameTally {
  final int gameId;
  final String name;
  final String? thumbnail;
  final int plays;

  const GameTally({
    required this.gameId,
    required this.name,
    required this.thumbnail,
    required this.plays,
  });
}

/// Someone the primary player shared the table with, and how often.
class Tablemate {
  final String name;
  final int plays;

  const Tablemate({required this.name, required this.plays});
}

/// A year of plays summed up for the Year in Review story: what was played
/// and how often, month by month, what was new, the h-index, time at the
/// table and who with. Pure: built from plays already loaded.
class YearInReview {
  static const int topCount = 5;
  static const int tablemateCount = 6;

  final int year;
  final int totalPlays;

  /// Every game played in the year, most played first.
  final List<GameTally> games;

  /// Plays in each month, January first.
  final List<int> monthPlays;

  /// Games first played this year, ever: most played first. A game with
  /// undated plays is left out, as its first play can't be known.
  final List<GameTally> newGames;

  /// The [newGames] that are in the collection: games off the shelf at last.
  final List<GameTally> shelfFirstPlays;

  /// Whose year it is: a BGG username, if known.
  final String? player;

  /// Games and expansions added to the collection in the year, newest
  /// first, with their plays in the year. Dated by the collection entry's
  /// last change - the closest BGG gives to when it was added.
  final List<GameTally> newOnShelf;

  /// Everything owned, newest addition first (undated last), with plays in
  /// the year: the shelf [newOnShelf] joined.
  final List<GameTally> collection;

  /// The largest N where N games each had N or more plays in the year.
  final int hIndex;

  /// Minutes played: each play's recorded length, or for a play logged
  /// without one, its game's minimum playtime when known.
  final int totalMinutes;

  /// The part of [totalMinutes] estimated from minimum playtimes.
  final int estimatedMinutes;

  /// Games with plays logged without a length and no minimum playtime to
  /// estimate them by - worth looking up.
  final Set<int> untimedGameIds;

  /// Whether [totalMinutes] leans on estimates.
  bool get estimated => estimatedMinutes > 0;

  /// The people played with most, most first.
  final List<Tablemate> tablemates;

  /// Day by day, for the calendar card.
  final PlayActivity activity;

  const YearInReview._({
    required this.year,
    required this.totalPlays,
    required this.games,
    required this.monthPlays,
    required this.newGames,
    required this.shelfFirstPlays,
    required this.newOnShelf,
    required this.collection,
    required this.player,
    required this.hIndex,
    required this.totalMinutes,
    required this.estimatedMinutes,
    required this.untimedGameIds,
    required this.tablemates,
    required this.activity,
  });

  bool get hasPlays => totalPlays > 0;

  int get distinctGames => games.length;

  List<GameTally> get topGames => games.take(topCount).toList();

  /// The month with the most plays, 1-12; the later on a tie. Null without
  /// plays.
  int? get busiestMonth {
    if (!hasPlays) return null;
    var busiest = 0;
    for (var month = 1; month < 12; month++) {
      if (monthPlays[month] >= monthPlays[busiest]) busiest = month;
    }
    return busiest + 1;
  }

  /// A character for the year, for the closing card: the first of these the
  /// year earns, in order.
  ({String title, String line}) get persona {
    if (games.isNotEmpty &&
        totalPlays >= 5 &&
        games.first.plays * 5 >= totalPlays * 2) {
      return (title: 'The Devotee', line: 'One game ruled your table');
    }
    if (newGames.length >= 5 && newGames.length * 2 >= distinctGames) {
      return (title: 'The Explorer', line: 'Always chasing the next new box');
    }
    if (totalMinutes >= 100 * 60) {
      return (title: 'The Marathoner', line: 'Over 100 hours at the table');
    }
    if (tablemates.length >= 5) {
      return (title: 'The Host', line: 'Everyone wanted a seat at your table');
    }
    if (activity.longestStreak >= 4) {
      return (title: 'The Regular', line: 'Game night became a habit');
    }
    if (distinctGames >= 20) {
      return (
        title: 'The Connoisseur',
        line: 'A taste for a bit of everything',
      );
    }
    return (title: 'The Board Gamer', line: 'Another year of great games');
  }

  /// The games that make up the [hIndex]: the top [hIndex] games.
  List<GameTally> get hIndexGames => games.take(hIndex).toList();

  /// Games just outside the [hIndex], played as often as its last game:
  /// one more play of any would not raise it, but they came close.
  List<GameTally> get hIndexTies => [
    for (final game in games.skip(hIndex))
      if (hIndex > 0 && game.plays == hIndex) game,
  ];

  /// Year in Review season: December, when the year's own review opens,
  /// until the second week of January is out.
  static bool inSeason(DateTime now) => seasonYear(now) != null;

  /// The year the season under way at [now] reviews: this one in December,
  /// last year in early January. Null out of season.
  static int? seasonYear(DateTime now) => switch (now.month) {
    _seasonMonth => now.year,
    DateTime.january when now.day <= _seasonLastJanuaryDay => now.year - 1,
    _ => null,
  };

  static const _seasonMonth = DateTime.december;
  static const _seasonLastJanuaryDay = 14;

  /// The month the season opens, for copy: "December".
  static String get seasonName => PlayDateFormat.monthName(_seasonMonth);

  /// The first year with a Year in Review; earlier years are never shown.
  static const firstYear = 2026;

  /// Years whose review can be seen at [now], newest first: those with
  /// plays or with games added to [ownedGames], past years from [firstYear]
  /// on, and this year once it's in season. A collection that grew has a
  /// story to tell even without plays.
  static List<int> reviewableYears(
    Iterable<GamePlay> plays,
    DateTime now, {
    Iterable<Game> ownedGames = const [],
  }) {
    final years = {
      ...yearsWithPlays(plays),
      for (final game in ownedGames)
        if (game.lastModified case final added?) added.year,
    };
    return [
      for (final year in years)
        if (year >= firstYear && (year < now.year || year == seasonYear(now)))
          year,
    ]..sort((a, b) => b.compareTo(a));
  }

  /// Years with dated plays, newest first.
  static List<int> yearsWithPlays(Iterable<GamePlay> plays) =>
      PlayActivity.yearsOf(plays);

  factory YearInReview.from(
    Iterable<GamePlay> plays, {
    required int year,
    required DateTime now,
    Set<int> collectionGameIds = const {},
    int? Function(int gameId)? minPlaytimeOf,
    Iterable<Game> ownedGames = const [],
    String? player,
  }) {
    final inYear = <GamePlay>[];
    final firstPlayed = <int, DateTime>{};
    final undatedGames = <int>{};
    for (final play in plays) {
      final date = play.date;
      if (date == null) {
        undatedGames.add(play.gameId);
        continue;
      }
      final first = firstPlayed[play.gameId];
      if (first == null || date.isBefore(first))
        firstPlayed[play.gameId] = date;
      if (date.year == year) inYear.add(play);
    }

    final monthPlays = List.filled(12, 0);
    final byGame = <int, List<GamePlay>>{};
    final tablemates = <String, ({String name, int plays})>{};
    var totalMinutes = 0;
    var estimatedMinutes = 0;
    final untimedGameIds = <int>{};
    for (final play in inYear) {
      monthPlays[play.date!.month - 1]++;
      (byGame[play.gameId] ??= []).add(play);
      if (play.minutes > 0) {
        totalMinutes += play.minutes;
      } else if (minPlaytimeOf?.call(play.gameId) case final minutes?) {
        totalMinutes += minutes;
        estimatedMinutes += minutes;
      } else {
        untimedGameIds.add(play.gameId);
      }
      for (final name in play.opponents.map((n) => n.trim()).toSet()) {
        if (name.isEmpty) continue;
        final key = name.toLowerCase();
        final seen = tablemates[key];
        tablemates[key] = (
          name: seen?.name ?? name,
          plays: (seen?.plays ?? 0) + 1,
        );
      }
    }

    final games = [
      for (final group in byGame.values)
        GameTally(
          gameId: group.first.gameId,
          name: group.first.name,
          thumbnail: group
              .map((p) => p.thumbnail)
              .firstWhere((t) => t != null, orElse: () => null),
          plays: group.length,
        ),
    ]..sort(_mostPlayedFirst);

    final newGames = [
      for (final game in games)
        if (!undatedGames.contains(game.gameId) &&
            firstPlayed[game.gameId]!.year == year)
          game,
    ];

    var hIndex = 0;
    while (hIndex < games.length && games[hIndex].plays > hIndex) {
      hIndex++;
    }

    GameTally tally(Game game) => GameTally(
      gameId: game.id,
      name: game.name,
      thumbnail: game.thumbnail,
      plays: byGame[game.id]?.length ?? 0,
    );
    final shelf = ownedGames.toList()
      ..sort(
        (a, b) => switch ((a.lastModified, b.lastModified)) {
          (final x?, final y?) => y.compareTo(x),
          (null, null) => 0,
          (null, _) => 1,
          (_, null) => -1,
        },
      );

    return YearInReview._(
      year: year,
      totalPlays: inYear.length,
      games: games,
      monthPlays: monthPlays,
      newGames: newGames,
      shelfFirstPlays: [
        for (final game in newGames)
          if (collectionGameIds.contains(game.gameId)) game,
      ],
      newOnShelf: [
        for (final game in shelf)
          if (game.lastModified?.year == year) tally(game),
      ],
      collection: [for (final game in shelf) tally(game)],
      hIndex: hIndex,
      totalMinutes: totalMinutes,
      estimatedMinutes: estimatedMinutes,
      player: player,
      untimedGameIds: untimedGameIds,
      tablemates:
          (tablemates.values.toList()..sort(
                (a, b) => byPlaysThenName(a.plays, a.name, b.plays, b.name),
              ))
              .take(tablemateCount)
              .map((t) => Tablemate(name: t.name, plays: t.plays))
              .toList(),
      activity: PlayActivity.from(inYear, now: now, year: year),
    );
  }

  static int _mostPlayedFirst(GameTally a, GameTally b) =>
      byPlaysThenName(a.plays, a.name, b.plays, b.name);
}
