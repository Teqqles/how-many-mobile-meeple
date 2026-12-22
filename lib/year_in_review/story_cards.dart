import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:confetti/confetti.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/collection_insights/play_calendar.dart';
import 'package:how_many_mobile_meeple/components/lazy_game_thumbnail.dart';
import 'package:how_many_mobile_meeple/play_log/play_date_format.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';

import 'story_card.dart';
import 'year_in_review.dart';

/// The cards a Year in Review can show, in order.
enum StoryCardKind {
  intro(265),
  months(200),
  top(25),
  newGames(160),
  calendar(330),
  hIndex(45),
  time(215),
  table(290),
  newOnShelf(185),
  shelf(120),
  outro(250);

  const StoryCardKind(this._hueDegrees);

  final double _hueDegrees;

  /// The card's own colour, so flicking through feels like moving on.
  Color get hue => HSLColor.fromAHSL(1, _hueDegrees, 0.6, 0.5).toColor();
}

/// The cards [review] has enough data for, in story order. Without plays,
/// a collection that grew still opens on its new shelf; empty without either.
List<StoryCardKind> storyCardsFor(YearInReview review) {
  if (!review.hasPlays) {
    return review.newOnShelf.isEmpty
        ? const []
        : const [StoryCardKind.intro, StoryCardKind.newOnShelf];
  }
  return [
    StoryCardKind.intro,
    StoryCardKind.months,
    if (review.distinctGames >= 2) StoryCardKind.top,
    if (review.newGames.isNotEmpty) StoryCardKind.newGames,
    if (review.activity.daysPlayed >= 2) StoryCardKind.calendar,
    if (review.hIndex >= 2) StoryCardKind.hIndex,
    if (review.totalMinutes >= 60) StoryCardKind.time,
    if (review.tablemates.isNotEmpty) StoryCardKind.table,
    if (review.newOnShelf.length > 4) StoryCardKind.newOnShelf,
    if (review.shelfFirstPlays.isNotEmpty) StoryCardKind.shelf,
    StoryCardKind.outro,
  ];
}

/// The card for [kind], animating in while [active].
Widget buildStoryCard(StoryCardKind kind, YearInReview review, bool active) {
  return switch (kind) {
    StoryCardKind.intro => _IntroCard(review, active),
    StoryCardKind.months => _MonthsCard(review, active),
    StoryCardKind.top => _TopCard(review, active),
    StoryCardKind.newGames => _NewGamesCard(review, active),
    StoryCardKind.calendar => _CalendarCard(review, active),
    StoryCardKind.hIndex => _HIndexCard(review, active),
    StoryCardKind.time => _TimeCard(review, active),
    StoryCardKind.table => _TableCard(review, active),
    StoryCardKind.newOnShelf => _NewOnShelfCard(review, active),
    StoryCardKind.shelf => _ShelfCard(review, active),
    StoryCardKind.outro => _OutroCard(review, active),
  };
}

/// How many of [count] tiles to show in [room] slots: all when they fit,
/// else one fewer, leaving the last slot to count the rest.
int _shownIn(int room, int count) =>
    count > room ? math.max(0, room - 1) : count;

/// "teqqles's", or "james'" for a name ending in s.
String _possessive(String name) => name.endsWith('s') ? "$name'" : "$name's";

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// A rounded, shadowed game thumbnail for a card.
class _Thumb extends StatelessWidget {
  final GameTally game;
  final double size;

  const _Thumb(this.game, {required this.size});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: LazyGameThumbnail(
        gameId: game.gameId,
        thumbnail: game.thumbnail,
        size: size,
      ),
    );
  }
}

/// Bursts confetti from the top of its card each time the card opens.
/// None when the platform asks for reduced motion; a smaller burst, and no
/// [extra] ones, in the light effects.
class _Confetti extends StatefulWidget {
  final bool active;

  /// A flourish beyond the card's main burst, left out in the light effects.
  final bool extra;
  final Alignment alignment;

  /// Radians; null bursts every way.
  final double? direction;
  final List<Color>? colors;
  final int particles;

  const _Confetti({
    required this.active,
    this.alignment = Alignment.topCenter,
    this.direction,
    this.colors,
    this.particles = 24,
    this.extra = false,
  });

