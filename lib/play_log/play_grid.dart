import 'package:how_many_mobile_meeple/model/game_play.dart';

/// A game's plays within one month (or among the undated plays): one tile.
class PlayGridTile {
  final int gameId;
  final String name;
  final String? thumbnail;
  final int plays;

  /// The dates of the plays, newest first; empty for undated plays.
  final List<DateTime> dates;

  /// The user's best finish among the plays, from 1; null when none says.
  final int? bestPlace;

  const PlayGridTile({
    required this.gameId,
    required this.name,
    required this.thumbnail,
    required this.plays,
    required this.dates,
    this.bestPlace,
  });
}

class PlayGridMonth {
  /// 1-12.
  final int month;
  final List<PlayGridTile> tiles;

  const PlayGridMonth(this.month, this.tiles);
}

class PlayGridYear {
  final int year;

  /// Newest month first.
  final List<PlayGridMonth> months;

  const PlayGridYear(this.year, this.months);
}

/// Plays grouped for the thumbnail grid: years newest first, months newest
/// first within each, one tile per game per month, and the undated plays
/// apart.
class PlayGrid {
  final List<PlayGridYear> years;
  final List<PlayGridTile> undated;

  const PlayGrid(this.years, this.undated);

  bool get isEmpty => years.isEmpty && undated.isEmpty;

  /// Groups [plays] by year and month. Plays of a game within a month share
  /// a tile, whether logged here or loaded from BGG. Tiles in a month run
  /// from most played to least, then by latest play.
  factory PlayGrid.from(Iterable<GamePlay> plays) {
    final dated = <(int, int), List<GamePlay>>{};
    final undated = <GamePlay>[];
    for (final play in plays) {
      final date = play.date;
      if (date == null) {
        undated.add(play);
      } else {
        (dated[(date.year, date.month)] ??= []).add(play);
      }
    }

    final monthKeys = dated.keys.toList()
      ..sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : b.$2 - a.$2);
    final years = <PlayGridYear>[];
    for (final (year, month) in monthKeys) {
      if (years.isEmpty || years.last.year != year) {
        years.add(PlayGridYear(year, []));
      }
      years.last.months.add(
        PlayGridMonth(month, _tiles(dated[(year, month)]!)),
      );
    }
    return PlayGrid(years, _tiles(undated));
  }

  static List<PlayGridTile> _tiles(List<GamePlay> plays) {
    final byGame = <int, List<GamePlay>>{};
    for (final play in plays) {
      (byGame[play.gameId] ??= []).add(play);
    }
    final tiles = [for (final group in byGame.values) _tile(group)];
    tiles.sort((a, b) {
      final byPlays = b.plays.compareTo(a.plays);
      if (byPlays != 0 || a.dates.isEmpty || b.dates.isEmpty) return byPlays;
      return b.dates.first.compareTo(a.dates.first);
    });
    return tiles;
  }

  static PlayGridTile _tile(List<GamePlay> plays) {
    final dates = [
      for (final p in plays)
        if (p.date case final date?) date,
    ]..sort((a, b) => b.compareTo(a));
    // Plays logged here carry a thumbnail BGG plays may lack, so take the
    // first one any play has.
    final thumbnail = plays
        .map((p) => p.thumbnail)
        .firstWhere((t) => t != null, orElse: () => null);
    return PlayGridTile(
      gameId: plays.first.gameId,
      name: plays.first.name,
      thumbnail: thumbnail,
      plays: plays.length,
      dates: dates,
      bestPlace: plays
          .map((p) => p.place)
          .nonNulls
          .fold<int?>(
            null,
            (best, place) => best == null || place < best ? place : best,
          ),
    );
  }
}
