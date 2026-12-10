import 'dart:math';

import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_sources.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

/// The slots that make up an evening's lineup. The outro is a wind-down game
/// played after the main on a long night. The expansion suggestion is not a
/// slot: suggestions follow the main and the backup (see
/// [GameNightPlanner.pickExpansions]).
enum GameNightSlot { filler, main, backup, outro }

/// Splits fetched games into the base-game pool the slots draw from and the
/// expansions a source owns, which only the expansion suggestion uses.
/// Expansions only a hotlist carries are dropped, as nobody owns them.
({List<Game> pool, List<Game> expansions}) splitOwnedExpansions(
  List<Game> games,
  GameSources sources,
) {
  final pool = <Game>[];
  final expansions = <Game>[];
  for (final game in games) {
    if (!game.isExpansion) {
      pool.add(game);
    } else if (sources.sourceFor(game.id) != null) {
      expansions.add(game);
    }
  }
  return (pool: pool, expansions: expansions);
}

/// A recommended evening lineup. Any slot may be null when the collection
/// cannot fill it within the time budget.
class GameNightLineup {
  final Game? filler;
  final Game? main;
  final Game? backup;
  final Game? outro;

  const GameNightLineup({this.filler, this.main, this.backup, this.outro});

  Game? slot(GameNightSlot slot) => switch (slot) {
    GameNightSlot.filler => filler,
    GameNightSlot.main => main,
    GameNightSlot.backup => backup,
    GameNightSlot.outro => outro,
  };

  bool get isEmpty =>
      filler == null && main == null && backup == null && outro == null;
}

/// Serialises a lineup's game ids for a shareable permalink and reads them
/// back. Four `-`-separated segments in slot order, `0` for an empty slot,
/// e.g. `12-45-0-8`.
///
/// A segment may bake in its source as `id~<sourceToken>`, so a shared lineup
/// shows the sender's provenance rather than each recipient's own. The source
/// token is percent-encoded (with `-` and `~` also escaped) so neither
/// separator appears inside it. A segment with no `~` is a plain id, so old
/// sourceless links still decode.
class GameNightPermalink {
  static const String _separator = '-';
  static const String _sourceSeparator = '~';

  static const _slotOrder = [
    GameNightSlot.filler,
    GameNightSlot.main,
    GameNightSlot.backup,
    GameNightSlot.outro,
  ];

  /// Encodes [lineup] as the permalink token, baking in each [slotSources]
  /// entry that names a source for a filled slot.
  static String encode(
    GameNightLineup lineup, {
    Map<GameNightSlot, Item?> slotSources = const {},
  }) => _slotOrder
      .map((slot) {
        final game = lineup.slot(slot);
        if (game == null) return '0';
        final source = slotSources[slot];
        if (source == null) return '${game.id}';
        return '${game.id}$_sourceSeparator${_encodeSource(source)}';
      })
      .join(_separator);

  /// Maps each slot to its game id, skipping empty slots. A malformed token
  /// yields an empty map so the lineup regenerates normally.
  static Map<GameNightSlot, int> decode(String token) {
    final segments = _segments(token);
    if (segments == null) return const {};

    final bySlot = <GameNightSlot, int?>{};
    for (var i = 0; i < _slotOrder.length; i++) {
      bySlot[_slotOrder[i]] = int.tryParse(_idPart(segments[i]));
    }
    bySlot.removeWhere((_, id) => id == null || id <= 0);
    return bySlot.map((slot, id) => MapEntry(slot, id!));
  }

  /// Maps each slot that baked in a source to the [Item] it names. Plain-id
  /// segments (old links, or an unknown source) and empty slots are absent.
  static Map<GameNightSlot, Item> decodeSources(String token) {
    final segments = _segments(token);
    if (segments == null) return const {};

    final bySlot = <GameNightSlot, Item>{};
    for (var i = 0; i < _slotOrder.length; i++) {
      final segment = segments[i];
      final separator = segment.indexOf(_sourceSeparator);
      if (separator < 0) continue;

      final id = int.tryParse(segment.substring(0, separator));
      if (id == null || id <= 0) continue;
      bySlot[_slotOrder[i]] = Item.fromUrlToken(
        segment.substring(separator + 1),
      );
    }
    return bySlot;
  }