  /// Pieces in a light burst.
  static const _liteParticles = 10;

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> {
  final _controller = ConfettiController(
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _controller.play();
  }

  @override
  void didUpdateWidget(_Confetti oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _controller.play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lite = VisualEffectsScope.liteOf(context);
    if (MediaQuery.disableAnimationsOf(context) || (lite && widget.extra)) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: widget.alignment,
      child: ConfettiWidget(
        confettiController: _controller,
        blastDirectionality: widget.direction == null
            ? BlastDirectionality.explosive
            : BlastDirectionality.directional,
        blastDirection: widget.direction ?? math.pi,
        emissionFrequency: widget.direction == null ? 0.02 : 0.08,
        maxBlastForce: widget.direction == null ? 20 : 45,
        minBlastForce: widget.direction == null ? 5 : 25,
        colors: widget.colors,
        numberOfParticles: lite
            ? math.min(widget.particles, _Confetti._liteParticles)
            : widget.particles,
        gravity: 0.25,
        shouldLoop: false,
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _IntroCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    // Without plays, the year's additions to the collection fill the story.
    final pictured = review.hasPlays ? review.games : review.newOnShelf;
    final collage = [
      for (var i = 0; i < 24 && pictured.isNotEmpty; i++)
        pictured[i % pictured.length],
    ];
    return StoryCard(
      hue: StoryCardKind.intro.hue,
      celebrate: false,
      active: active,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Opacity(
            opacity: 0.35,
            child: Transform.rotate(
              angle: -0.12,
              child: OverflowBox(
                maxWidth: 520,
                maxHeight: 900,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (i, game) in collage.indexed)
                      _Thumb(
                        game,
                        size: 80,
                      ).pop(active, delay: Duration(milliseconds: 40 * i)),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(switch (review.player) {
                final player? => _possessive(player),
                null => 'Your',
              }, style: storyBody(context)).reveal(active),
              Text(
                '${review.year}',
                style: storyFigure(context, size: 96),
              ).pop(active, delay: 200.ms),
              Text(
                'in board games',
                style: storyBody(context),
              ).reveal(active, delay: 400.ms),
              const SizedBox(height: 32),
              Text(
                review.hasPlays
                    ? '${_plural(review.totalPlays, 'play')} · '
                          '${_plural(review.distinctGames, 'game')}'
                    : '${_plural(review.newOnShelf.length, 'game')} added to '
                          'your collection of ${review.collection.length}',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: storyInk, fontWeight: FontWeight.bold),
              ).reveal(active, delay: 700.ms),
            ],
          ),
          _Confetti(active: active),
        ],
      ),
    );
  }
}

class _MonthsCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _MonthsCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final busiest = review.busiestMonth!;
    final top = review.monthPlays.reduce(math.max).toDouble();
    return StoryCard(
      hue: StoryCardKind.months.hue,
      active: active,
      title: 'Month by month',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: BarChart(
              BarChartData(
                maxY: top * 1.15,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(enabled: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  topTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          PlayDateFormat.monthName(value.toInt() + 1)[0],
                          style: TextStyle(color: storyInkSoft),
                        ),
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (final (i, plays) in review.monthPlays.indexed)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: active ? plays.toDouble() : 0,
                          width: 14,
                          color: i == busiest - 1
                              ? Colors.amberAccent
                              : storyInk.withAlpha(170),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
            ),
          ),
          const SizedBox(height: 24),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: PlayDateFormat.monthName(busiest),
                  style: const TextStyle(
                    color: Colors.amberAccent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                TextSpan(
                  text:
                      ' was your busiest month, with '
                      '${_plural(review.monthPlays[busiest - 1], 'play')}.',
                ),
              ],
            ),
            style: storyBody(context),
          ).reveal(active, delay: 700.ms),
        ],
      ),
    );
  }
}

