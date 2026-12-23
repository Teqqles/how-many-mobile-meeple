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
import '../load_games.dart';
import '../model/game.dart';
import '../model/model.dart';
import '../model/owned_expansions.dart';
import '../platform/router.dart' as r;
import '../play_log/link_opener.dart';
import 'cafe.dart';
import 'cafe_directory.dart';
import 'cafe_game_list.dart';
import 'cafe_game_sort.dart';
import 'cafe_library.dart';
import 'cafe_qr_dialog.dart';
import 'cafe_request.dart';
import 'last_cafe.dart';
import 'plain_button.dart';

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
  final LinkOpener openLink;

  const CafePage({
    super.key,
    required this.cafeId,
    this.openedVia = CafeEntry.link,
    this.directory,
    this.random,
    this.openLink = openOutsideApp,
  });

  @override
  State<CafePage> createState() => _CafePageState();
}

class _CafePageState extends State<CafePage> with AppPage {
  static const int _mostPlayers = 8;
  static const Map<String, int?> _times = {
    'Any': null,
    'Up to 30 min': 30,
    'Up to an hour': 60,
    'Up to 2 hours': 120,
  };

  final CafeLibrary _library = CafeLibrary();
  late final Random _random = widget.random ?? Random();
  late Future<Cafe?> _cafe = _open();

  /// How many are playing and for how long; null for any.
  int? _players;
  int? _maxMinutes;
  CafeGameSort _sort = CafeGameSort.bestRated;
  _View _view = _View.questions;
  Game? _picked;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppModel.of(context, listen: false);
      // For the theme and the drawers' settings.
      if (!model.hasLoadedPersistedData) {
        model.loadStoredData(fetchGames: false);
      }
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
    // Only a way back: the cafe can do without where nothing can be stored.
    LastCafe.remember(cafe.id).ignore();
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
          cafe?.name ?? 'BG Cafe',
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
              // The list fills the screen, as the user's own does.
              constraints: BoxConstraints(
                maxWidth: _view == _View.list ? double.infinity : 640,
              ),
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

  void _changeCafe() => context.go(r.Router.cafeRoute);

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
      style: plainButton(context),
      child: const Text('Change cafe'),
    ),
  );

  /// The questions scroll; the buttons stay in reach under them.
  Widget _buildQuestions(BuildContext context, Cafe cafe) => Column(
    children: [
      Expanded(child: _buildAnswerChoices(context, cafe)),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _buildActions(context, cafe),
        ),
      ),
    ],
  );

  Widget _buildAnswerChoices(BuildContext context, Cafe cafe) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _buildLinks(context, cafe),
      const SizedBox(height: 24),
      _question(context, Icons.people, AppCommon.labelPlayers),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final count in [null, for (var n = 1; n <= _mostPlayers; n++) n])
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
    ],
  );

  List<Widget> _buildActions(BuildContext context, Cafe cafe) => [
    FilledButton.icon(
      onPressed: () => _show(cafe, _View.list),
      style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
      icon: const Icon(Icons.format_list_numbered),
      label: const Text('Show games'),
    ),
    const SizedBox(height: 12),
    OutlinedButton.icon(
      onPressed: () => _show(cafe, _View.pick),
      style: plainButton(context, padding: const EdgeInsets.all(16)),
      icon: const Icon(Icons.bolt),
      label: const Text('Quick Pick'),
    ),
  ];

  Widget _buildLinks(BuildContext context, Cafe cafe) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      OutlinedButton.icon(
        style: plainButton(context),
        onPressed: () => widget.openLink(cafe.mapLink),
        icon: const Icon(Icons.map_outlined),
        label: const Text('Map'),
      ),
      if (cafe.website case final website?)
        OutlinedButton.icon(
          style: plainButton(context),
          onPressed: () => widget.openLink(website),
          icon: const Icon(Icons.open_in_new),
          label: const Text('Website'),
        ),
      OutlinedButton.icon(
        style: plainButton(context),
        onPressed: () => CafeQrDialog.show(context, cafe),
        icon: const Icon(Icons.qr_code),
        label: const Text('QR code'),
      ),
    ],
  );

  static String _playersLabel(int? count) => switch (count) {
    null => 'Any',
    _mostPlayers => '$count+',
    _ => '$count',
  };

  Widget _question(BuildContext context, IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
    ),
  );

  Widget _buildResults(BuildContext context, Cafe cafe) => Column(
    children: [
      _buildAnswers(context),
      PartialLoadStrip(sources: LoadGames.loadingKeys(cafe.sources)),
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
    final players = switch (_players) {
      null => 'Any number of players',
      1 => '1 player',
      final count => '${_playersLabel(count)} players',
    };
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
            style: plainButton(context),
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
    return CafeGameList(
      games: found.games,
      sort: _sort,
      onSort: _sortBy,
      onOpen: (game) => _openGame(cafe, game),
    );
  }

  void _sortBy(CafeGameField field) {
    setState(() => _sort = _sort.picking(field));
    context.analytics.sortChanged(field.name, ascending: _sort.ascending);
  }

  void _openGame(Cafe cafe, Game game) =>
      context.push(r.Router.cafeGamePath(cafe.id, game.id));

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
        Card(child: _PickedGame(picked, onTap: () => _openGame(cafe, picked))),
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
          style: plainButton(context, padding: const EdgeInsets.all(16)),
          onPressed: () => _show(cafe, _View.list),
          child: const Text('Show all games'),
        ),
      ],
    );
  }
}

/// The Quick Pick, with its figures.
class _PickedGame extends StatelessWidget {
  final Game game;
  final VoidCallback onTap;

  const _PickedGame(this.game, {required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(game.name),
    subtitle: Text(
      [
        if (game.maxPlayers > 0) playerRangeLabel(game.playerRange),
        if (game.maxPlaytime > 0) '${game.maxPlaytime} min',
        if (game.averageWeight > 0)
          '${game.averageWeight.toStringAsFixed(1)} / 5 difficulty',
      ].join(' · '),
    ),
    trailing: game.averageRating > 0
        ? MiniRatingBadge(rating: game.averageRating)
        : null,
    onTap: onTap,
  );
}
