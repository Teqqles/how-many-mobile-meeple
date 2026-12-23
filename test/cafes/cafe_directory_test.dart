@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/cafes/cafe_directory.dart';

import '../helpers/sync_mock_client.dart';
import 'cafe_fixtures.dart';

void main() {
  test('fetches the list once for many asks', () async {
    var requests = 0;
    final directory = CafeDirectory(
      client: SyncMockClient((_) {
        requests++;
        return cafeListResponse();
      }),
    );

    expect(await directory.cafes(), hasLength(2));
    expect((await directory.find('leeds-cafe'))?.name, 'Café Leeds');
    expect(await directory.find('nowhere'), isNull);
    expect(requests, 1);
  });

  for (final (problem, bad) in [
    ('an error', http.Response('', 500)),
    ('a page instead of the list', http.Response('<!DOCTYPE html>', 200)),
  ]) {
    test('tries again after $problem', () async {
      final answers = [bad, cafeListResponse()];
      final directory = CafeDirectory(
        client: SyncMockClient((_) => answers.removeAt(0)),
      );

      await expectLater(directory.cafes(), throwsException);
      expect(await directory.cafes(), hasLength(2));
    });
  }
}