class _TopCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _TopCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final top = review.topGames;
    // Podium order: second, first, third.
    final podium = [
      for (final place in [1, 0, 2])
        if (place < top.length) (place: place, game: top[place]),
    ];
    return StoryCard(
      hue: StoryCardKind.top.hue,
      active: active,
      title: 'Your top ${top.length}',
      child: Column(
        children: [
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (:place, :game) in podium)
                Expanded(
                  child: _PodiumStep(game: game, place: place, active: active),
                ),
            ],
          ),
          const SizedBox(height: 24),
          for (final (i, game) in top.skip(3).indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Text('${i + 4}', style: storyBody(context)),
                  const SizedBox(width: 12),
                  _Thumb(game, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      game.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(_plural(game.plays, 'play'), style: storyBody(context)),
                ],
              ).reveal(active, delay: Duration(milliseconds: 900 + 150 * i)),
            ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _PodiumStep extends StatelessWidget {
  final GameTally game;
  final int place;
  final bool active;

  const _PodiumStep({
    required this.game,
    required this.place,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final size = place == 0 ? 104.0 : 76.0;
    final height = const [120.0, 84.0, 60.0][place];
    final delay = Duration(milliseconds: const [600, 300, 0][place]);
    return Column(
      children: [
        _Thumb(game, size: size).pop(active, delay: delay + 200.ms),
        const SizedBox(height: 8),
        Text(
          game.name,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ).reveal(active, delay: delay + 300.ms),
        Text(
          _plural(game.plays, 'play'),
          style: TextStyle(color: storyInkSoft),
        ).reveal(active, delay: delay + 300.ms),
        const SizedBox(height: 8),
        Container(
          height: height,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
            color: storyInk.withAlpha(place == 0 ? 70 : 40),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
          child: Text(
            '${place + 1}',
            style: storyFigure(context, size: place == 0 ? 40 : 28),
          ),
        ).reveal(active, delay: delay),
      ],
    );
  }
}

/// A big counted-up figure over a line of explanation, then a wall of
/// [games] that pop in one by one.
class _FigureAndGames extends StatelessWidget {
  static const double _tile = 64;
  static const double _gap = 10;

  final int figure;
  final String caption;
  final List<GameTally> games;
  final bool active;

  /// Games to pick out: ringed, with their play count, ahead of the rest,
  /// which are dimmed. Null treats every game alike.
  final bool Function(GameTally game)? highlight;

  const _FigureAndGames({
    required this.figure,
    required this.caption,
    required this.games,
    required this.active,
    this.highlight,
  });

  /// [games], the highlighted ones first, each group in its own order.
  List<GameTally> get _ordered {
    final picked = highlight;
    if (picked == null) return games;
    return [...games.where(picked), ...games.where((g) => !picked(g))];
  }

  Widget _tileFor(GameTally game) {
    final thumb = _Thumb(game, size: _tile);
    final picked = highlight;
    if (picked == null) return thumb;
    if (!picked(game)) return Opacity(opacity: 0.4, child: thumb);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        thumb,
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.amberAccent, width: 2.5),
            ),
          ),
        ),
        Positioned(
          right: -6,
          bottom: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.amberAccent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${game.plays}×',
              style: const TextStyle(
                color: Colors.black87,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final games = _ordered;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CountUp(value: figure, active: active, style: storyFigure(context)),
        Text(caption, style: storyBody(context)).reveal(active, delay: 300.ms),
        const SizedBox(height: 24),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              // As many as fill the space; the last tile counts the rest.
              final columns = ((box.maxWidth + _gap) / (_tile + _gap)).floor();
              final rows = ((box.maxHeight + _gap) / (_tile + _gap)).floor();
              final shown = _shownIn(columns * rows, games.length);
              return Wrap(
                spacing: _gap,
                runSpacing: _gap,
                children: [
                  for (final (i, game) in games.take(shown).indexed)
                    Tooltip(
                      message: game.name,
                      child: _tileFor(game).pop(
                        active,
                        delay: Duration(
                          milliseconds: 400 + 25 * math.min(i, 40),
                        ),
                      ),
                    ),
                  if (games.length > shown)
                    SizedBox.square(
                      dimension: _tile,
                      child: Center(
                        child: Text(
                          '+${games.length - shown}',
                          style: storyBody(context),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _NewGamesCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _NewGamesCard(this.review, this.active);

  @override
  Widget build(BuildContext context) => StoryCard(
    hue: StoryCardKind.newGames.hue,
    active: active,
    title: 'New to you',
    child: _FigureAndGames(
      figure: review.newGames.length,
      caption: review.newGames.length == 1
          ? 'game you played for the very first time.'
          : 'games you played for the very first time.',
      games: review.newGames,
      active: active,
    ),
  );
}

class _NewOnShelfCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _NewOnShelfCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    if (!review.hasPlays) return _NewOnCollectionCard(review, active);
    final added = review.newOnShelf;
    final played = added.where((game) => game.plays > 0).length;
    return StoryCard(
      hue: StoryCardKind.newOnShelf.hue,
      active: active,
      title: 'New on your shelf',
      child: _FigureAndGames(
        figure: added.length,
        caption:
            'games and expansions joined your collection'
            '${played > 0 ? ', and $played of them hit the table' : ''}.',
        games: added,
        active: active,
        highlight: (game) => game.plays > 0,
      ),
    );
  }
}

/// "New on your shelf" for a year without plays: the year's additions up
/// front, picked out, and the rest of the collection behind them.
class _NewOnCollectionCard extends StatelessWidget {
  /// Up to this many additions get a large tile and their name; more join
  /// the wall, ringed.
  static const _heroCount = 3;
  static const double _heroTile = 104;
  static const double _tile = 52;
  static const double _gap = 8;

  final YearInReview review;
  final bool active;

  const _NewOnCollectionCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final added = review.newOnShelf;
    final addedIds = {for (final game in added) game.gameId};
    final heroes = added.length <= _heroCount ? added : const <GameTally>[];
    final wall = [
      if (heroes.isEmpty) ...added,
      ...review.collection.where((game) => !addedIds.contains(game.gameId)),
    ];
    return StoryCard(
      hue: StoryCardKind.newOnShelf.hue,
      active: active,
      title: 'New on your shelf',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CountUp(
            value: added.length,
            active: active,
            style: storyFigure(context),
          ),
          Text(
            '${added.length == 1 ? 'game' : 'games'} joined a collection of '
            '${review.collection.length}.',
            style: storyBody(context),
          ).reveal(active, delay: 300.ms),
          const SizedBox(height: 20),
          if (heroes.isNotEmpty) ...[
            LayoutBuilder(
              builder: (context, box) {
                // Full size where there's room, shrunk to fit on a narrow card.
                const gap = 12.0;
                final tile = math.min(
                  _heroTile,
                  (box.maxWidth - gap * (heroes.length - 1)) / heroes.length,
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (i, game) in heroes.indexed)
                      Padding(
                        padding: EdgeInsets.only(left: i == 0 ? 0 : gap),
                        child:
                            SizedBox(
                              width: tile,
                              child: Column(
                                children: [
                                  _ringed(_Thumb(game, size: tile), radius: 8),
                                  const SizedBox(height: 6),
                                  Text(
                                    game.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: storyBody(context)
                                        ?.copyWith(fontSize: 13, height: 1.2),
                                  ),
                                ],
                              ),
                            ).pop(
                              active,
                              delay: Duration(milliseconds: 400 + 150 * i),
                            ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
          ],
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final columns = ((box.maxWidth + _gap) / (_tile + _gap))
                    .floor();
                final rows = ((box.maxHeight + _gap) / (_tile + _gap)).floor();
                final shown = _shownIn(columns * rows, wall.length);
                return Wrap(
                  spacing: _gap,
                  runSpacing: _gap,
                  children: [
                    for (final (i, game) in wall.take(shown).indexed)
                      Tooltip(
                        message: game.name,
                        child:
                            (addedIds.contains(game.gameId)
                                    ? _ringed(_Thumb(game, size: _tile))
                                    : Opacity(
                                        opacity: 0.4,
                                        child: _Thumb(game, size: _tile),
                                      ))
                                .pop(
                                  active,
                                  delay: Duration(
                                    milliseconds: 700 + 20 * math.min(i, 40),
                                  ),
                                ),
                      ),
                    if (wall.length > shown)
                      SizedBox.square(
                        dimension: _tile,
                        child: Center(
                          child: Text(
                            '+${wall.length - shown}',
                            style: storyBody(context),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// [thumb] with the gold ring that picks a game out on a card.
Widget _ringed(Widget thumb, {double radius = 6}) => Stack(
  children: [
    thumb,
    Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Colors.amberAccent, width: 2.5),
        ),
      ),
    ),
  ],
);

class _ShelfCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _ShelfCard(this.review, this.active);

  @override
  Widget build(BuildContext context) => StoryCard(
    hue: StoryCardKind.shelf.hue,
    active: active,
    title: 'Off the shelf at last',
    child: _FigureAndGames(
      figure: review.shelfFirstPlays.length,
      caption: review.shelfFirstPlays.length == 1
          ? 'game from your collection got its first play.'
          : 'games from your collection got their first play.',
      games: review.shelfFirstPlays,
      active: active,
    ),
  );
}

class _CalendarCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _CalendarCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final activity = review.activity;
    final busiest = activity.busiestDay!;
    // The heatmap shades from its card's colour, so give it this card's.
    final heatmapTheme = Theme.of(context).copyWith(
      colorScheme: Theme.of(context).colorScheme.copyWith(
        primary: Colors.amberAccent,
        onSurface: storyInk,
        onSurfaceVariant: storyInkSoft,
      ),
      cardTheme: const CardThemeData(color: Color(0x33000000)),
    );
    return StoryCard(
      hue: StoryCardKind.calendar.hue,
      active: active,
      title: 'Days at the table',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A year is twice as wide as tall: in two halves it fills a
          // tall card at twice the size. One FittedBox scales both alike.
          Theme(
            data: heatmapTheme,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PlayHeatmap(
                    activity: activity,
                    fit: true,
                    to: DateTime(review.year, 6, 30),
                    showKey: false,
                  ),
                  const SizedBox(height: 8),
                  PlayHeatmap(
                    activity: activity,
                    fit: true,
                    from: DateTime(review.year, 7, 1),
                  ),
                ],
              ),
            ),
          ).reveal(active),
          const Spacer(),
          for (final (i, (figure, caption)) in [
            (activity.daysPlayed, 'days with a game on the table'),
            (activity.longestStreak, 'days in a row, your longest streak'),
            (
              activity.weekdayPlays[activity.favouriteWeekday],
              'plays on ${PlayDateFormat.weekdayName(activity.favouriteWeekday + 1)}s'
                  ', your favourite day',
            ),
            (busiest.plays, 'plays on ${PlayDateFormat.absolute(busiest.day)}'),
          ].indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width: 88,
                    child: CountUp(
                      value: figure,
                      active: active,
                      style: storyFigure(context, size: 40),
                    ),
                  ),
                  Expanded(child: Text(caption, style: storyBody(context))),
                ],
              ).reveal(active, delay: Duration(milliseconds: 400 + 200 * i)),
            ),
        ],
      ),
    );
  }
}

