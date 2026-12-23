import 'package:flutter/foundation.dart';

import '../api/top_up_loop.dart';
import '../load_games.dart';
import '../model/game_request.dart';
import '../model/games.dart';

/// Loads a cafe's games apart from the user's own, coming back for the rest
/// while BGG is still handing them over.
class CafeLibrary extends ChangeNotifier {
  static const Duration _keptFor = Duration(minutes: 30);

  /// Complete answers, kept for a while so that going between a cafe's games
  /// doesn't ask for its library each time.
  static final Map<GameRequest, ({Games games, DateTime at})> _kept = {};

  static Games? _keptGames(GameRequest request) {
    final kept = _kept[request];
    if (kept == null) return null;
    if (DateTime.now().difference(kept.at) < _keptFor) return kept.games;
    _kept.remove(request);
    return null;
  }

  static void _keep(GameRequest request, Games games) =>
      _kept[request] = (games: games, at: DateTime.now());

  @visibleForTesting
  static void forgetAll() => _kept.clear();

  /// Every game for [request], waiting while BGG hands them over.
  static Future<Games> everyGame(GameRequest request) async {
    final kept = _keptGames(request);
    if (kept != null) return kept;
    final games = await LoadGames.fetchGames(request);
    if (games.complete) _keep(request, games);
    return games;
  }

  final TopUpLoop _topUps = TopUpLoop();
  GameRequest? _request;
  Games? _games;
  bool _failed = false;
  bool _disposed = false;

  /// The games found so far for the last request; null until any arrive.
  Games? get games => _games;

  bool get failed => _failed;

  /// Loads the games for [request], unless they are here or on their way.
  void load(GameRequest request) {
    if (request == _request && !_failed) return;
    _topUps.restart();
    _request = request;
    _games = _keptGames(request);
    _failed = false;
    notifyListeners();
    if (_games == null) _fetch(request);
  }

  Future<void> _fetch(GameRequest request) async {
    Games? more;
    try {
      more = await LoadGames.fetchGames(request, waitForPending: false);
    } catch (_) {
      // Handled below: what's already showing stays.
    }
    if (_disposed || !identical(request, _request)) return;

    if (more == null && _games == null) {
      _failed = true;
      notifyListeners();
      return;
    }
    if (more != null) {
      final merged = Games(gamesByName: {...?_games?.gamesByName})
        ..addGames(more);
      final nothingYet = merged.games.isEmpty && !more.complete;
      _games = nothingYet ? null : merged;
      if (more.complete) _keep(request, merged);
      notifyListeners();
    }
    _topUps.after(
      complete: more?.complete ?? false,
      empty: _games == null,
      topUp: () => _fetch(request),
      onGiveUp: () {
        if (_games != null) return;
        _failed = true;
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _topUps.cancel();
    super.dispose();
  }
}
