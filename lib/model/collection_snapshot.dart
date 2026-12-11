import 'game.dart';

/// A player's collection, read once from the API's raw JSON (expansions
/// included and flagged): what both the primary player's model and a
/// shared link's page need from it.
class CollectionSnapshot {
  /// Base games owned, by id; expansions are kept apart so collection stats
  /// count base games only.
  final Set<int> baseGameIds;

  /// Base games owned, with their details.
  final Map<int, Game> baseGames;

  /// Expansions owned.
  final List<Game> expansions;

  /// Thumbnail URLs, by game id.
  final Map<int, String> thumbnails;

  /// Minimum playtimes in minutes, by game id, where BGG lists one.
  final Map<int, int> minPlaytimes;

  const CollectionSnapshot({
    this.baseGameIds = const {},
    this.baseGames = const {},
    this.expansions = const [],
    this.thumbnails = const {},
    this.minPlaytimes = const {},
  });

  factory CollectionSnapshot.fromJson(List<dynamic> collection) {
    final items = collection.cast<Map<String, dynamic>>();
    bool isExpansion(Map<String, dynamic> item) => item['expansion'] == true;
    return CollectionSnapshot(
      baseGameIds: {
        for (final item in items)
          if (!isExpansion(item)) item['id'] as int,
      },
      baseGames: {
        for (final item in items)
          if (!isExpansion(item) && item['name'] is String)
            item['id'] as int: Game.fromJson(item),
      },
      expansions: [
        for (final item in items)
          if (isExpansion(item)) Game.fromJson(item),
      ],
      thumbnails: {
        for (final item in items)
          if (item['thumbnail'] case final String thumbnail)
            item['id'] as int: thumbnail,
      },
      minPlaytimes: {
        for (final item in items)
          if (item['minplaytime'] case final int minutes when minutes > 0)
            item['id'] as int: minutes,
      },
    );
  }

  /// Everything owned, base games and expansions, each once.
  Iterable<Game> get owned => {
    for (final game in baseGames.values) game.id: game,
    for (final expansion in expansions) expansion.id: expansion,
  }.values;
}
