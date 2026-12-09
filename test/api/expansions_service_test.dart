@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/expansions_service.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';

import '../helpers/sync_mock_client.dart';

Map<String, dynamic> _expansion(int id, String name) => {
  'id': id,
  'name': name,
  'stats': {'average': 7.0, 'averageweight': 2.0},
  'expansion': true,
  'expands': [68448],
};

void main() {
  tearDown(ExpansionsService.resetTestClient);

  group('ExpansionsService.fetchExpansions', () {
    test('reads the expansions endpoint for the game', () async {
      http.BaseRequest? seen;
      ExpansionsService.setTestClient(
        SyncMockClient((request) {
          seen = request;
          return http.Response(
            jsonEncode([
              _expansion(111661, '7 Wonders: Cities'),
              _expansion(92539, '7 Wonders: Leaders'),
            ]),
            200,
          );
        }),
      );

      final games = await ExpansionsService.fetchExpansions(68448);

      expect(seen!.url.path, '/game/68448/expansions');
      final whitelist = seen!.headers[Settings.fieldsToReturnFromApi.header]!
          .split(',');
      expect(whitelist, containsAll(['thumbnail', 'expansion', 'expands']));
      expect(games.map((g) => g.name), [
        '7 Wonders: Cities',
        '7 Wonders: Leaders',
      ]);
      expect(games.first.isExpansion, isTrue);
      expect(games.first.expands, [68448]);
    });

    test('returns an empty list for a game without expansions', () async {
      ExpansionsService.setTestClient(
        SyncMockClient((_) => http.Response('[]', 200)),
      );

      expect(await ExpansionsService.fetchExpansions(1), isEmpty);
    });

    test('throws on a non-200 response', () async {
      ExpansionsService.setTestClient(
        SyncMockClient((_) => http.Response('nope', 404)),
      );

      expect(() => ExpansionsService.fetchExpansions(9), throwsException);
    });

    test('caches per game', () async {
      var calls = 0;
      ExpansionsService.setTestClient(
        SyncMockClient((_) {
          calls++;
          return http.Response(jsonEncode([_expansion(1, 'A')]), 200);
        }),
      );

      await ExpansionsService.fetchExpansions(68448);
      await ExpansionsService.fetchExpansions(68448);
      expect(calls, 1);

      await ExpansionsService.fetchExpansions(822);
      expect(calls, 2);
    });
  });
}
