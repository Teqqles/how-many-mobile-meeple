import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/app_choice_chip.dart';
import 'package:how_many_mobile_meeple/components/insights_charts.dart';
import 'package:how_many_mobile_meeple/components/lazy_game_thumbnail.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/play_activity.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/play_log/play_date_format.dart';

/// The play calendar: a heatmap of the days played over the last 12 months
/// or a chosen year, with the headline streaks, the busiest day and plays by
/// weekday. Tapping a day lists its plays.
class PlayCalendar extends StatefulWidget {
  final List<GamePlay> plays;
  final DateTime now;

  const PlayCalendar({super.key, required this.plays, required this.now});

  /// Shade for [plays] in a day: empty, then four steps of the primary
  /// colour, the last for four plays or more.
  ///
  /// Every step is mixed from the card's own background towards the primary
  /// colour, so more plays always sit further from the background, in light
  /// and dark themes alike; an empty day is the background just tinted
  /// enough to see.
  static Color shade(ThemeData theme, int plays) {
    final background =
        theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow;
    if (plays == 0) {
      return Color.lerp(background, theme.colorScheme.onSurface, 0.07)!;
    }
    final strength = switch (plays) {
      1 => 0.3,
      2 => 0.5,
      3 => 0.75,
      _ => 1.0,
    };
    return Color.lerp(background, theme.colorScheme.primary, strength)!;
  }

  @override
  State<PlayCalendar> createState() => _PlayCalendarState();
}

class _PlayCalendarState extends State<PlayCalendar> {
  /// The year shown; null for the last 12 months.
  int? _year;

  @override
  Widget build(BuildContext context) {
    final activity = PlayActivity.from(
      widget.plays,
      now: widget.now,
      year: _year,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _rangePicker(activity.years),
        const SizedBox(height: 12),
        PlayHeatmap(
          activity: activity,
          onDayTap: (day) => _showDay(context, activity, day),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            StatTile(label: 'Days Played', value: '${activity.daysPlayed}'),
            StatTile(
              label: 'Longest Streak',
              value: '${activity.longestStreak}',
            ),
            StatTile(
              label: 'Current Streak',
              value: '${activity.currentStreak}',
            ),
            if (activity.busiestDay case final busiest?)
              StatTile(
                label: 'Busiest Day\n${PlayDateFormat.absolute(busiest.day)}',
                value: '${busiest.plays}',
              ),
          ],
        ),
        if (activity.totalPlays > 0) ...[
          const SizedBox(height: 16),
          _weekdayBreakdown(context, activity),
        ],
        if (activity.undated > 0) ...[
          const SizedBox(height: 8),
          Text(
            '${activity.undated} '
            '${activity.undated == 1 ? 'play has' : 'plays have'} no date, '
            'so ${activity.undated == 1 ? 'isn\'t' : 'aren\'t'} shown.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _rangePicker(List<int> years) {
    Widget chip(String label, int? year) => AppChoiceChip(
      key: ValueKey('play-calendar-range-${year ?? 'recent'}'),
      label: label,
      selected: _year == year,
      onSelected: (_) => setState(() => _year = year),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('Last 12 months', null),
        for (final year in years) chip('$year', year),
      ],
    );
  }

  Widget _weekdayBreakdown(BuildContext context, PlayActivity activity) {
    final weekdayPlays = activity.weekdayPlays;
    final favourite = PlayDateFormat.weekdayName(activity.favouriteWeekday + 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'You\'re a $favourite gamer',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        HorizontalBarChart(
          data: [
            for (final (index, plays) in weekdayPlays.indexed)
              BarDatum(
                label: PlayDateFormat.weekdayName(index + 1).substring(0, 3),
                value: plays,
                highlighted: index == activity.favouriteWeekday,
              ),
          ],
        ),
      ],
    );
  }

