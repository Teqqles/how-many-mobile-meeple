import 'package:flutter/foundation.dart';

import '../api/top_up_loop.dart';
import '../load_games.dart';
import '../model/game_request.dart';
import '../model/games.dart';

/// Loads a cafe's games apart from the user's own, coming back for the rest
/// while BGG is still handing them over.
class CafeLibrary extends ChangeNotifier {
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
    _games = null;
    _failed = false;
    notifyListeners();
    _fetch(request);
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