class _HIndexCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _HIndexCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final h = review.hIndex;
    final games = review.hIndexGames;
    final most = games.first.plays;
    return StoryCard(
      hue: StoryCardKind.hIndex.hue,
      active: active,
      title: 'Your h-index',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CountUp(value: h, active: active, style: storyFigure(context)),
          Text(
            '$h games you played $h times or more.',
            style: storyBody(context),
          ).reveal(active, delay: 300.ms),
          const SizedBox(height: 24),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth / games.length;
                final thumb = math.min(48.0, width - 4);
                final maxBar = constraints.maxHeight - thumb - 24;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (i, game) in games.indexed)
                      SizedBox(
                        width: width,
                        child:
                            Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Tooltip(
                                  message: game.name,
                                  child: _Thumb(game, size: thumb),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: thumb,
                                  height: math.max(
                                    20,
                                    maxBar * game.plays / most,
                                  ),
                                  alignment: Alignment.topCenter,
                                  decoration: BoxDecoration(
                                    color: storyInk.withAlpha(60),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                  child: Text(
                                    '${game.plays}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ).reveal(
                              active,
                              delay: Duration(milliseconds: 400 + 80 * i),
                            ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (review.hIndexTies case final ties when ties.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              ties.length == 1
                  ? '1 more game played $h times - one more play would '
                        'have done it.'
                  : '${ties.length} more games played $h times - one more '
                        'play of each would have done it.',
              style: storyBody(context),
            ).reveal(active, delay: 900.ms),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: LayoutBuilder(
                builder: (context, box) {
                  final shown = _shownIn((box.maxWidth + 6) ~/ 46, ties.length);
                  return Row(
                    children: [
                      for (final game in ties.take(shown))
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Tooltip(
                            message: game.name,
                            child: _Thumb(game, size: 40),
                          ),
                        ),
                      if (ties.length > shown)
                        Text(
                          '+${ties.length - shown}',
                          style: storyBody(context),
                        ),
                    ],
                  ).reveal(active, delay: 1000.ms);
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TimeCard extends StatelessWidget {
  /// A long game of Twilight Imperium, for scale.
  static const int _epicMinutes = 480;
  static const int _filmMinutes = 120;

  final YearInReview review;
  final bool active;

  const _TimeCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final minutes = review.totalMinutes;
    final comparison = minutes >= _epicMinutes
        ? 'That\'s ${_plural(minutes ~/ _epicMinutes, 'game')} of '
              'Twilight Imperium, back to back.'
        : 'That\'s ${_plural(math.max(1, minutes ~/ _filmMinutes), 'film')} '
              'you didn\'t need to watch.';
    return StoryCard(
      hue: StoryCardKind.time.hue,
      active: active,
      title: 'Time at the table',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.hourglass_bottom,
            size: 64,
            color: Colors.amberAccent,
          ).pop(active),
          const SizedBox(height: 16),
          if (review.estimated)
            Text('around', style: storyBody(context)).reveal(active),
          CountUp(
            value: (minutes / 60).round(),
            active: active,
            style: storyFigure(context, size: 96),
          ),
          Text('hours of play', style: storyBody(context)),
          const SizedBox(height: 32),
          Text(
            comparison,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: storyInk, fontWeight: FontWeight.bold),
          ).reveal(active, delay: 900.ms),
          const SizedBox(height: 8),
          Text(
            review.estimated
                ? "Plays logged without a length count as the game's "
                      'shortest listed playtime.'
                : 'Counting the plays that recorded how long they took.',
            style: storyBody(context),
          ).reveal(active, delay: 1100.ms),
        ],
      ),
    );
  }
}

