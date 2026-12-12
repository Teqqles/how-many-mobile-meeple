import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';

/// Searches BGG for games by name through `/search/:query`.
///
/// Every call is a live BGG search, so run it when someone asks for it, not
/// as they type.
class GameSearchService {
  /// The API finds nothing for anything shorter.
  static const int minQueryLength = 3;

  static http.Client? _testClient;

  static void setTestClient(http.Client client) => _testClient = client;
  static void resetTestClient() => _testClient = null;

  /// Games matching [query], base games before expansions.
  static Future<List<Game>> search(String query) async {
    final url = Uri.parse(
      '${AppCommon.boardGameGeekProxyUrl}/search/'
      '${Uri.encodeComponent(query.trim())}',
    );
    final client = _testClient ?? http.Client();
    try {
      final response = await client.get(
        url,
        headers: {
          Settings.fieldsToReturnFromApi.header!: 'id,name,thumbnail,expansion',
        },
      );
      if (response.statusCode != 200) {
        throw Exception('Game search failed (${response.statusCode})');
      }
      final games = [
        for (final json in jsonDecode(response.body) as List<dynamic>)
          Game.fromJson(json as Map<String, dynamic>),
      ];
      return [
        ...games.where((game) => !game.isExpansion),
        ...games.where((game) => game.isExpansion),
      ];
    } finally {
      if (_testClient == null) client.close();
    }
  }
}
