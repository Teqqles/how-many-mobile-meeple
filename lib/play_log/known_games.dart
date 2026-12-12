import 'package:how_many_mobile_meeple/model/game_play.dart';

/// What it takes to log a play of a game: enough to name and picture it.
typedef GameRef = ({int id, String name, String? thumbnail});

/// The games HMM already has names for, each once, likeliest to be logged
/// next first: those just [viewed], then [plays] newest first, then
/// [favourites], then the rest of the [owned] games by name.
List<GameRef> knownGames({
  Iterable<GameRef> viewed = const [],
  Iterable<GamePlay> plays = const [],
  Iterable<GameRef> favourites = const [],
  Iterable<GameRef> owned = const [],
}) {
  final undated = DateTime.fromMillisecondsSinceEpoch(0);
  final newestPlays = plays.toList()
    ..sort((a, b) => (b.date ?? undated).compareTo(a.date ?? undated));
  final byName = owned.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  final games = <int, GameRef>{};
  for (final game in [
    ...viewed,
    for (final play in newestPlays)
      (id: play.gameId, name: play.name, thumbnail: play.thumbnail),
    ...favourites,
    ...byName,
  ]) {
    games.update(
      game.id,
      (seen) => seen.thumbnail == null && game.thumbnail != null
          ? (id: seen.id, name: seen.name, thumbnail: game.thumbnail)
          : seen,
      ifAbsent: () => game,
    );
  }
  return games.values.toList();
}

/// The [games] with a word starting with [query], ignoring case. An exact
/// name comes first, then names starting with [query], then the rest, each
/// group keeping its order. A blank [query] matches every game.
List<GameRef> matchGames(List<GameRef> games, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return games;
  final wordStart = RegExp(
    '(?<![\\p{L}\\p{N}])${RegExp.escape(needle)}',
    unicode: true,
  );
  final exact = <GameRef>[];
  final starting = <GameRef>[];
  final within = <GameRef>[];
  for (final game in games) {
    final name = game.name.toLowerCase();
    if (name == needle) {
      exact.add(game);
    } else if (name.startsWith(needle)) {
      starting.add(game);
    } else if (wordStart.hasMatch(name)) {
      within.add(game);
    }
  }
  return [...exact, ...starting, ...within];
}
