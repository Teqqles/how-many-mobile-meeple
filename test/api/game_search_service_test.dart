@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/game_search_service.dart';

import '../helpers/sync_mock_client.dart';

void main() {
  tearDown(GameSearchService.resetTestClient);

  test('searches for the encoded name, base games first', () async {
    http.BaseRequest? seen;
    GameSearchService.setTestClient(
      SyncMockClient((request) {
        seen = request;
        return http.Response(
          jsonEncode([
            {'id': 2, 'name': 'Catan: Seafarers', 'expansion': true},
            {'id': 1, 'name': 'Catan', 'expansion': false},
          ]),
          200,
        );
      }),
    );

    final games = await GameSearchService.search(' a/b catan ');

    expect(seen!.url.toString(), endsWith('/search/a%2Fb%20catan'));
    expect(games.map((g) => g.id), [1, 2]);
  });

  test('throws when the search fails', () {
    GameSearchService.setTestClient(
      SyncMockClient((_) => http.Response('', 503)),
    );
    expect(GameSearchService.search('catan'), throwsException);
  });
}
