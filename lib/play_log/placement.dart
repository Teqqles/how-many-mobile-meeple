/// How one player did in a play.
typedef PlayerOutcome = ({bool isSelf, bool won, int? score});

/// Where the user finished among [players]: 1 for a win, 2 for second, and so
/// on, ties sharing the better place. Null when the play doesn't say: the
/// user isn't in it, nobody is marked as the winner, or a score that could
/// change the answer is missing.
///
/// Winners come first whatever their score. Everyone else ranks by score, and
/// low scores rank higher when the winner's was the lowest.
int? placeOf(Iterable<PlayerOutcome> players) {
  final self = players.where((player) => player.isSelf).firstOrNull;
  if (self == null) return null;
  if (self.won) return 1;

  final winners = players.where((player) => player.won).toList();
  final losers = players.where((player) => !player.won).toList();
  if (winners.isEmpty) return null;
  if (losers.length == 1) return winners.length + 1;

  final ownScore = self.score;
  if (ownScore == null || losers.any((player) => player.score == null)) {
    return null;
  }
  final lowestWins = lowestScoreWins(players);
  if (lowestWins == null) return null;
  final ahead = losers.where(
    (player) =>
        lowestWins ? player.score! < ownScore : player.score! > ownScore,
  );
  return winners.length + ahead.length + 1;
}

/// Whether low scores win, judged by the winners among [players] against the
/// rest, going by the scores there are. Null when they don't settle it.
bool? lowestScoreWins(Iterable<PlayerOutcome> players) {
  final winning = [
    for (final player in players)
      if (player.won) ?player.score,
  ];
  final losing = [
    for (final player in players)
      if (!player.won) ?player.score,
  ];
  if (winning.isEmpty || losing.isEmpty) return null;
  final highest = winning.every((w) => losing.every((l) => w >= l));
  final lowest = winning.every((w) => losing.every((l) => w <= l));
  if (highest == lowest) return null;
  return lowest;
}
