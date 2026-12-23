import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../analytics/analytics.dart';
import '../analytics/app_events.dart';
import '../app_common.dart';
import '../app_page.dart';
import '../components/app_choice_chip.dart';
import '../components/disclaimer_text.dart';
import '../components/feature_drawer.dart';
import '../components/game_thumbnail.dart';
import '../components/list_empty_state.dart';
import '../components/partial_load_strip.dart';
import '../components/rating_badge.dart';
import '../components/share_link.dart';
import '../how_many_meeple_app_bar.dart';
import '../model/game.dart';
import '../model/model.dart';
import '../model/owned_expansions.dart';
import '../platform/router.dart' as r;
import 'cafe.dart';
import 'cafe_directory.dart';
import 'cafe_library.dart';
import 'cafe_request.dart';
import 'last_cafe.dart';

/// What the page shows under the cafe's name.
enum _View { questions, list, pick }

/// One cafe, for the group at its table: how many are playing and for how
/// long, then games from the cafe's own library. The user's sources and
/// filters play no part and are left as they were.
class CafePage extends StatefulWidget {
  final String cafeId;
  final CafeEntry openedVia;
  final CafeDirectory? directory;
  final Random? random;

  const CafePage({
    super.key,
    required this.cafeId,
    this.openedVia = CafeEntry.link,
    this.directory,
    this.random,
  });

  @override
  State<CafePage> createState() => _CafePageState();
}

class _CafePageState extends State<CafePage> with AppPage {
  static const int _mostPlayers = 8;
  static const Map<String, int?> _times = {
    'Under 30 min': 30,
    'Up to an hour': 60,
    'Up to 2 hours': 120,
    'Any': null,
  };

  final CafeLibrary _library = CafeLibrary();
  late final Random _random = widget.random ?? Random();
  late Future<Cafe?> _cafe = _open();

