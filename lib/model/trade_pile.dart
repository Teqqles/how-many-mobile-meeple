import 'package:how_many_mobile_meeple/util/whole_years.dart';

import 'game.dart';
import 'game_play.dart';
import 'owned_expansions.dart';

/// A game that might be worth selling or trading, and why.
class TradeCandidate {
  final Game game;

  /// When the game was last played, or if never, when it was bought. Null
  /// when it was never played and BGG gives no ownership date.
  final DateTime? idleSince;

  /// How long the game has gone unplayed, e.g. "Unplayed 3 yrs".
  final String idleLabel;

  /// What else counts against it, e.g. "Doesn't seat 4". Never empty.
  final List<String> reasons;

  const TradeCandidate({
    required this.game,
    required this.idleSince,
    required this.idleLabel,
    required this.reasons,
  });
}

/// How long a game goes without a play before it counts as not played
/// lately, and how far back plays show the player's taste and group.
const int _recentYears = 2;

/// How long a new game has to reach the table before it can be suggested.
const int _graceYears = 1;

/// How far a game's weight can be from the average played.
const double _weightTolerance = 1.0;

/// The games in [collection] that might be worth trading: not played lately,
/// and also low rated for the collection, off the player's taste or the
/// wrong size for their group. Most reasons first, then longest unplayed.
///
/// [plays] is every play the player has made. [playCount] also counts those
/// BGG gives only as a total. A rule is skipped where its data is missing, so
/// a gap on BGG never puts a game on the pile.
List<TradeCandidate> tradePile({
  required Iterable<Game> collection,
  required Iterable<GamePlay> plays,
  required int Function(int gameId) playCount,
  required List<Game> Function(int gameId) expansionsFor,
  required DateTime now,
}) {
  final games = collection.toList();
  final lastPlayed = _lastPlayedByGame(plays);
  final recentPlays = [
    for (final play in plays)
      if (play.date case final date? when _isRecent(date, now)) play,
  ];
  final ratingCutoff = _bottomQuarterCutoff(games);
  final usualWeight = _averageWeightPlayed(games, recentPlays);
  final groupSize = _usualPlayerCount(recentPlays);

  final pile = <TradeCandidate>[];
  for (final game in games) {
    final idle = _idle(game, lastPlayed[game.id], playCount(game.id), now);
    if (idle == null) continue;
    final reasons = [
      if (groupSize != null &&
          game.maxPlayers > 0 &&
          !seatsWithExpansions(game, expansionsFor(game.id), groupSize))
        "Doesn't seat $groupSize",
      ?_weightReason(game.averageWeight, usualWeight),
      if (ratingCutoff != null &&
          game.averageRating > 0 &&
          game.averageRating < ratingCutoff)
        'Low rated',
    ];
    if (reasons.isEmpty) continue;
    pile.add(
      TradeCandidate(
        game: game,
        idleSince: idle.since,
        idleLabel: idle.label,
        reasons: reasons,
      ),
    );
  }
  return pile..sort(_strongestCaseFirst);
}

bool _isRecent(DateTime date, DateTime now) =>
    wholeYears(date, now) < _recentYears;

Map<int, DateTime> _lastPlayedByGame(Iterable<GamePlay> plays) {
  final last = <int, DateTime>{};
  for (final play in plays) {
    final date = play.date;
    if (date == null) continue;
    final known = last[play.gameId];
    if (known == null || date.isAfter(known)) last[play.gameId] = date;
  }
  return last;
}

/// How long [game] has gone unplayed, or null if it was played lately, is
/// still new, or was played but nothing says when.
({DateTime? since, String label})? _idle(
  Game game,
  DateTime? lastPlayed,
  int playCount,
  DateTime now,
) {
  final owned = game.lastModified;
  if (owned != null && wholeYears(owned, now) < _graceYears) return null;
  if (lastPlayed != null) {
    if (_isRecent(lastPlayed, now)) return null;
    return (
      since: lastPlayed,
      label: 'Last played ${_years(wholeYears(lastPlayed, now))} ago',
    );
  }
  if (playCount > 0) return null;
  return (
    since: owned,
    label: owned == null
        ? 'Never played'
        : 'Unplayed ${_years(wholeYears(owned, now))}',
  );
}

String _years(int years) => years == 1 ? '1 yr' : '$years yrs';

/// The rating that a quarter of the rated [games] fall below, or null with
/// too few rated games for a quarter to mean anything.
double? _bottomQuarterCutoff(List<Game> games) {
  final ratings = [
    for (final game in games)
      if (game.averageRating > 0) game.averageRating,
  ]..sort();
  final quarter = ratings.length ~/ 4;
  return quarter == 0 ? null : ratings[quarter];
}

/// The average weight of the [games] played in [recentPlays], each counted
/// once, or null when none has a weight. A game played but not owned has no
/// weight here, so it doesn't count.
double? _averageWeightPlayed(List<Game> games, List<GamePlay> recentPlays) {
  final playedIds = {for (final play in recentPlays) play.gameId};
  final weights = [
    for (final game in games)
      if (game.averageWeight > 0 && playedIds.contains(game.id))
        game.averageWeight,
  ];
  if (weights.isEmpty) return null;
  return weights.reduce((a, b) => a + b) / weights.length;
}

String? _weightReason(double weight, double? usualWeight) {
  if (weight <= 0 || usualWeight == null) return null;
  final difference = weight - usualWeight;
  if (difference > _weightTolerance) return 'Heavier than you play';
  if (difference < -_weightTolerance) return 'Lighter than you play';
  return null;
}

/// The player count [recentPlays] had most often, the smaller on a tie, or
/// null when none lists who played. A play listing nobody else is skipped:
/// it can't be told apart from one with no players recorded.
int? _usualPlayerCount(List<GamePlay> recentPlays) {
  final tally = <int, int>{};
  for (final play in recentPlays) {
    if (play.opponents.isEmpty) continue;
    tally.update(play.opponents.length + 1, (n) => n + 1, ifAbsent: () => 1);
  }
  int? usual;
  for (final MapEntry(key: count, value: times) in tally.entries) {
    if (usual == null ||
        times > tally[usual]! ||
        (times == tally[usual]! && count < usual)) {
      usual = count;
    }
  }
  return usual;
}

/// Games idle since an unknown date come after those with one.
int _strongestCaseFirst(TradeCandidate a, TradeCandidate b) {
  final byReasons = b.reasons.length.compareTo(a.reasons.length);
  if (byReasons != 0) return byReasons;
  final byIdle = switch ((a.idleSince, b.idleSince)) {
    (final a?, final b?) => a.compareTo(b),
    (null, null) => 0,
    (null, _) => 1,
    (_, null) => -1,
  };
  return byIdle != 0 ? byIdle : a.game.name.compareTo(b.game.name);
}
