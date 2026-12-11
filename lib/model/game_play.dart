/// One play of a game as summaries of play history see it - which game, and
/// when - whether logged here or loaded from BGG. [date] is null for a BGG
/// play recorded without one.
class GamePlay {
  final int gameId;
  final String name;
  final String? thumbnail;
  final DateTime? date;

  const GamePlay({
    required this.gameId,
    required this.name,
    required this.thumbnail,
    required this.date,
  });
}