class _TableCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _TableCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final mates = review.tablemates;
    final most = mates.first.plays;
    return StoryCard(
      hue: StoryCardKind.table.hue,
      active: active,
      title: 'Your table',
      child: Center(
        child: Wrap(
          spacing: 20,
          runSpacing: 20,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (i, mate) in mates.indexed)
              _Tablemate(
                mate: mate,
                size: 56 + 64 * mate.plays / most,
              ).pop(active, delay: Duration(milliseconds: 150 * i)),
          ],
        ),
      ),
    );
  }
}

class _Tablemate extends StatelessWidget {
  final Tablemate mate;
  final double size;

  const _Tablemate({required this.mate, required this.size});

  @override
  Widget build(BuildContext context) {
    final initials = mate.name
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: storyInk.withAlpha(50),
            border: Border.all(color: storyInk, width: 2),
          ),
          child: Text(
            initials,
            style: TextStyle(fontSize: size / 2.6, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Text(mate.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text(
          _plural(mate.plays, 'play'),
          style: TextStyle(color: storyInkSoft),
        ),
      ],
    );
  }
}

const _gold = [Color(0xFFFFF59D), Color(0xFFFFC107), Color(0xFFFF8F00)];

/// The closing card - the one people share: a character for the year, the
/// year in shimmering gold, the most played game as the hero over its own
/// blurred art, the headline numbers on frosted tiles, and gold confetti.
class _OutroCard extends StatelessWidget {
  final YearInReview review;
  final bool active;

