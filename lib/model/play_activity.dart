import 'game_play.dart';

/// The busiest day in a [PlayActivity]: the day and how many plays it had.
typedef BusiestDay = ({DateTime day, int plays});

/// Plays by calendar day across a range - the last 12 months, or one year -
/// for the play calendar heatmap: which days had plays, the streaks of
/// consecutive days played, the busiest day, and plays by weekday.
///
/// Days are local calendar days (midnight, local time). Undated plays can't
/// be placed on a day; they are only counted, in [undated].
class PlayActivity {
  /// First and last day shown, inclusive.
  final DateTime start;
  final DateTime end;

  /// The plays on each day in range that had any.
  final Map<DateTime, List<GamePlay>> byDay;

  /// Longest run of consecutive days played within the range.
  final int longestStreak;

  /// Consecutive days played up to today, or up to yesterday while today has
  /// no play yet. Across all plays, whatever the range.
  final int currentStreak;

  /// Null when the range has no plays.
  final BusiestDay? busiestDay;

  /// Plays in range by weekday: index 0 is Monday, 6 is Sunday.
  final List<int> weekdayPlays;

  /// The [weekdayPlays] index with the most plays, the earliest on a tie.
  int get favouriteWeekday {
    var best = 0;
    for (var day = 1; day < weekdayPlays.length; day++) {
      if (weekdayPlays[day] > weekdayPlays[best]) best = day;
    }
    return best;
  }

  /// Plays recorded without a date.
  final int undated;

  /// Years with dated plays, newest first: the ranges on offer.
  final List<int> years;

  const PlayActivity._({
    required this.start,
    required this.end,
    required this.byDay,
    required this.longestStreak,
    required this.currentStreak,
    required this.busiestDay,
    required this.weekdayPlays,
    required this.undated,
    required this.years,
  });

  int get daysPlayed => byDay.length;

  int get totalPlays =>
      byDay.values.fold(0, (sum, plays) => sum + plays.length);

  /// The plays on [day], empty if none.
  List<GamePlay> playsOn(DateTime day) => byDay[dayOf(day)] ?? const [];

  /// Buckets [plays] by day over [year], or over the 12 months to [now] when
  /// [year] is null.
  factory PlayActivity.from(
    Iterable<GamePlay> plays, {
    required DateTime now,
    int? year,
  }) {
    final today = dayOf(now);
    final start = year == null
        ? DateTime(today.year - 1, today.month, today.day + 1)
        : DateTime(year);
    final end = year == null ? today : DateTime(year, 12, 31);

    final allDays = <DateTime>{};
    final years = <int>{};
    final byDay = <DateTime, List<GamePlay>>{};
    var undated = 0;
    for (final play in plays) {
      final date = play.date;
      if (date == null) {
        undated++;
        continue;
      }
      final day = dayOf(date);
      allDays.add(day);
      years.add(day.year);
      if (!day.isBefore(start) && !day.isAfter(end)) {
        (byDay[day] ??= []).add(play);
      }
    }

    final weekdayPlays = List.filled(7, 0);
    BusiestDay? busiest;
    for (final MapEntry(key: day, value: dayPlays) in byDay.entries) {
      weekdayPlays[day.weekday - 1] += dayPlays.length;
      if (busiest == null ||
          dayPlays.length > busiest.plays ||
          (dayPlays.length == busiest.plays && day.isAfter(busiest.day))) {
        busiest = (day: day, plays: dayPlays.length);
      }
    }

    return PlayActivity._(
      start: start,
      end: end,
      byDay: byDay,
      longestStreak: _longestRun(byDay.keys),
      currentStreak: _runEndingAt(allDays, today),
      busiestDay: busiest,
      weekdayPlays: weekdayPlays,
      undated: undated,
      years: _newestFirst(years),
    );
  }

  /// Years with dated [plays], newest first.
  static List<int> yearsOf(Iterable<GamePlay> plays) => _newestFirst({
    for (final play in plays)
      if (play.date case final date?) date.year,
  });

  static List<int> _newestFirst(Set<int> years) =>
      years.toList()..sort((a, b) => b.compareTo(a));

  /// Midnight, local time, on [date]'s day.
  static DateTime dayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// The day after [day]. Built from the calendar date, not by adding 24
  /// hours, so clock changes don't skip or repeat a day.
  static DateTime nextDay(DateTime day) =>
      DateTime(day.year, day.month, day.day + 1);

  static DateTime _previousDay(DateTime day) =>
      DateTime(day.year, day.month, day.day - 1);

  static int _longestRun(Iterable<DateTime> days) {
    final sorted = days.toList()..sort();
    var longest = 0;
    var run = 0;
    DateTime? previous;
    for (final day in sorted) {
      run = previous != null && nextDay(previous) == day ? run + 1 : 1;
      if (run > longest) longest = run;
      previous = day;
    }
    return longest;
  }

  static int _runEndingAt(Set<DateTime> days, DateTime today) {
    var day = days.contains(today) ? today : _previousDay(today);
    var run = 0;
    while (days.contains(day)) {
      run++;
      day = _previousDay(day);
    }
    return run;
  }
}