  void _showDay(BuildContext context, PlayActivity activity, DateTime day) {
    final plays = activity.playsOn(day);
    if (plays.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          key: const ValueKey('play-calendar-day'),
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                PlayDateFormat.absolute(day),
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
            ),
            for (final play in plays)
              ListTile(
                leading: LazyGameThumbnail(
                  gameId: play.gameId,
                  thumbnail: play.thumbnail,
                ),
                title: Text(play.name),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(
                    r.Router.gameDetailPathFor(
                      name: play.name,
                      id: play.gameId,
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// The heatmap: a column per week, Monday at the top, each day shaded by its
/// plays on a single-hue ramp, with month labels above and a key below.
/// Scrolls sideways on narrow screens, starting at the latest week.
class PlayHeatmap extends StatelessWidget {
  static const double cell = 13;
  static const double gap = 3;
  static const double _labelWidth = 28;

  final PlayActivity activity;

  /// Called with a day that had plays when it's tapped; null when days
  /// aren't tappable.
  final ValueChanged<DateTime>? onDayTap;

  /// Shrinks the whole range to the width given, rather than scrolling
  /// to the latest weeks: for a still picture of a year.
  final bool fit;

  /// The days shown, within [activity]'s range; all of it by default.
  final DateTime? from;
  final DateTime? to;

  /// Shows the "Less ... More" key under the grid.
  final bool showKey;

  const PlayHeatmap({
    super.key,
    required this.activity,
    this.onDayTap,
    this.fit = false,
    this.from,
    this.to,
    this.showKey = true,
  });

  DateTime get _start => from ?? activity.start;
  DateTime get _end => to ?? activity.end;

  /// The Monday on or before [day].
  static DateTime _weekStart(DateTime day) =>
      DateTime(day.year, day.month, day.day - (day.weekday - 1));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final weeks = <DateTime>[];
    for (
      var week = _weekStart(_start);
      !week.isAfter(_end);
      week = DateTime(week.year, week.month, week.day + 7)
    ) {
      weeks.add(week);
    }

    final grid = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _monthLabels(weeks, labelStyle),
        Row(children: [for (final week in weeks) _weekColumn(theme, week)]),
      ],
    );
    final heatmap = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: fit ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: SizedBox(
                width: _labelWidth,
                child: Column(
                  children: [
                    for (final (index, label) in [
                      'Mon', '', 'Wed', '', 'Fri', '', '', //
                    ].indexed)
                      SizedBox(
                        key: ValueKey('play-calendar-weekday-$index'),
                        height: cell + gap,
                        child: Text(label, style: labelStyle),
                      ),
                  ],
                ),
              ),
            ),
            if (fit)
              grid
            else
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: true,
                  child: grid,
                ),
              ),
          ],
        ),
        if (showKey) ...[const SizedBox(height: 8), _key(theme, labelStyle)],
      ],
    );
    return fit
        ? FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.topLeft,
            child: heatmap,
          )
        : heatmap;
  }

  /// A month's short name over the first week starting in it. A first
  /// week that starts before the range shown is named for the range's first
  /// month, not the one its Monday falls in.
  Widget _monthLabels(List<DateTime> weeks, TextStyle? style) {
    final months = [
      for (final week in weeks) (week.isBefore(_start) ? _start : week).month,
    ];
    return SizedBox(
      height: 16,
      child: Row(
        children: [
          for (final (index, month) in months.indexed)
            SizedBox(
              width: cell + gap,
              child: index > 0 && months[index - 1] == month
                  ? null
                  : OverflowBox(
                      alignment: Alignment.centerLeft,
                      maxWidth: 40,
                      child: Text(
                        PlayDateFormat.monthName(month).substring(0, 3),
                        style: style,
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _weekColumn(ThemeData theme, DateTime weekStart) {
    return Padding(
      padding: const EdgeInsets.only(right: gap),
      child: Column(
        children: [
          for (var weekday = 0; weekday < 7; weekday++)
            _day(
              theme,
              DateTime(
                weekStart.year,
                weekStart.month,
                weekStart.day + weekday,
              ),
            ),
        ],
      ),
    );
  }

  Widget _day(ThemeData theme, DateTime day) {
    final inRange =
        !day.isBefore(_start) &&
        !day.isAfter(_end) &&
        !day.isBefore(activity.start) &&
        !day.isAfter(activity.end);
    final plays = inRange ? activity.playsOn(day).length : 0;
    final square = Container(
      width: cell,
      height: cell,
      margin: const EdgeInsets.only(bottom: gap),
      decoration: inRange
          ? BoxDecoration(
              color: PlayCalendar.shade(theme, plays),
              borderRadius: BorderRadius.circular(2),
            )
          : null,
    );
    if (!inRange) return square;
    final label =
        '${plays == 0 ? 'No' : plays} ${plays == 1 ? 'play' : 'plays'}, '
        '${PlayDateFormat.absolute(day)}';
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: plays > 0,
        child: GestureDetector(
          key: ValueKey(
            'play-calendar-day-${day.year}-${day.month}-${day.day}',
          ),
          onTap: plays > 0 && onDayTap != null ? () => onDayTap!(day) : null,
          child: square,
        ),
      ),
    );
  }

  /// "Less [shades] More", keying the ramp.
  Widget _key(ThemeData theme, TextStyle? style) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text('Less', style: style),
        const SizedBox(width: 4),
        for (var plays = 0; plays <= 4; plays++)
          Container(
            width: cell,
            height: cell,
            margin: const EdgeInsets.only(right: gap),
            decoration: BoxDecoration(
              color: PlayCalendar.shade(theme, plays),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 2),
        Text('More', style: style),
      ],
    );
  }
}
