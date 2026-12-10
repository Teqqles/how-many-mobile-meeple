import 'dart:math';

import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';

import 'game.dart';
import 'games.dart';

typedef ClockFunction = DateTime Function();

class BggCache {
  Games _games;
  int _durationMinutes;
  late int _cacheTimestamp;
  final ClockFunction _clock;

  Games get games => _games;
  late List<Game> _remainingPool;

  int get durationInMinutes => _durationMinutes;
  Game? _stickyRandom;

  static const int _favouriteWeight = 3;

  Game? get random {
    if (games.games.isEmpty) {
      return null;
    }
    _removeIgnoredFromPool();
    if (_remainingPool.isEmpty) {
      // Drawing without replacement has emptied the pool. Rebuild it from the
      // full collection so the roll never exhausts the list - the collection
      // stays stable and we keep selecting from it however many times the user
      // rolls.
      _replenishPool();
    }
    if (_remainingPool.isEmpty) {
      // Nothing left even after rebuilding (e.g. every game is ignored).
      return _validatedSticky;
    }
    _stickyRandom = _nextRandom();
    return _stickyRandom;
  }

  Game _nextRandom() {
    var randomIndex = Random().nextInt(_remainingPool.length);
    var selectedGame = _remainingPool[randomIndex];
    _remainingPool.removeWhere((g) => g.id == selectedGame.id);
    return selectedGame;
  }

  /// Rebuilds the draw pool from the full collection. When more than one game
  /// is available, the just-shown game is held back so replenishing at the end
  /// of a cycle doesn't immediately repeat it.
  void _replenishPool() {
    _remainingPool = _buildWeightedPool();
    final sticky = _stickyRandom;
    if (sticky != null && _remainingPool.any((g) => g.id != sticky.id)) {
      _remainingPool.removeWhere((g) => g.id == sticky.id);
    }
  }

  void _removeIgnoredFromPool() {
    final ignoredService = IgnoredGamesService.cached;
    if (ignoredService == null) return;
    _remainingPool.removeWhere((g) => ignoredService.contains(g.id));
  }

  Game? get _validatedSticky {
    if (_stickyRandom == null) return null;
    final ignoredService = IgnoredGamesService.cached;
    if (ignoredService != null && ignoredService.contains(_stickyRandom!.id)) {
      _stickyRandom = null;
    }
    return _stickyRandom;
  }

  Game? get lastRandom => _validatedSticky ?? random;

  BggCache(this._games, this._durationMinutes, {ClockFunction? clock})
    : _clock = clock ?? DateTime.now {
    refreshCacheTimestamp();
    _remainingPool = _buildWeightedPool();
  }

  /// Adds [extras] to the cached games and to the random draw still under
  /// way, so they can come up without restarting the cycle or replacing the
  /// game on screen. Weighted and filtered like the rest of the pool.
  void addGames(Map<String, Game> extras) {
    final fresh = Games(
      gamesByName: {
        for (final entry in extras.entries)
          if (!_games.gamesByName.containsKey(entry.key))
            entry.key: entry.value,
      },
    );
    if (fresh.gamesByName.isEmpty) return;
    _games.addGames(fresh);
    // Draws pick a random index, so the new entries need no shuffling in.
    _remainingPool.addAll(_buildWeightedPool(from: fresh.games));
  }

  Game? randomIncludingIgnored() {
    final pool = _buildWeightedPool(includeIgnored: true);
    if (pool.isEmpty) return null;
    final index = Random().nextInt(pool.length);
    return pool[index];
  }

  List<Game> _buildWeightedPool({
    bool includeIgnored = false,
    List<Game>? from,
  }) {
    final ignoredService = IgnoredGamesService.cached;
    final favouritesService = FavouritesService.cached;

    var pool = from ?? _games.games;
    if (!includeIgnored) {
      pool = pool
          .where((g) => !(ignoredService?.contains(g.id) ?? false))
          .toList();
    }

    if (favouritesService != null) {
      final extras = <Game>[];
      for (final game in pool) {
        if (favouritesService.contains(game.id)) {
          for (var i = 1; i < _favouriteWeight; i++) {
            extras.add(game);
          }
        }
      }
      pool = [...pool, ...extras];
    }

    pool.shuffle();
    return pool;
  }

  int epochToSeconds(int millisEpoch) => (millisEpoch / 1000).floor();

  bool isStale() =>
      this._cacheTimestamp < epochToSeconds(_clock().millisecondsSinceEpoch);

  void makeStale() => this._cacheTimestamp = 0;

  void refreshCacheTimestamp() {
    this._cacheTimestamp =
        epochToSeconds(_clock().millisecondsSinceEpoch) +
        (this.durationInMinutes * 60);
  }
}
