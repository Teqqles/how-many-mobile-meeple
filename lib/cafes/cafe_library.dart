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

  static void _keep(GameRequest request, Games games) {
    final now = DateTime.now();
    _kept
      ..removeWhere((_, kept) => now.difference(kept.at) >= _keptFor)
      ..[request] = (games: games, at: now);
  }

  /// Answers on their way, shared by all that ask for the same games.
  static final Map<(GameRequest, bool), Future<Games>> _asking = {};

  /// Asks for [request]'s games, as far as BGG has handed them over or, for
  /// the [whole] of them, once it has. A complete answer is kept even if the
  /// page that asked has moved on.
  static Future<Games> _ask(GameRequest request, {bool whole = false}) =>
      _asking[(request, whole)] ??=
          LoadGames.fetchGames(
                request,
                acceptPartial: !whole,
                waitForPending: whole,
              )
              .then((games) {
                if (games.complete) _keep(request, games);
                return games;
              })
              .whenComplete(() {
                _asking.remove((request, whole));
              });

  @visibleForTesting
  static void forgetAll() {
    _kept.clear();
    _asking.clear();
  }

  /// Every game for [request], waiting while BGG hands them over.
  static Future<Games> everyGame(GameRequest request) async {
    if (_asking[(request, false)] case final onItsWay?) {
      try {
        await onItsWay;
      } catch (_) {
        // Asked again below.
      }
    }
    return _keptGames(request) ?? await _ask(request, whole: true);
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
      more = await _ask(request);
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
