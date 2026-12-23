@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_library.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_similar_games.dart';
import 'package:how_many_mobile_meeple/model/recommendation.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';

import '../helpers/sync_mock_client.dart';
import 'cafe_fixtures.dart';

/// Finds games 1 to 30 alike, closest first.
class _Fetcher implements RecommendationsFetcher {
  @override
  Future<List<Recommendation>> fetchRecommendations({
    required List<int> gameIds,
    required Map<String, String> headers,
    int limit = 10,
    List<int> excludeIds = const [],
  }) async => [
    for (var id = 1; id <= 30 && id <= limit; id++)
      Recommendation(gameId: id, name: 'Game $id', similarityScore: 1 / id),
  ];
}

void main() {
  late List<int> library;

  setUp(() {
    CafeLibrary.forgetAll();
    HttpRetryClient.setTestClient(
      SyncMockClient(
        (_) => http.Response(
          jsonEncode([
            for (final id in library) {'id': id, 'name': 'Game $id'},
          ]),
          200,
        ),
      ),
    );
  });
  tearDown(HttpRetryClient.resetTestClient);

  Future<String> similar(String cafeId) async => (await similarGamesAtCafe(
    cafeId,
    99,
    fetcher: _Fetcher(),
    directory: cafeDirectory(),
  )).map((game) => game.gameId).join(',');

  test('offers only games the cafe has, closest first', () async {
    library = [25, 4, 500, 12];
    expect(await similar('york-cafe'), '4,12,25');
  });

  test('stops at ten', () async {
    library = [for (var id = 1; id <= 30; id++) id];
    expect(await similar('york-cafe'), '1,2,3,4,5,6,7,8,9,10');
  });

  test('offers none for an unknown cafe', () async {
    library = [1];
    expect(await similar('nowhere'), '');
  });
}