  /// The four raw slot segments, or null when [token] is not four segments.
  static List<String>? _segments(String token) {
    final segments = token.split(_separator);
    return segments.length == _slotOrder.length ? segments : null;
  }

  static String _idPart(String segment) {
    final separator = segment.indexOf(_sourceSeparator);
    return separator < 0 ? segment : segment.substring(0, separator);
  }

  /// Percent-encodes a source token, also escaping `-` and `~` (untouched by
  /// [Uri.encodeComponent]) so neither separator appears inside it.
  static String _encodeSource(Item source) =>
      Uri.encodeComponent(source.toUrlToken())
          .replaceAll(_separator, '%2D')
          .replaceAll(_sourceSeparator, '%7E');
}

/// Builds a Game Night lineup from a pool of games and a time budget.
///
/// Pure and dependency-free: selection among equally valid candidates goes
/// through [_pick], which tests override for deterministic results.
class GameNightPlanner {
  /// Playtime ceiling for a filler or the wind-down outro. Inclusive.
  static const int fillerMaxMinutes = 45;

  /// The main must be at least this fraction of the longest fitting game, so
  /// regenerate varies the centrepiece instead of always the longest title.
  static const double mainLengthTolerance = 0.7;

  /// Suggest an outro only past this budget, and only when a short game still
  /// fits the leftover time.
  static const int outroMinDurationMinutes = 120;

  /// Draw entries per favourite: this many times likelier than an equal
  /// non-favourite - a nudge, not a guarantee.
  static const int favouriteWeight = 3;

  /// Setup/teardown minutes reserved around a game, by weight, charged against
  /// the budget alongside its playtime.
  static const int lightOverheadMinutes = 5;
  static const int mediumOverheadMinutes = 10;
  static const int heavyOverheadMinutes = 15;

  /// How many owned expansions to suggest for the main at once.
  static const int maxSuggestedExpansions = 3;

  final int Function(int count) _pick;

  /// Favourite ids, weighted up in every draw for one [plan] call.
  Set<int> _favourites = const {};

  /// Play counts by game id; break the empty-slot fallback toward well-played
  /// games. Empty until plays load, when the fallback falls back on length.
  Map<int, int> _playCounts = const {};

  GameNightPlanner({int Function(int count)? pick})
    : _pick = pick ?? ((count) => Random().nextInt(count));

  /// Fills the unpinned slots from [pool] within [durationMinutes]. Pinned
  /// games stay put and are never reused. Filler plus main must fit the
  /// budget; the backup is an alternative to the main, so it adds no time.
  ///
  /// A slot in [lockedEmpty] (and not pinned) is left deliberately empty rather
  /// than auto-filled - used to reproduce a shared lineup exactly, so a slot the
  /// sender left blank does not fill with a different game on every reload.
  GameNightLineup plan({
    required List<Game> pool,
    required int durationMinutes,
    Map<GameNightSlot, Game> pinned = const {},
    Map<GameNightSlot, String> slotMechanics = const {},
    bool includeOutro = true,
    Set<int> favouriteIds = const {},
    Map<int, int> playCounts = const {},
    Set<GameNightSlot> lockedEmpty = const {},
  }) {
    _favourites = favouriteIds;
    _playCounts = playCounts;
    final used = pinned.values.map((g) => g.id).toSet();

    Game? fill(GameNightSlot slot, Game? Function() picker) {
      if (pinned.containsKey(slot)) return pinned[slot];
      if (lockedEmpty.contains(slot)) return null;
      return picker();
    }

    final filler = fill(
      GameNightSlot.filler,
      () => _pickFiller(pool, used, slotMechanics[GameNightSlot.filler]),
    );
    if (filler != null) used.add(filler.id);

    final remaining = durationMinutes - _cost(filler);
    final main = fill(
      GameNightSlot.main,
      () => _pickMain(pool, used, remaining, slotMechanics[GameNightSlot.main]),
    );
    if (main != null) used.add(main.id);

    final backup = fill(
      GameNightSlot.backup,
      () => _pickBackup(
        pool,
        used,
        main,
        remaining,
        slotMechanics[GameNightSlot.backup],
      ),
    );

    // Backup is an alternative to the main, so it is not used against the outro.
    final outro = !includeOutro
        ? null
        : fill(
            GameNightSlot.outro,
            () => _pickOutro(
              pool,
              used,
              durationMinutes,
              remaining,
              main,
              slotMechanics[GameNightSlot.outro],
            ),
          );

    return GameNightLineup(
      filler: filler,
      main: main,
      backup: backup,
      outro: outro,
    );
  }

