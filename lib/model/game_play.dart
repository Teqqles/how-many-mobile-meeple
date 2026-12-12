/// One play of a game as summaries of play history see it - which game, when,
/// how long and with whom - whether logged here or loaded from BGG. [date] is
/// null for a BGG play recorded without one.
class GamePlay {
  final int gameId;
  final String name;
  final String? thumbnail;
  final DateTime? date;

  /// How long the play took; 0 when not recorded.
  final int minutes;

  /// The other people at the table, by name: the primary player is left out.
  final List<String> opponents;

  /// Where the primary player finished, from 1; null when not known.
  final int? place;

  const GamePlay({
    required this.gameId,
    required this.name,
    required this.thumbnail,
    required this.date,
    this.minutes = 0,
    this.opponents = const [],
    this.place,
  });
}
