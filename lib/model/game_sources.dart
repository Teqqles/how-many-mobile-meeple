import 'game.dart';
import 'item.dart';

/// Which source (collection or geeklist) each pool game came from, so Game
/// Night can show a slot's provenance. Built at fetch time; the merged pool
/// keys games by name and loses their origin.
///
/// The source whose owner has the most expansions for a game wins. On a tie, a
/// collection beats a geeklist, then add order decides. Hotlists are ignored.
class GameSources {
  final Map<int, Item> _byGameId;

  const GameSources(this._byGameId);

  const GameSources.empty() : _byGameId = const {};

  /// The source a game came from, or null when no tracked source holds it.
  Item? sourceFor(int gameId) => _byGameId[gameId];

  /// Ranks collections ahead of geeklists (ties by add order) and walks them in
  /// that order: a game goes to the first source holding it, unless a later one
  /// has strictly more owned expansions for it. Hotlists are skipped.
  factory GameSources.fromSources(
    List<({Item item, List<Game> games})> sources,
  ) {
    final ranked =
        [
          for (var addOrder = 0; addOrder < sources.length; addOrder++)
            (addOrder: addOrder, source: sources[addOrder]),
        ]..sort((a, b) {
          final byType = _rank(a.source.item).compareTo(_rank(b.source.item));
          return byType != 0 ? byType : a.addOrder.compareTo(b.addOrder);
        });

    final best = <int, ({Item item, int expansions})>{};
    for (final entry in ranked) {
      final source = entry.source;
      if (source.item.itemType == ItemType.hotList) continue;
      for (final game in source.games) {
        final current = best[game.id];
        if (current == null || game.ownedExpansions > current.expansions) {
          best[game.id] = (item: source.item, expansions: game.ownedExpansions);
        }
      }
    }
    return GameSources({
      for (final MapEntry(:key, :value) in best.entries) key: value.item,
    });
  }

  static int _rank(Item item) => item.itemType == ItemType.collection ? 0 : 1;
}
