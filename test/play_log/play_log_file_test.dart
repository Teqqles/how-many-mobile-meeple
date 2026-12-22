@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_file.dart';

void main() {
  group('PlayLogFiles.fileName', () {
    final date = DateTime(2026, 3, 7, 21, 15);

    test('names the user and the day', () {
      expect(
        PlayLogFiles.fileName(date, username: 'teqqles'),
        'howmanymeeple-plays-teqqles-2026-03-07.json',
      );
    });

    test('makes the username safe for a file name', () {
      expect(
        PlayLogFiles.fileName(date, username: 'Meeple Fan/42'),
        'howmanymeeple-plays-Meeple_Fan_42-2026-03-07.json',
      );
    });

    test('leaves the user out when there is none', () {
      expect(
        PlayLogFiles.fileName(date),
        'howmanymeeple-plays-2026-03-07.json',
      );
      expect(
        PlayLogFiles.fileName(date, username: ''),
        'howmanymeeple-plays-2026-03-07.json',
      );
    });
  });
}
