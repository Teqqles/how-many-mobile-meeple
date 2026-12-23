import '../model/game.dart';

/// What a cafe's games can be listed by.
enum CafeGameField { name, players, maxPlaytime, weight, rating }

/// An order for a cafe's games.
class CafeGameSort {
  final CafeGameField field;
  final bool ascending;

  const CafeGameSort(this.field, {required this.ascending});

  static const CafeGameSort bestRated = CafeGameSort(
    CafeGameField.rating,
    ascending: false,
  );

  /// The order after picking [field]: the other way round if it's already
  /// the one in use, else its usual way - best rated first, the rest from the
  /// lowest up.
  CafeGameSort picking(CafeGameField field) => CafeGameSort(
    field,
    ascending: field == this.field ? !ascending : field != CafeGameField.rating,
  );

  /// [games] in this order, best rated first where they tie. Games BGG has no
  /// figure for come last either way round.
  List<Game> apply(List<Game> games) => [...games]..sort(_compare);

  int _compare(Game a, Game b) {
    final byField = field == CafeGameField.name
        ? _directed(_byName(a, b))
        : _byFigure(_figure(a), _figure(b));
    if (byField != 0) return byField;
    final byRating = b.averageRating.compareTo(a.averageRating);
    return byRating != 0 ? byRating : _byName(a, b);
  }

  int _byFigure(num a, num b) {
    if (a == b) return 0;
    if (a == 0) return 1;
    if (b == 0) return -1;
    return _directed(a.compareTo(b));
  }

  int _directed(int order) => ascending ? order : -order;

  /// The figure sorted on; 0 when BGG has none.
  num _figure(Game game) => switch (field) {
    CafeGameField.players => game.maxPlayers,
    CafeGameField.maxPlaytime => game.maxPlaytime,
    CafeGameField.weight => game.averageWeight,
    CafeGameField.rating || CafeGameField.name => game.averageRating,
  };

  static int _byName(Game a, Game b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
}
