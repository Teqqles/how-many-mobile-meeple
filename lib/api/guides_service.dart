import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';

/// Fetches a game's rulebook and how-to-play links from `/game/:id/guides`.
/// Answers are kept until the app restarts: guides rarely change.
class GuidesService {
  static final Map<int, GameGuides> _cache = {};
  static http.Client? _testClient;

  static void setTestClient(http.Client client) => _testClient = client;

  static void resetTestClient() {
    _testClient = null;
    _cache.clear();
  }

  static Future<GameGuides> fetchGuides(int gameId) async {
    final cached = _cache[gameId];
    if (cached != null) return cached;

    final client = _testClient ?? http.Client();
    try {
      final response = await client.get(
        Uri.parse('${AppCommon.boardGameGeekProxyUrl}/game/$gameId/guides'),
      );
      if (response.statusCode != 200) {
        throw Exception('Failed to load guides for game $gameId');
      }
      return _cache[gameId] = GameGuides.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } finally {
      if (_testClient == null) client.close();
    }
  }
}