  /// Narrows candidates to games carrying [mechanic]; null draws from the pool.
  bool _matchesMechanic(Game game, String? mechanic) =>
      mechanic == null || game.mechanics.contains(mechanic);

  /// A game still eligible for a slot: not already placed, has a real playtime,
  /// and carries any required mechanic. Each picker adds its own constraints.
  bool _isAvailable(Game game, Set<int> used, String? mechanic) =>
      !used.contains(game.id) &&
      game.maxPlaytime > 0 &&
      _matchesMechanic(game, mechanic);

  Game? _pickFiller(List<Game> pool, Set<int> used, String? mechanic) {
    final candidates = pool
        .where(
          (g) =>
              _isAvailable(g, used, mechanic) &&
              g.maxPlaytime <= fillerMaxMinutes,
        )
        .toList();
    return _choose(candidates);
  }

  Game? _pickMain(
    List<Game> pool,
    Set<int> used,
    int remaining,
    String? mechanic,
  ) {
    final fitting = pool
        .where((g) => _isAvailable(g, used, mechanic) && _cost(g) <= remaining)
        .toList();
    if (fitting.isEmpty) return null;

    // A long game, but not rigidly the longest - anything within a band of the
    // longest counts, so regenerate can vary the centrepiece.
    final longest = fitting
        .map((g) => g.maxPlaytime)
        .reduce((a, b) => a > b ? a : b);
    final threshold = longest * mainLengthTolerance;
    final centrepieces = fitting
        .where((g) => g.maxPlaytime >= threshold)
        .toList();
    return _choose(centrepieces);
  }

  Game? _pickBackup(
    List<Game> pool,
    Set<int> used,
    Game? main,
    int remaining,
    String? mechanic,
  ) {
    if (main == null) return null;

    final tolerance = max(15, (main.maxPlaytime * 0.3).round());
    final similar = pool
        .where(
          (g) =>
              _isAvailable(g, used, mechanic) &&
              _cost(g) <= remaining &&
              (g.maxPlaytime - main.maxPlaytime).abs() <= tolerance,
        )
        .toList();
    if (similar.isEmpty) return null;

    // Prefer a different complexity band so the backup feels like a real
    // alternative; else any similar-length game.
    final mainBand = _weightBand(main.averageWeight);
    final contrasting = similar
        .where((g) => _weightBand(g.averageWeight) != mainBand)
        .toList();
    return _choose(contrasting.isNotEmpty ? contrasting : similar);
  }

