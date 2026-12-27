import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/list_empty_state.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/model/collection_snapshot.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:how_many_mobile_meeple/year_in_review/curtains.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/util/file_saver.dart';
import 'package:how_many_mobile_meeple/util/retry_scheduler.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';
import 'package:provider/provider.dart';

import 'story_card.dart';
import 'player_history.dart';
import 'story_cards.dart';
import 'year_in_review.dart';

/// Hands a card's PNG to the user, as [fileName].
typedef CardImageSaver = Future<void> Function(String fileName, Uint8List png);

/// Year in Review: a year of plays told as a story of full-screen cards,
/// flicked through by swipe, tap (left third back, elsewhere on), arrow keys
/// or the side buttons. Each card can be saved as an image to share.
class YearInReviewPage extends StatefulWidget {
  /// Whose year: a BGG username from a shared link. Null, or the primary
  /// player, shows the primary player's own plays, logged ones included;
  /// anyone else's are loaded from BGG.
  final String? username;

  /// The year shown first; null, or a year not yet reviewable, picks the
  /// latest one that is.
  final int? year;

  /// Override how card images are downloaded and shared, for tests.
  final CardImageSaver? saveImage;
  final CardImageSaver? shareImage;

  /// The current time; defaults to now. For tests.
  final DateTime? now;

  const YearInReviewPage({
    super.key,
    this.username,
    this.year,
    this.now,
    this.saveImage,
    this.shareImage,
  });

  /// A link back to [review]: the player's own year when there's a player,
  /// else the site.
  static String permalink(YearInReview review) => switch (review.player) {
    final player? =>
      '${r.Router.originOf(Uri.base)}'
          '${r.Router.yearInReviewPath(username: player, year: review.year)}',
    null => 'https://$storySite',
  };

  @override
  State<YearInReviewPage> createState() => _YearInReviewPageState();
}

class _YearInReviewPageState extends State<YearInReviewPage> {
  /// Share images are rendered this wide, whatever the screen.
  static const double _imageWidth = 1080;
  static const double _maxCardWidth = 440;

  final _pages = PageController();
  final _focus = FocusNode();

  /// Each card on screen, by kind, for rendering it to an image. Not
  /// GlobalKeys: those on lazily built pages trip the framework when
  /// pages are swiped back and forth quickly.
  final _cardContexts = <StoryCardKind, BuildContext>{};
  int? _year;
  int _current = 0;

  /// Someone else's history, from a shared link; null until loaded.
  PlayerHistory? _guest;

  /// True until the first load of someone else's history settles.
  bool _guestLoading = true;

  /// Their collection, which can arrive long after the plays; the story
  /// shows without it and fills in when it lands.
  CollectionSnapshot? _guestCollection;
  final _guestRetry = RetryScheduler();

  /// The review last built, and what it was built from: reused while
  /// those stay the same, so turning a card doesn't redo the year.
  YearInReview? _review;
  Object? _reviewKey;

  /// Drops to the light effects when the browser draws without a GPU, or
  /// once the story visibly stutters.
  static VisualEffects get _effects => VisualEffects.instance;
  final _frames = SlowFrameWatch();

  void _watchFrames(List<FrameTiming> timings) {
    if (timings.any((timing) => _frames.add(timing.totalSpan))) {
      _effects.reduce();
      SchedulerBinding.instance.removeTimingsCallback(_watchFrames);
    }
  }