  const _OutroCard(this.review, this.active);

  @override
  Widget build(BuildContext context) {
    final top = review.games.first;
    final persona = review.persona;
    final still = MediaQuery.disableAnimationsOf(context);
    // Endless loops repaint every frame: the light effects play them once.
    final lite = VisualEffectsScope.liteOf(context);
    // The h-index and hours tiles follow their cards' own rules.
    final cards = storyCardsFor(review);
    // Tile labels stay short to fit; a mark before the figure says the
    // rest: + for growth, ~ for an estimate.
    final stats = <(int, String, {String mark})>[
      (review.totalPlays, 'plays', mark: ''),
      (review.distinctGames, 'games', mark: ''),
      if (review.newGames.isNotEmpty)
        (review.newGames.length, 'new to you', mark: ''),
      // Growth only: the collection as loaded can't show what left it.
      if (review.newOnShelf.isNotEmpty)
        (review.newOnShelf.length, 'new games', mark: '+'),
      if (cards.contains(StoryCardKind.hIndex))
        (review.hIndex, 'h-index', mark: ''),
      if (cards.contains(StoryCardKind.time))
        (
          (review.totalMinutes / 60).round(),
          'hours',
          mark: review.estimated ? '~' : '',
        ),
      if (review.activity.longestStreak >= 2)
        (review.activity.longestStreak, 'day streak', mark: ''),
    ].take(6).toList();

    Widget year = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => const LinearGradient(
        colors: _gold,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(bounds),
      child: Text('${review.year}', style: storyFigure(context, size: 96)),
    );
    if (active && !still) {
      year = year
          .animate(onPlay: lite ? null : (c) => c.repeat())
          .shimmer(
            delay: 1200.ms,
            duration: 1800.ms,
            color: Colors.white.withAlpha(200),
          );
    }

    Widget hero = _OutroHero(top);
    if (active && !still && !lite) {
      hero = hero
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveY(begin: -4, end: 4, duration: 2400.ms, curve: Curves.easeInOut);
    }

    return StoryCard(
      hue: StoryCardKind.outro.hue,
      celebrate: false,
      signed: false,
      active: active,
      backdrop: _OutroBackdrop(top),
      child: Stack(
        children: [
          _FitTall(
            minHeight: 800,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  switch (review.player) {
                    final player? =>
                      '${_possessive(player)} year in board games',
                    null => 'My year in board games',
                  }.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: storyBody(context)?.copyWith(
                    letterSpacing: 3,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ).reveal(active),
                Center(child: year.pop(active, delay: 100.ms)),
                const SizedBox(height: 4),
                Text(
                  persona.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: _gold[0],
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
                  ),
                ).pop(active, delay: 500.ms),
                Text(
                  persona.line,
                  textAlign: TextAlign.center,
                  style: storyBody(context),
                ).reveal(active, delay: 650.ms),
                const Spacer(),
                Center(child: hero).reveal(active, delay: 300.ms),
                const SizedBox(height: 12),
                Text(
                  top.name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(color: storyInk, fontWeight: FontWeight.w800),
                ).reveal(active, delay: 400.ms),
                Text(
                  'Most played · ${_plural(top.plays, 'play')}',
                  textAlign: TextAlign.center,
                  style: storyBody(context),
                ).reveal(active, delay: 450.ms),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _TopFive(
                        title: 'Top games',
                        rows: [
                          for (final game in review.topGames)
                            (game.name, game.plays),
                        ],
                      ),
                    ),
                    if (review.tablemates.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: _TopFive(
                          title: 'Top players',
                          rows: [
                            for (final mate in review.tablemates.take(5))
                              (mate.name, mate.plays),
                          ],
                        ),
                      ),
                    ],
                  ],
                ).reveal(active, delay: 700.ms),
                const Spacer(),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final (i, (figure, label, :mark)) in stats.indexed)
                      _GlassTile(
                        figure: figure,
                        label: label,
                        active: active,
                        mark: mark,
                      ).pop(
                        active,
                        delay: Duration(milliseconds: 800 + 90 * i),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: Colors.white38),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Text(
                        storySite,
                        style: storyBody(
                          context,
                        )?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ).reveal(active, delay: 1400.ms),
              ],
            ),
          ),
          _Confetti(active: active, colors: _gold, particles: 30),
          _Confetti(
            active: active,
            alignment: Alignment.bottomLeft,
            direction: -math.pi / 3,
            colors: _gold,
            particles: 14,
            extra: true,
          ),
          _Confetti(
            active: active,
            alignment: Alignment.bottomRight,
            direction: -2 * math.pi / 3,
            colors: _gold,
            particles: 14,
            extra: true,
          ),
        ],
      ),
    );
  }
}

