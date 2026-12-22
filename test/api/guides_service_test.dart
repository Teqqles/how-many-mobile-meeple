@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/guides_service.dart';

import '../helpers/sync_mock_client.dart';

void main() {
  tearDown(GuidesService.resetTestClient);

  final body = jsonEncode({
    'rulebook': {'url': 'https://example.com/r.pdf'},
    'how_to_play': null,
  });

  group('GuidesService.fetchGuides', () {
    test('reads the guides endpoint for the game', () async {
      http.BaseRequest? seen;
      GuidesService.setTestClient(
        SyncMockClient((request) {
          seen = request;
          return http.Response(body, 200);
        }),
      );

      final guides = await GuidesService.fetchGuides(266192);

      expect(seen!.url.path, '/game/266192/guides');
      expect(guides.rulebook!.url.path, '/r.pdf');
      expect(guides.howToPlay, isNull);
    });

    test('throws on a non-200 response, and asks again next time', () async {
      var calls = 0;
      GuidesService.setTestClient(
        SyncMockClient((_) {
          calls++;
          return calls == 1
              ? http.Response('nope', 404)
              : http.Response(body, 200);
        }),
      );

      await expectLater(GuidesService.fetchGuides(9), throwsException);
      expect((await GuidesService.fetchGuides(9)).isEmpty, isFalse);
    });

    test('caches per game', () async {
      var calls = 0;
      GuidesService.setTestClient(
        SyncMockClient((_) {
          calls++;
          return http.Response(body, 200);
        }),
      );

      await GuidesService.fetchGuides(1);
      await GuidesService.fetchGuides(1);
      expect(calls, 1);

      await GuidesService.fetchGuides(2);
      expect(calls, 2);
    });
  });
}
