@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/play_log/play_grid.dart';

GamePlay _play(int id, DateTime? date, {String? thumbnail}) =>
    GamePlay(gameId: id, name: 'Game $id', thumbnail: thumbnail, date: date);

void main() {
  group('PlayGrid.from', () {
    test('is empty without plays', () {
      expect(PlayGrid.from(const []).isEmpty, isTrue);
    });

    test('groups by year then month, newest first', () {
      final grid = PlayGrid.from([
        _play(1, DateTime(2025, 11, 3)),
        _play(1, DateTime(2026, 1, 9)),
        _play(1, DateTime(2026, 3, 2)),
        _play(1, DateTime(2025, 12, 24)),
      ]);

      expect(grid.years.map((y) => y.year), [2026, 2025]);
      expect(grid.years[0].months.map((m) => m.month), [3, 1]);
      expect(grid.years[1].months.map((m) => m.month), [12, 11]);
    });

    test('gives a game one tile per month, counting its plays', () {
      final grid = PlayGrid.from([
        _play(1, DateTime(2026, 3, 2)),
        _play(1, DateTime(2026, 3, 20)),
        _play(2, DateTime(2026, 3, 5)),
        _play(1, DateTime(2026, 2, 1)),
      ]);

      final march = grid.years.single.months.first;
      expect(march.tiles.map((t) => (t.gameId, t.plays)), [(1, 2), (2, 1)]);
      final february = grid.years.single.months.last;
      expect(february.tiles.single.plays, 1);
    });

    test('orders tiles by plays, then by latest play', () {
      final grid = PlayGrid.from([
        _play(1, DateTime(2026, 3, 1)),
        _play(2, DateTime(2026, 3, 10)),
        _play(3, DateTime(2026, 3, 2)),
        _play(3, DateTime(2026, 3, 3)),
      ]);

      expect(grid.years.single.months.single.tiles.map((t) => t.gameId), [
        3,
        2,
        1,
      ]);
    });

    test('lists a tile\'s dates newest first', () {
      final grid = PlayGrid.from([
        _play(1, DateTime(2026, 3, 2)),
        _play(1, DateTime(2026, 3, 20)),
      ]);

      expect(grid.years.single.months.single.tiles.single.dates, [
        DateTime(2026, 3, 20),
        DateTime(2026, 3, 2),
      ]);
    });

    test('keeps undated plays apart, a tile per game', () {
      final grid = PlayGrid.from([
        _play(1, null),
        _play(1, null),
        _play(2, null),
        _play(2, DateTime(2026, 3, 2)),
      ]);

      expect(grid.undated.map((t) => (t.gameId, t.plays)), [(1, 2), (2, 1)]);
      expect(grid.undated.first.dates, isEmpty);
      expect(grid.years.single.months.single.tiles.single.gameId, 2);
    });

    test('takes the thumbnail any of the tile\'s plays has', () {
      final grid = PlayGrid.from([
        _play(1, DateTime(2026, 3, 2)),
        _play(1, DateTime(2026, 3, 1), thumbnail: 'thumb.jpg'),
      ]);

      expect(
        grid.years.single.months.single.tiles.single.thumbnail,
        'thumb.jpg',
      );
    });
  });
}