/// A ranked list of up to five names with their play counts.
class _TopFive extends StatelessWidget {
  final String title;
  final List<(String, int)> rows;

  const _TopFive({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    final body = storyBody(context)?.copyWith(fontSize: 14, color: storyInk);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: storyBody(context)?.copyWith(
            fontSize: 12,
            letterSpacing: 2,
            fontWeight: FontWeight.w700,
            color: _gold[0],
          ),
        ),
        const SizedBox(height: 6),
        for (final (i, (name, plays)) in rows.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  child: Text(
                    '${i + 1}',
                    style: body?.copyWith(
                      color: _gold[1],
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: body?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 6),
                Text('$plays', style: body?.copyWith(color: storyInkSoft)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Lays [child] out at least [minHeight] tall, scaling it down to fit a
/// shorter card rather than overflowing it.
class _FitTall extends StatelessWidget {
  final double minHeight;
  final Widget child;

  const _FitTall({required this.minHeight, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxHeight >= minHeight) return child;
      final scale = box.maxHeight / minHeight;
      return FittedBox(
        child: SizedBox(
          width: box.maxWidth / scale,
          height: minHeight,
          child: child,
        ),
      );
    },
  );
}

/// The most played game's art, blown up, blurred and darkened behind the
/// card, with a warm glow where the hero sits.
class _OutroBackdrop extends StatelessWidget {
  final GameTally game;

  const _OutroBackdrop(this.game);

  @override
  Widget build(BuildContext context) {
    final art = FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: LazyGameThumbnail(
        gameId: game.gameId,
        thumbnail: game.thumbnail,
        size: 160,
      ),
    );
    // A screen-sized blur is the dearest thing on the card: the light
    // effects show the art fainter instead.
    final lite = VisualEffectsScope.liteOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(
          opacity: lite ? 0.2 : 0.45,
          child: lite
              ? art
              : ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: art,
                ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, 0.05),
              radius: 0.7,
              colors: [_gold[1].withAlpha(90), Colors.transparent],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black26, Colors.transparent, Colors.black54],
            ),
          ),
        ),
      ],
    );
  }
}

