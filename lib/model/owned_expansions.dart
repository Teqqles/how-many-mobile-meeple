import 'game.dart';

/// Groups [expansions] under each base game they expand, by name within each
/// group. An expansion that expands several base games is listed under each;
/// one that names no base game is left out, as there is nowhere to fold it.
Map<int, List<Game>> groupExpansionsByBase(Iterable<Game> expansions) {
  final byBase = <int, List<Game>>{};
  for (final expansion in expansions) {
    for (final baseId in expansion.expands.toSet()) {
      (byBase[baseId] ??= []).add(expansion);
    }
  }
  for (final group in byBase.values) {
    group.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
  return byBase;
}

/// The player counts [base] seats once [expansions] are added: the span from
/// the lowest minimum to the highest maximum of the game and each expansion.
/// An expansion with no player counts on record (zero) is ignored, as is a
/// base game's own zero minimum.
({int min, int max}) playerRangeWithExpansions(
  Game base,
  Iterable<Game> expansions,
) {
  var min = base.minPlayers;
  var max = base.maxPlayers;
  for (final expansion in expansions) {
    if (expansion.maxPlayers <= 0) continue;
    if (expansion.minPlayers > 0 && (min <= 0 || expansion.minPlayers < min)) {
      min = expansion.minPlayers;
    }
    if (expansion.maxPlayers > max) max = expansion.maxPlayers;
  }
  return (min: min, max: max);
}

/// The range [base] seats with [expansions] added, or null when they add no
/// player counts to its own.
({int min, int max})? stretchedPlayerRange(
  Game base,
  Iterable<Game> expansions,
) {
  final range = playerRangeWithExpansions(base, expansions);
  return range == base.playerRange ? null : range;
}

/// Whether [range] includes [count] players.
bool rangeSeats(({int min, int max}) range, int count) =>
    range.min <= count && count <= range.max;

/// Whether [base] seats [count] players once [expansions] are added (see
/// [playerRangeWithExpansions]).
bool seatsWithExpansions(Game base, Iterable<Game> expansions, int count) =>
    rangeSeats(playerRangeWithExpansions(base, expansions), count);

/// A player range as the app writes it: "4p" when it is a single count,
/// "2-6p" otherwise. [suffix] replaces the "p", e.g. " players".
String playerRangeLabel(({int min, int max}) range, {String suffix = 'p'}) =>
    range.min == range.max
    ? '${range.min}$suffix'
    : '${range.min}-${range.max}$suffix';

/// The base games with the most owned expansions, most first and then by
/// name, at most [limit]. Only games named in [baseNames] - the base games
/// in the collection - count, so an expansion for a game no longer owned is
/// left out.
List<({String name, int count})> mostExpandedGames(
  Map<int, List<Game>> expansionsByBase,
  Map<int, String> baseNames, {
  int limit = 5,
}) {
  final ranked =
      [
        for (final entry in expansionsByBase.entries)
          if (baseNames[entry.key] case final name?)
            (name: name, count: entry.value.length),
      ]..sort((a, b) {
        final byCount = b.count.compareTo(a.count);
        return byCount != 0 ? byCount : a.name.compareTo(b.name);
      });
  return ranked.take(limit).toList();
}
