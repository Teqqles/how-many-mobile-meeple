import 'game_play.dart';

/// Whether the play-based parts of the app - Shelf of Shame, Play History,
/// play insights, "Unplayed only" - have anything to offer. Year in Review
/// stands apart: a collection that grew has a story without plays.
class PlayFeatures {
  /// The collection page's name: Shelf of Shame with play features, a plain
  /// collection without (see AppModel.showPlayFeatures).
  static String shelfTitle(bool showPlayFeatures) =>
      showPlayFeatures ? 'Shelf of Shame' : 'My Collection';

  /// How far back a play still counts as recent.
  static const recentWindow = Duration(days: 365);

  /// Whether any of [plays] was played in the last 12 months before [now].
  /// Undated plays don't count: nothing says when they were.
  static bool hasRecentPlays(Iterable<GamePlay> plays, DateTime now) {
    final since = now.subtract(recentWindow);
    return plays.any((play) => play.date?.isAfter(since) ?? false);
  }
}
