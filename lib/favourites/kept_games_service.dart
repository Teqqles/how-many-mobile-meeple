import 'game_list_service.dart';

/// Games the player chose to keep, so the trade pile stops suggesting them.
class KeptGamesService extends GameListService {
  static KeptGamesService? _instance;
  static Future<KeptGamesService>? _instanceFuture;

  KeptGamesService._() : super('kept_games');

  static Future<KeptGamesService> instance() {
    if (_instance != null) return Future.value(_instance!);
    return _instanceFuture ??= _create();
  }

  static Future<KeptGamesService> _create() async {
    final svc = KeptGamesService._();
    await svc.load();
    _instance = svc;
    return svc;
  }

  static void resetForTesting() {
    _instance = null;
    _instanceFuture = null;
  }
}
