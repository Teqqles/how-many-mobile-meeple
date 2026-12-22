import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';

class _CachedGame {
  final Game game;
  final int timestamp;

  _CachedGame(this.game, this.timestamp);

  bool get isStale => GameDetailService._nowMs() - timestamp > _cacheDurationMs;

  static const int _cacheDurationMs = 30 * 60 * 1000;
}

class GameDetailService {
  static final Map<int, _CachedGame> _cache = {};
  static final Map<int, Future<Game>> _inFlight = {};
  static http.Client? _testClient;
  static int Function() _nowMs = () => DateTime.now().millisecondsSinceEpoch;

  static void setTestClient(http.Client client) => _testClient = client;
  static void resetTestClient() {
    _testClient = null;
    _cache.clear();
    _inFlight.clear();
    _nowMs = () => DateTime.now().millisecondsSinceEpoch;
  }

  static Future<Game> fetchGame(int gameId) {
    final cached = _cache[gameId];
    if (cached != null && !cached.isStale) return Future.value(cached.game);
    return _inFlight[gameId] ??= _doFetch(gameId);
  }

  /// Just [gameId]'s thumbnail URL, null if it has none. Asks the API for
  /// that field alone and skips the game cache, so filling in a long list of
  /// thumbnails stays light.
  static Future<String?> fetchThumbnail(int gameId) async {
    final json = await _getGame(gameId, fields: 'id,name,thumbnail');
    return json['thumbnail'] as String?;
  }

  /// Just [gameId]'s minimum playtime in minutes, null if BGG has none.
  static Future<int?> fetchMinPlaytime(int gameId) async {
    final json = await _getGame(gameId, fields: 'id,name,minplaytime');
    return switch (json['minplaytime']) {
      final int minutes when minutes > 0 => minutes,
      _ => null,
    };
  }

  static Future<Game> _doFetch(int gameId) async {
    try {
      // The expansion fields let the detail page tell an expansion from a
      // base game and link it back to the games it expands.
      final game = Game.fromJson(
        await _getGame(
          gameId,
          fields: '${Settings.fieldsToReturnFromApi.value},expansion,expands',
        ),
      );
      _cache[gameId] = _CachedGame(game, _nowMs());
      return game;
    } finally {
      _inFlight.remove(gameId);
    }
  }

  /// The API's JSON for [gameId], limited to the comma-separated [fields].
  static Future<Map<String, dynamic>> _getGame(
    int gameId, {
    required String fields,
  }) async {
    final url = Uri.parse('${AppCommon.boardGameGeekProxyUrl}/game/$gameId');
    final client = _testClient ?? http.Client();
    try {
      final response = await client.get(
        url,
        headers: {Settings.fieldsToReturnFromApi.header!: fields},
      );
      if (response.statusCode != 200) {
        throw Exception('Failed to load game $gameId');
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    } finally {
      if (_testClient == null) client.close();
    }
  }
}