/// The most played game, framed in gold with a crown.
class _OutroHero extends StatelessWidget {
  final GameTally game;

  const _OutroHero(this.game);

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.topCenter,
    children: [
      Transform.rotate(
        angle: -0.05,
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: const LinearGradient(colors: _gold),
            boxShadow: [
              BoxShadow(
                color: _gold[1].withAlpha(150),
                blurRadius: 32,
                spreadRadius: 2,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LazyGameThumbnail(
              gameId: game.gameId,
              thumbnail: game.thumbnail,
              size: 104,
            ),
          ),
        ),
      ),
      Positioned(
        top: -26,
        child: Icon(
          Icons.emoji_events,
          size: 40,
          color: _gold[0],
          shadows: const [Shadow(color: Colors.black54, blurRadius: 8)],
        ),
      ),
    ],
  );
}

/// One headline number on a frosted tile.
class _GlassTile extends StatelessWidget {
  final int figure;
  final String label;
  final bool active;

  /// Put before the figure: '+' for a gain, '~' for an estimate.
  final String mark;

  const _GlassTile({
    required this.figure,
    required this.label,
    required this.active,
    this.mark = '',
  });

  @override
  Widget build(BuildContext context) {
    // Frosting resamples everything behind it each frame: the light effects
    // use a plain, darker fill to keep the figure readable.
    final lite = VisualEffectsScope.liteOf(context);
    final tile = Container(
      width: 92,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: lite ? Colors.black.withAlpha(90) : Colors.white.withAlpha(28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withAlpha(60)),
      ),
      child: Column(
        children: [
          CountUp(
            value: figure,
            active: active,
            style: storyFigure(context, size: 30),
            format: (n) => '$mark$n',
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: storyBody(context)?.copyWith(fontSize: 12),
          ),
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: lite
          ? tile
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: tile,
            ),
    );
  }
}