  Game? _pickOutro(
    List<Game> pool,
    Set<int> used,
    int durationMinutes,
    int remainingAfterFiller,
    Game? main,
    String? mechanic,
  ) {
    // A closer needs a long night, a set main, and leftover time to play it.
    if (durationMinutes <= outroMinDurationMinutes || main == null) return null;
    final remaining = remainingAfterFiller - _cost(main);

    final candidates = pool
        .where(
          (g) =>
              _isAvailable(g, used, mechanic) &&
              g.maxPlaytime <= fillerMaxMinutes &&
              _cost(g) <= remaining,
        )
        .toList();
    final closer = _choose(candidates);
    if (closer != null) return closer;

    // No short closer fits: offer a well-played game that still fits - fast to
    // set up for a few quick rounds.
    final fallback = pool
        .where((g) => _isAvailable(g, used, mechanic) && _cost(g) <= remaining)
        .toList();
    return _pickReplayable(fallback);
  }

  /// Most-played game in [candidates]; with no play history the shortest wins,
  /// as it is the easiest to replay. Null when empty.
  Game? _pickReplayable(List<Game> candidates) {
    if (candidates.isEmpty) return null;

    final played =
        candidates.where((g) => (_playCounts[g.id] ?? 0) > 0).toList()
          ..sort((a, b) => _playCounts[b.id]!.compareTo(_playCounts[a.id]!));
    if (played.isNotEmpty) return played.first;

    return ([
      ...candidates,
    ]..sort((a, b) => a.maxPlaytime.compareTo(b.maxPlaytime))).first;
  }

  /// The owned expansions for [main], from [expansions] by the games each one
  /// expands. Up to [maxSuggestedExpansions] are drawn at random to the front
  /// as tonight's suggestion (many stack, e.g. Cthulhu Wars factions); the
  /// rest follow in their original order. Empty when there is no main or none
  /// fits it. Not weighted by favourites: they are add-ons to the main, not
  /// picks of their own.
  List<Game> pickExpansions(Game? main, List<Game> expansions) {
    if (main == null) return const [];
    final remaining = expansions
        .where((e) => e.id != main.id && e.expands.contains(main.id))
        .toList();
    final drawn = <Game>[];
    while (drawn.length < maxSuggestedExpansions && remaining.isNotEmpty) {
      drawn.add(remaining.removeAt(_pick(remaining.length)));
    }
    return [...drawn, ...remaining];
  }

  Game? _choose(List<Game> candidates) {
    if (candidates.isEmpty) return null;
    final weighted = _weightFavourites(candidates);
    return weighted[_pick(weighted.length)];
  }

  /// Repeats each favourite in the draw list to boost it without excluding
  /// others. Order is kept, so [_pick] 0 still lands on the first candidate.
  List<Game> _weightFavourites(List<Game> candidates) {
    if (_favourites.isEmpty) return candidates;
    final weighted = <Game>[];
    for (final game in candidates) {
      final copies = _favourites.contains(game.id) ? favouriteWeight : 1;
      for (var i = 0; i < copies; i++) {
        weighted.add(game);
      }
    }
    return weighted;
  }

  /// Playtime plus reserved overhead. An unfilled slot costs nothing.
  int _cost(Game? game) =>
      game == null ? 0 : game.maxPlaytime + overheadFor(game);

  /// Setup/teardown minutes for [game] by weight; the view shows this as the
  /// changeover between sections.
  static int overheadFor(Game game) =>
      switch (_weightBand(game.averageWeight)) {
        0 => lightOverheadMinutes,
        1 => mediumOverheadMinutes,
        _ => heavyOverheadMinutes,
      };

  /// Budget minus every played game and its overhead, clamped at zero. The
  /// backup is an alternative to the main, so it never counts.
  static int spareMinutes({
    required int durationMinutes,
    Game? filler,
    Game? main,
    Game? outro,
  }) {
    var used = 0;
    for (final game in [filler, main, outro]) {
      if (game != null) used += game.maxPlaytime + overheadFor(game);
    }
    final spare = durationMinutes - used;
    return spare < 0 ? 0 : spare;
  }

  static int _weightBand(double weight) {
    if (weight < 2.0) return 0;
    if (weight <= 3.0) return 1;
    return 2;
  }
}
