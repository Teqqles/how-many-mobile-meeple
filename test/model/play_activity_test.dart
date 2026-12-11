@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/play_activity.dart';
import 'package:how_many_mobile_meeple/play_log/play_date_format.dart';

GamePlay _play(DateTime? date, {int gameId = 1}) =>
    GamePlay(gameId: gameId, name: 'Game $gameId', thumbnail: null, date: date);

void main() {
  final now = DateTime(2026, 6, 15, 20, 30);

  group('PlayActivity.from', () {
    test('covers the 12 months up to today by default', () {
      final activity = PlayActivity.from(const [], now: now);

      expect(activity.start, DateTime(2025, 6, 16));
      expect(activity.end, DateTime(2026, 6, 15));
      expect(activity.daysPlayed, 0);
      expect(activity.busiestDay, isNull);
    });

    test('covers a whole calendar year when one is chosen', () {
      final activity = PlayActivity.from(const [], now: now, year: 2024);

      expect(activity.start, DateTime(2024));
      expect(activity.end, DateTime(2024, 12, 31));
    });

    test('buckets plays by local day, whatever the time', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 3, 2, 0, 5)),
        _play(DateTime(2026, 3, 2, 23, 55), gameId: 2),
        _play(DateTime(2026, 3, 3, 12)),
      ], now: now);

      expect(activity.daysPlayed, 2);
      expect(activity.totalPlays, 3);
      expect(activity.playsOn(DateTime(2026, 3, 2, 15)), hasLength(2));
      expect(activity.playsOn(DateTime(2026, 3, 4)), isEmpty);
    });

    test('leaves out plays outside the range but offers their years', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 3, 2)),
        _play(DateTime(2023, 1, 1)),
      ], now: now);

      expect(activity.daysPlayed, 1);
      expect(activity.years, [2026, 2023]);
    });

    test('counts undated plays apart', () {
      final activity = PlayActivity.from([
        _play(null),
        _play(null),
        _play(DateTime(2026, 3, 2)),
      ], now: now);

      expect(activity.undated, 2);
      expect(activity.totalPlays, 1);
    });

    test('finds the longest run of consecutive days', () {
      final activity = PlayActivity.from([
        for (final day in [1, 2, 3, 5, 6]) _play(DateTime(2026, 3, day)),
        _play(DateTime(2026, 3, 2), gameId: 2),
      ], now: now);

      expect(activity.longestStreak, 3);
    });

    test('runs a streak across a month end and a clock change', () {
      final activity = PlayActivity.from([
        for (final day in [29, 30, 31]) _play(DateTime(2026, 3, day)),
        _play(DateTime(2026, 4, 1)),
      ], now: now);

      expect(activity.longestStreak, 4);
    });

    test('the current streak runs back from today', () {
      final activity = PlayActivity.from([
        for (final day in [12, 13, 14, 15]) _play(DateTime(2026, 6, day)),
      ], now: now);

      expect(activity.currentStreak, 4);
    });

    test('the current streak survives a today with no play yet', () {
      final activity = PlayActivity.from([
        for (final day in [13, 14]) _play(DateTime(2026, 6, day)),
      ], now: now);

      expect(activity.currentStreak, 2);
    });

    test('the current streak is broken by a missed day', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 6, 13)),
      ], now: now);

      expect(activity.currentStreak, 0);
    });

    test('the current streak ignores the chosen range', () {
      final activity = PlayActivity.from(
        [_play(DateTime(2026, 6, 15))],
        now: now,
        year: 2024,
      );

      expect(activity.currentStreak, 1);
      expect(activity.daysPlayed, 0);
    });

    test('the busiest day is the most plays, the latest on a tie', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 3, 2)),
        _play(DateTime(2026, 3, 2)),
        _play(DateTime(2026, 4, 9)),
        _play(DateTime(2026, 4, 9)),
        _play(DateTime(2026, 5, 1)),
      ], now: now);

      expect(activity.busiestDay, (day: DateTime(2026, 4, 9), plays: 2));
    });

    test('totals plays by weekday, Monday first', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 6, 1)), // Monday
        _play(DateTime(2026, 6, 5)), // Friday
        _play(DateTime(2026, 6, 5)),
        _play(DateTime(2026, 6, 7)), // Sunday
      ], now: now);

      expect(activity.weekdayPlays, [1, 0, 0, 0, 2, 0, 1]);
    });
  });

  group('favouriteWeekday', () {
    test('is the weekday with the most plays', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 6, 6)), // Saturday
        _play(DateTime(2026, 6, 13)), // Saturday
        _play(DateTime(2026, 6, 10)), // Wednesday
      ], now: now);

      expect(
        PlayDateFormat.weekdayName(activity.favouriteWeekday + 1),
        'Saturday',
      );
    });

    test('is the earlier day on a tie', () {
      final activity = PlayActivity.from([
        _play(DateTime(2026, 6, 13)), // Saturday
        _play(DateTime(2026, 6, 10)), // Wednesday
      ], now: now);

      expect(
        PlayDateFormat.weekdayName(activity.favouriteWeekday + 1),
        'Wednesday',
      );
    });
  });
}
