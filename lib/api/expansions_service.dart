import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';

/// Fetches every expansion BGG lists for a game from `/game/:id/expansions`,
/// sorted by name. Results are kept for half an hour, and concurrent requests
/// for the same game share one fetch.
class ExpansionsService {
  static const int _cacheDurationMs = 30 * 60 * 1000;

  static final Map<int, ({List<Game> games, int timestamp})> _cache = {};
  static final Map<int, Future<List<Game>>> _inFlight = {};
  static http.Client? _testClient;
  static int Function() _nowMs = () => DateTime.now().millisecondsSinceEpoch;

  static void setTestClient(http.Client client) => _testClient = client;

  static void resetTestClient() {
    _testClient = null;
    _cache.clear();
    _inFlight.clear();
    _nowMs = () => DateTime.now().millisecondsSinceEpoch;
  }

  static Future<List<Game>> fetchExpansions(int gameId) {
    final cached = _cache[gameId];
    if (cached != null && _nowMs() - cached.timestamp <= _cacheDurationMs) {
      return Future.value(cached.games);
    }
    return _inFlight[gameId] ??= _doFetch(gameId);
  }

  static Future<List<Game>> _doFetch(int gameId) async {
    final url = Uri.parse(
      '${AppCommon.boardGameGeekProxyUrl}/game/$gameId/expansions',
    );
    final client = _testClient ?? http.Client();
    try {
      final response = await client.get(
        url,
        headers: {
          Settings.fieldsToReturnFromApi.header!:
              '${Settings.fieldsToReturnFromApi.value},expansion,expands',
        },
      );
      if (response.statusCode != 200) {
        throw Exception('Failed to load expansions for game $gameId');
      }
      final games = (jsonDecode(response.body) as List<dynamic>)
          .map((json) => Game.fromJson(json as Map<String, dynamic>))
          .toList();
      _cache[gameId] = (games: games, timestamp: _nowMs());
      return games;
    } finally {
      _inFlight.remove(gameId);
      if (_testClient == null) client.close();
    }
  }
}