  @override
  void initState() {
    super.initState();
    _effects.detect();
    if (_effects.level == EffectsLevel.full) {
      SchedulerBinding.instance.addTimingsCallback(_watchFrames);
    }
    _year = widget.year;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppModel.of(context, listen: false);
      if (widget.username case final username? when _isGuest(model)) {
        _loadGuest(username);
        _loadGuestCollection(username);
      } else {
        model.loadPlays();
      }
    });
  }

  /// Whether the page shows someone other than the primary player.
  bool _isGuest(AppModel model) =>
      widget.username != null && !model.isPrimaryPlayer(widget.username);

  Future<void> _loadGuest(String username) async {
    setState(() => _guestLoading = true);
    try {
      final history = await PlayerHistory.load(
        username,
        thumbnails: _guestCollection?.thumbnails ?? const {},
      );
      if (!mounted) return;
      setState(() => _guest = history);
      // BGG may still be gathering a big history: look again when it says.
      if (!history.complete) {
        final wait = history.retryAfterSeconds > 0
            ? history.retryAfterSeconds
            : 30;
        _guestRetry.schedule(Duration(seconds: wait), () {
          PlaysService.clearCache();
          _loadGuest(username);
        });
      }
    } catch (_) {
      // Shown as no plays to review.
    } finally {
      if (mounted) setState(() => _guestLoading = false);
    }
  }

  Future<void> _loadGuestCollection(String username) async {
    try {
      final collection = await PlayerHistory.loadCollection(username);
      if (mounted) setState(() => _guestCollection = collection);
    } catch (_) {
      // The story goes on without what the collection adds.
    }
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_watchFrames);
    _guestRetry.cancel();
    _pages.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      bottomNavigationBar: Theme(
        data: ThemeData.dark(),
        child: const ReportErrorBar(),
      ),
      body: VisualEffectsScope(
        effects: _effects,
        child: SafeArea(
          child: Consumer<AppModel>(
            // Playtimes looked up for the estimate rebuild the review too.
            builder: (context, model, _) => ListenableBuilder(
              listenable: model.minPlaytimeLookups,
              builder: (context, _) {
                final isGuest = _isGuest(model);
                final guest = isGuest ? _guest : null;
                final loading = isGuest
                    ? guest == null && _guestLoading
                    : !model.playsLoaded && model.primaryPlayer != null;
                final plays = isGuest
                    ? guest?.plays ?? const <GamePlay>[]
                    : model.allPlays;
                // Curtains stay shut until this player's plays are in, so
                // the last player's year (or a partial one) never shows.
                return Stack(
                  children: [
                    Curtains(
                      open: !loading,
                      waiting: const BggLoadingNotice(color: Colors.white),
                      child: loading
                          ? const SizedBox.shrink()
                          : _buildContent(context, model, guest, plays),
                    ),
                    if (loading) _closeButton(context),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    AppModel model,
    PlayerHistory? guest,
    List<GamePlay> plays,
  ) {
    final now = widget.now ?? DateTime.now();
    final owned = guest != null
        ? _guestCollection?.owned ?? const <Game>[]
        : model.ownedGames;
    final years = YearInReview.reviewableYears(plays, now, ownedGames: owned);
    // A year that isn't reviewable (too early, or still under way) opens on
    // the latest one that is.
    final year = years.contains(_year) ? _year : years.firstOrNull;
    if (year == null) return _buildEmpty(context, hasPlays: plays.isNotEmpty);
    final review = _reviewOf(model, guest, plays, year, now);
    final complete = guest != null ? guest.complete : model.playsComplete;
    return _buildStory(context, review, years, morePlaysComing: !complete);
  }

  Widget _buildEmpty(BuildContext context, {required bool hasPlays}) {
    return Theme(
      data: ThemeData.dark(),
      child: Stack(
        children: [
          if (hasPlays)
            ListEmptyState(
              icon: Icons.auto_awesome,
              title:
                  'Your Year in Review arrives in ${YearInReview.seasonName}',
              description:
                  'Keep logging plays - your year in board games opens here '
                  'in ${YearInReview.seasonName}, and stays here to look '
                  'back on after.',
            )
          else
            const ListEmptyState(
              icon: Icons.auto_awesome,
              title: 'No plays to review yet',
              description:
                  'Log plays, or add your BGG username in Step 1 to load '
                  'them, and your year in board games will appear here.',
            ),
          _closeButton(context),
        ],
      ),
    );
  }

  Widget _buildStory(
    BuildContext context,
    YearInReview review,
    List<int> years, {
    required bool morePlaysComing,
  }) {
    final cards = storyCardsFor(review);
    final current = _current.clamp(0, cards.length - 1);
    final wide = MediaQuery.sizeOf(context).width > _maxCardWidth + 160;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (_, event) => _onKey(event, cards.length),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (wide)
            _sideButton(
              Icons.chevron_left,
              'Previous',
              current > 0 ? () => _go(current - 1) : null,
            ),
          Flexible(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxCardWidth),
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(wide ? 16 : 0),
                    child: Stack(
                      children: [
                        GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          onTapUp: (details) => _onTap(details, cards.length),
                          // Swipe with a finger, mouse, trackpad or pen.
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              dragDevices: ui.PointerDeviceKind.values.toSet(),
                            ),
                            child: PageView.builder(
                              key: const ValueKey('year-in-review-pages'),
                              controller: _pages,
                              itemCount: cards.length,
                              onPageChanged: (page) =>
                                  setState(() => _current = page),
                              itemBuilder: (context, index) => _CardBoundary(
                                key: ValueKey(
                                  'year-in-review-card-${cards[index].name}',
                                ),
                                kind: cards[index],
                                contexts: _cardContexts,
                                // Cards are for looking at: any drag or tap
                                // is the story's, so nothing inside (like the
                                // heatmap's own scroll) swallows a swipe.
                                child: IgnorePointer(
                                  child: buildStoryCard(
                                    cards[index],
                                    review,
                                    index == current,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        _topBar(
                          context,
                          review,
                          years,
                          cards,
                          current,
                          morePlaysComing: morePlaysComing,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (wide)
            _sideButton(
              Icons.chevron_right,
              'Next',
              current < cards.length - 1 ? () => _go(current + 1) : null,
            ),
        ],
      ),
    );
  }

  /// Progress segments, then close, year and share controls, and a badge
  /// while more of the year's plays are still arriving (the story re-tells
  /// itself as they land).
  Widget _topBar(
    BuildContext context,
    YearInReview review,
    List<int> years,
    List<StoryCardKind> cards,
    int current, {
    required bool morePlaysComing,
  }) {
    return Theme(
      data: ThemeData.dark(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < cards.length; i++)
                  Expanded(
                    child: Container(
                      key: ValueKey('year-in-review-progress-$i'),
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(i <= current ? 230 : 70),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
              ],
            ),
            Row(
              children: [
                _closeButton(context),
                const Spacer(),
                if (years.length > 1)
                  DropdownButton<int>(
                    key: const ValueKey('year-in-review-year'),
                    value: review.year,
                    underline: const SizedBox(),
                    items: [
                      for (final year in years)
                        DropdownMenuItem(value: year, child: Text('$year')),
                    ],
                    onChanged: (year) => _showYear(year!),
                  ),
                IconButton(
                  key: const ValueKey('year-in-review-share'),
                  icon: const Icon(Icons.ios_share),
                  tooltip: 'Share this card',
                  onPressed: () => _exportCard(
                    review.year,
                    cards[current],
                    widget.shareImage ??
                        (name, png) => _share(name, png, review),
                  ),
                ),
                // Off the web, sharing already offers saving.
                if (kIsWeb || widget.saveImage != null)
                  IconButton(
                    key: const ValueKey('year-in-review-download'),
                    icon: const Icon(Icons.download),
                    tooltip: 'Download this card',
                    onPressed: () => _exportCard(
                      review.year,
                      cards[current],
                      widget.saveImage ?? _download,
                    ),
                  ),
              ],
            ),
            if (morePlaysComing) const _MorePlaysBadge(),
          ],
        ),
      ),
    );
  }

  Widget _closeButton(BuildContext context) => IconButton(
    key: const ValueKey('year-in-review-close'),
    icon: const Icon(Icons.close, color: Colors.white),
    tooltip: 'Close',
    onPressed: _close,
  );

  /// Back where the story was opened from; to Insights from a fresh link.
  void _close() =>
      context.canPop() ? context.pop() : context.go(r.Router.insightsRoute);

  Widget _sideButton(IconData icon, String tooltip, VoidCallback? onPressed) =>
      Padding(
        padding: const EdgeInsets.all(16),
        child: IconButton.filledTonal(
          icon: Icon(icon),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      );

  /// A tap on the left third goes back a card, anywhere else on.
  void _onTap(TapUpDetails details, int count) => _step(
    details.localPosition.dx < _pages.position.viewportDimension / 3 ? -1 : 1,
    count,
  );

  KeyEventResult _onKey(KeyEvent event, int count) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.space:
        _step(1, count);
      case LogicalKeyboardKey.arrowLeft:
        _step(-1, count);
      case LogicalKeyboardKey.escape:
        _close();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Moves [delta] cards along, if there's a card there.
  void _step(int delta, int count) {
    final page = _current.clamp(0, count - 1) + delta;
    if (page >= 0 && page < count) _go(page);
  }

  void _go(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
  );

  void _showYear(int year) {
    setState(() {
      _year = year;
      _current = 0;
    });
    _pages.jumpToPage(0);
  }

  /// [year]'s review, rebuilt only when its inputs change. A rebuilt one
  /// asks, after this frame, for the minimum playtimes it is missing; each
  /// arrival rebuilds it with a better estimate.
  YearInReview _reviewOf(
    AppModel model,
    PlayerHistory? guest,
    List<GamePlay> plays,
    int year,
    DateTime now,
  ) {
    // Someone else's review uses only their own collection, empty until it
    // arrives; never the primary player's.
    final collection = guest == null
        ? null
        : _guestCollection ?? const CollectionSnapshot();
    final key = (
      plays,
      year,
      collection,
      model.collectionGameIds,
      model.minPlaytimeLookups.foundCount,
      model.primaryPlayer,
    );
    if (key == _reviewKey) return _review!;
    final review = YearInReview.from(
      plays,
      year: year,
      now: now,
      collectionGameIds: collection?.baseGameIds ?? model.collectionGameIds,
      minPlaytimeOf: (gameId) =>
          collection?.minPlaytimes[gameId] ?? model.minPlaytimeFor(gameId),
      ownedGames: collection?.owned ?? model.ownedGames,
      player: widget.username ?? model.primaryPlayer,
    );
    _review = review;
    _reviewKey = key;
    if (review.untimedGameIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        review.untimedGameIds.forEach(model.minPlaytimeLookups.request);
      });
    }
    return review;
  }

  static Future<void> _share(String name, Uint8List png, YearInReview review) =>
      shareFile(
        name,
        png,
        mimeType: 'image/png',
        text:
            'My ${review.year} in board games: '
            '${YearInReviewPage.permalink(review)}',
      );

  static Future<void> _download(String name, Uint8List png) =>
      saveFile(name, png, mimeType: 'image/png');

  /// Renders [card] to a PNG and hands it to [export].
  Future<void> _exportCard(
    int year,
    StoryCardKind card,
    CardImageSaver export,
  ) async {
    final context = _cardContexts[card];
    final boundary = context != null && context.mounted
        ? context.findRenderObject() as RenderRepaintBoundary?
        : null;
    if (boundary == null) return;
    final image = await boundary.toImage(
      pixelRatio: _imageWidth / boundary.size.width,
    );
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) return;
    await export(
      'howmanymeeple-$year-${card.name}.png',
      png.buffer.asUint8List(),
    );
  }
}

/// A card's repaint boundary, which registers itself in [contexts] while
/// mounted so the card can be rendered to an image.
class _CardBoundary extends StatefulWidget {
  final StoryCardKind kind;
  final Map<StoryCardKind, BuildContext> contexts;
  final Widget child;

  const _CardBoundary({
    super.key,
    required this.kind,
    required this.contexts,
    required this.child,
  });

  @override
  State<_CardBoundary> createState() => _CardBoundaryState();
}

class _CardBoundaryState extends State<_CardBoundary> {
  @override
  void dispose() {
    if (identical(widget.contexts[widget.kind], context)) {
      widget.contexts.remove(widget.kind);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    widget.contexts[widget.kind] = context;
    return RepaintBoundary(child: widget.child);
  }
}

/// A small pill saying the year isn't all in yet.
class _MorePlaysBadge extends StatelessWidget {
  const _MorePlaysBadge();

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('year-in-review-more-plays'),
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(12),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 10,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: Colors.white,
          ),
        ),
        SizedBox(width: 6),
        Text(
          'More plays still arriving',
          style: TextStyle(fontSize: 11, color: Colors.white),
        ),
      ],
    ),
  );
}