  int _players = 4;
  int? _maxMinutes;
  _View _view = _View.questions;
  Game? _picked;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppModel.of(context, listen: false).ensureLoaded();
    });
  }

  @override
  void dispose() {
    _library.dispose();
    super.dispose();
  }

  /// Finds the cafe and starts loading its games while the table answers.
  Future<Cafe?> _open() async {
    final cafe = await (widget.directory ?? CafeDirectory.instance).find(
      widget.cafeId,
    );
    if (cafe == null || !mounted) return cafe;
    context.analytics.cafeOpened(widget.openedVia);
    _load(cafe);
    await LastCafe.remember(cafe.id);
    return cafe;
  }

  void _load(Cafe cafe) => _library.load(
    cafeRequest(cafe, players: _players, maxMinutes: _maxMinutes),
  );

  void _show(Cafe cafe, _View view) {
    _load(cafe);
    setState(() {
      _view = view;
      _picked = null;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Cafe?>(
    future: _cafe,
    builder: (context, snapshot) {
      final cafe = snapshot.data;
      return Scaffold(
        appBar: HowManyMeepleAppBar(
          cafe?.name ?? 'Board Game Cafes',
          context: context,
          actions: [
            if (cafe != null)
              IconButton(
                icon: const Icon(Icons.share, size: 20),
                tooltip: 'Share this cafe',
                visualDensity: VisualDensity.compact,
                onPressed: () => shareLink(
                  context,
                  url: r.Router.cafeLink(cafe.id),
                  title: 'Games at ${cafe.name}',
                ),
              ),
          ],
        ),
        drawer: const FeatureDrawer(),
        endDrawer: pageDrawer(context),
        bottomNavigationBar: const AppFooter(),
        body: switch (snapshot) {
          AsyncSnapshot(connectionState: != ConnectionState.done) =>
            const Center(child: CircularProgressIndicator()),
          AsyncSnapshot(hasError: true) => ListEmptyState(
            icon: Icons.cloud_off,
            title: "Couldn't load this cafe",
            description: 'Check your connection and try again.',
            action: _retryButton(
              () => setState(() {
                _cafe = _open();
              }),
            ),
          ),
          _ when cafe == null => ListEmptyState(
            icon: Icons.local_cafe,
            title: "We don't know that cafe",
            description:
                'The link may be mistyped, or the cafe has left the '
                'list.',
            action: FilledButton(
              onPressed: _changeCafe,
              child: const Text('Find a cafe'),
            ),
          ),
          _ => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                children: [
                  _buildHeader(context, cafe),
                  Expanded(
                    child: _view == _View.questions
                        ? _buildQuestions(context, cafe)
                        : _buildResults(context, cafe),
                  ),
                ],
              ),
            ),
          ),
        },
      );
    },
  );

  void _changeCafe() => context.pushReplacement(r.Router.cafeRoute);

  /// Outlined in the text colour: the theme's own is too dim on dark pages.
  static ButtonStyle _plainButton(
    BuildContext context, {
    EdgeInsetsGeometry? padding,
  }) => OutlinedButton.styleFrom(
    foregroundColor: Theme.of(context).colorScheme.onSurface,
    padding: padding,
  );

  Widget _retryButton(VoidCallback onPressed) => FilledButton.icon(
    onPressed: onPressed,
    icon: const Icon(Icons.refresh),
    label: const Text('Retry'),
  );

  Widget _buildHeader(BuildContext context, Cafe cafe) => ListTile(
    leading: Icon(
      Icons.local_cafe,
      color: Theme.of(context).colorScheme.secondary,
    ),
    title: Text(cafe.name, style: Theme.of(context).textTheme.titleLarge),
    subtitle: Text(cafe.town),
    trailing: OutlinedButton(
      onPressed: _changeCafe,
      style: _plainButton(context),
      child: const Text('Change cafe'),
    ),
  );

  Widget _buildQuestions(BuildContext context, Cafe cafe) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _question(context, Icons.people, AppCommon.labelPlayers),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var count = 1; count <= _mostPlayers; count++)
            AppChoiceChip(
              label: _playersLabel(count),
              selected: _players == count,
              onSelected: (_) => setState(() => _players = count),
            ),
        ],
      ),
      const SizedBox(height: 24),
      _question(context, Icons.schedule, AppCommon.labelTime),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: label, value: minutes) in _times.entries)
            AppChoiceChip(
              label: label,
              selected: _maxMinutes == minutes,
              onSelected: (_) => setState(() => _maxMinutes = minutes),
            ),
        ],
      ),
      const SizedBox(height: 32),
      FilledButton.icon(
        onPressed: () => _show(cafe, _View.list),
        style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
        icon: const Icon(Icons.format_list_numbered),
        label: const Text('Show games'),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => _show(cafe, _View.pick),
        style: _plainButton(context, padding: const EdgeInsets.all(16)),
        icon: const Icon(Icons.bolt),
        label: const Text('Quick Pick'),
      ),
    ],
  );

  static String _playersLabel(int count) =>
      count == _mostPlayers ? '$count+' : '$count';

  Widget _question(BuildContext context, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.secondary),
        const SizedBox(width: 8),
        Text(text, style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  Widget _buildResults(BuildContext context, Cafe cafe) => Column(
    children: [
      _buildAnswers(context),
      const PartialLoadStrip(),
      Expanded(
        child: ListenableBuilder(
          listenable: _library,
          builder: (context, _) => _buildGames(context, cafe),
        ),
      ),
    ],
  );

  /// The answers the games below fit, with a way to change them.
  Widget _buildAnswers(BuildContext context) {
    final time = _times.entries
        .firstWhere((entry) => entry.value == _maxMinutes)
        .key;
    final players = _players == 1
        ? '1 player'
        : '${_playersLabel(_players)} players';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _maxMinutes == null
                  ? '$players · Any length'
                  : '$players · $time',
            ),
          ),
          OutlinedButton.icon(
            style: _plainButton(context),
            onPressed: () => setState(() => _view = _View.questions),
            icon: const Icon(Icons.tune),
            label: const Text('Change'),
          ),
        ],
      ),
    );
  }

  Widget _buildGames(BuildContext context, Cafe cafe) {
    if (_library.failed) {
      return ListEmptyState(
        icon: Icons.cloud_off,
        title: "Couldn't load this cafe's games",
        description: 'BoardGameGeek may be busy. Try again in a moment.',
        action: _retryButton(() => _load(cafe)),
      );
    }
    final found = _library.games;
    if (found == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (found.games.isEmpty) {
      return const ListEmptyState(
        icon: Icons.search_off,
        title: 'No games fit',
        description: 'Try more time, or a different number of players.',
      );
    }
    if (_view == _View.pick) {
      return _buildPick(context, cafe, found.games);
    }
    final games = found.getGamesBy();
    return ListView.separated(
      itemCount: games.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) => _GameTile(games[index]),
    );
  }

  /// One game at random. It stays put while more of the library arrives.
  Widget _buildPick(BuildContext context, Cafe cafe, List<Game> games) {
    final picked = _picked ??= games[_random.nextInt(games.length)];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'How about…',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 16),
        Center(child: GameThumbnail(thumbnail: picked.thumbnail, size: 160)),
        const SizedBox(height: 16),
        Card(child: _GameTile(picked, showThumbnail: false)),
        const SizedBox(height: 16),
        if (games.length > 1)
          FilledButton.icon(
            onPressed: () => setState(() {
              final others = [
                for (final game in games)
                  if (game.id != picked.id) game,
              ];
              _picked = others[_random.nextInt(others.length)];
            }),
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.casino),
            label: const Text('Pick another'),
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          style: _plainButton(context, padding: const EdgeInsets.all(16)),
          onPressed: () => _show(cafe, _View.list),
          child: const Text('Show all games'),
        ),
      ],
    );
  }
}

/// A game in the cafe's library, opening its own page.
class _GameTile extends StatelessWidget {
  final Game game;
  final bool showThumbnail;

  const _GameTile(this.game, {this.showThumbnail = true});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: showThumbnail ? GameThumbnail(thumbnail: game.thumbnail) : null,
    title: Text(game.name),
    subtitle: Text(
      [
        playerRangeLabel(game.playerRange),
        if (game.maxPlaytime > 0) AppCommon.minutesToTime(game.maxPlaytime),
      ].join(' · '),
    ),
    trailing: MiniRatingBadge(rating: game.averageRating),
    onTap: () => context.push(r.Router.gameDetailPath(game)),
  );
}
