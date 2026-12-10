import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/util/retry_scheduler.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/components/loading_fun_facts.dart';
import 'package:how_many_mobile_meeple/components/owned_expansions_strip.dart';
import 'package:how_many_mobile_meeple/components/platform_independent_image.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/games.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/network_content_widget.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/screen_tools.dart';

class ShelfOfShamePage extends StatefulWidget {
  final String? username;

  const ShelfOfShamePage({super.key, this.username});

  @override
  State<ShelfOfShamePage> createState() => _ShelfOfShamePageState();
}

class _ShelfOfShamePageState extends State<ShelfOfShamePage>
    with AppPage, ScreenTools {
  Games? _fullCollection;
  bool _loading = true;
  String? _error;

  /// Linked user's plays when viewing another shelf; null on an own shelf.
  Map<int, PlayData>? _targetPlays;
  final RetryScheduler _targetPlaysRetry = RetryScheduler();

  /// Games whose owned expansions are unfolded under their tile.
  final Set<int> _unfolded = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _targetPlaysRetry.cancel();
    super.dispose();
  }

  String? get _targetUsername {
    return widget.username ?? AppModel.of(context, listen: false).primaryPlayer;
  }

  Future<void> _loadData() async {
    final model = AppModel.of(context, listen: false);
    final username = _targetUsername;
    if (username == null) {
      setState(() => _loading = false);
      return;
    }

    // Linked shelf uses the linked user's plays; own shelf uses the model's.
    if (_isViewingOtherPlayer(model)) {
      unawaited(_loadTargetPlays(username));
    } else {
      model.loadPlays();
    }

    try {
      final games = await _fetchFullCollection(username);
      if (mounted) {
        setState(() {
          _fullCollection = games;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load collection';
          _loading = false;
        });
      }
    }
  }

  Future<Games>? _fetchInFlight;

  Future<Games> _fetchFullCollection(String username) {
    return _fetchInFlight ??= _doFetchCollection(username);
  }

  Future<Games> _doFetchCollection(String username) async {
    try {
      final url = Uri.parse(
        '${AppCommon.boardGameGeekProxyUrl}/collection/${Uri.encodeComponent(username)}',
      );
      final headers = {
        Settings.fieldsToReturnFromApi.header!: Settings
            .fieldsToReturnFromApi
            .value
            .toString(),
      };
      final response = await HttpRetryClient.getWithRetry(
        url,
        headers: headers,
      );
      if (response.statusCode == 200) {
        return Games.fromJson(jsonDecode(response.body));
      }
      throw Exception('Failed to load collection');
    } finally {
      _fetchInFlight = null;
    }
  }

  /// Fetches the linked user's plays, retrying while results are incomplete.
  Future<void> _loadTargetPlays(String username) async {
    try {
      final result = await PlaysService.fetchPlays(username);
      if (!mounted) return;
      setState(() => _targetPlays = result.plays);
      if (!result.complete) {
        final seconds = result.retryAfterSeconds > 0
            ? result.retryAfterSeconds
            : 30;
        _targetPlaysRetry.schedule(Duration(seconds: seconds), () {
          PlaysService.clearCache();
          _loadTargetPlays(username);
        });
      }
    } catch (_) {
      // Leave _targetPlays null so unconfirmed games show as unplayed.
    }
  }

  bool _isUnplayed(AppModel model, int gameId) {
    if (_isViewingOtherPlayer(model)) {
      final plays = _targetPlays;
      if (plays == null) return true;
      return (plays[gameId]?.totalPlays ?? 0) == 0;
    }
    return model.isUnplayed(gameId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        'Shelf of Shame',
        context: context,
        helpSection: 'shelf-of-shame',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const PlaysLoadingIndicator(),
      body: Consumer<AppModel>(
        builder: (context, model, child) {
          final hasCollection = model.items.itemList.any(
            (item) => item.itemType == ItemType.collection,
          );
          if (!hasCollection && widget.username == null) {
            return _buildNoCollection(context);
          }
          if (_targetUsername == null) {
            return _buildNoPrimaryPlayer(context);
          }
          if (_loading) {
            return _buildLoadingScreen(context);
          }
          if (_error != null) {
            return Center(child: Text(_error!));
          }
          return _buildBody(context, model);
        },
      ),
    );
  }

  Widget _buildNoCollection(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shelves,
              size: 64,
              color: Theme.of(context).colorScheme.secondary,
            ),
            const SizedBox(height: 16),
            Text(
              'No collection added',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Shelf of Shame requires a BGG collection. Add your BGG username in Step 1 to get started.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoPrimaryPlayer(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shelves,
              size: 64,
              color: Theme.of(context).colorScheme.secondary,
            ),
            const SizedBox(height: 16),
            Text(
              'No primary player set',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Add a BGG collection in Step 1 and tap the crown icon to designate your primary player for play tracking.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingScreen(BuildContext context) {
    final spinnerSize = getScreenWidthPercentageInPixels(
      context,
      ScreenTools.fiftyPercentScreen,
    ).clamp(0.0, 200.0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SpinKitCubeGrid(
              size: spinnerSize,
              itemBuilder: (context, index) {
                final isLight = (index ~/ 3 + index % 3) % 2 == 0;
                final color = Theme.of(context).colorScheme.secondary;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    color: isLight ? color : color.withValues(alpha: 0.5),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            Text(
              NetworkWidget.findingGames,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              NetworkWidget.speedDisclaimer,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 16),
            const LoadingFunFacts(),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppModel model) {
    final allGames = _fullCollection!;
    final unplayedGames =
        allGames.gamesByName.values
            .where((game) => _isUnplayed(model, game.id))
            .toList()
          ..sort(_worstOffenderFirst);

    if (unplayedGames.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.celebration,
                size: 64,
                color: Theme.of(context).colorScheme.secondary,
              ),
              const SizedBox(height: 16),
              Text(
                'No shame here!',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'All your games have been played at least once. Well done!',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        _buildCollectionBanner(context, model, unplayedGames.length),
        Expanded(
          child: ListView.builder(
            itemCount: unplayedGames.length + 1,
            itemBuilder: (context, index) {
              if (index == unplayedGames.length) {
                return _buildBgStatsPlug(context);
              }
              return _buildGameTileWithExpansions(
                context,
                model,
                unplayedGames[index],
                index,
              );
            },
          ),
        ),
      ],
    );
  }

  /// True when viewing a permalinked shelf for someone other than the primary
  /// player.
  bool _isViewingOtherPlayer(AppModel model) =>
      widget.username != null && widget.username != model.primaryPlayer;

  Widget _buildCollectionBanner(
    BuildContext context,
    AppModel model,
    int count,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final displayName = _targetUsername ?? model.primaryPlayer ?? '';
    final viewingOther = _isViewingOtherPlayer(model);

    final background =
        (viewingOther ? scheme.tertiaryContainer : scheme.primaryContainer)
            .withAlpha(120);
    final foreground = viewingOther
        ? scheme.onTertiaryContainer
        : scheme.onPrimaryContainer;
    final label = viewingOther
        ? 'Viewing $displayName\'s shelf • $count unplayed'
        : '$displayName\'s collection • $count unplayed';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: background,
      child: Row(
        children: [
          if (viewingOther)
            Icon(Icons.visibility, size: 16, color: scheme.tertiary)
          else
            FaIcon(FontAwesomeIcons.crown, size: 14, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w500, color: foreground),
            ),
          ),
        ],
      ),
    );
  }

  /// The game's tile, with the expansions bought for it folded underneath -
  /// on the primary player's own shelf only, as the expansions are theirs.
  Widget _buildGameTileWithExpansions(
    BuildContext context,
    AppModel model,
    Game game,
    int index,
  ) {
    final expansions = _isViewingOtherPlayer(model)
        ? const <Game>[]
        : model.ownedExpansionsFor(game.id);
    final tile = _buildGameTile(context, game, index, expansions.length);
    if (expansions.isEmpty || !_unfolded.contains(game.id)) return tile;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        tile,
        UnfoldedExpansions(
          key: ValueKey('shelf-expansions-${game.id}'),
          baseId: game.id,
          baseName: game.name,
          expansions: expansions,
        ),
      ],
    );
  }

  Widget _buildGameTile(
    BuildContext context,
    Game game,
    int index,
    int expansionCount,
  ) {
    final isEven = index % 2 == 0;
    return Material(
      color: isEven
          ? Colors.transparent
          : Theme.of(context).colorScheme.primary.withAlpha(8),
      child: ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: 44,
            height: 44,
            child: game.thumbnail != null
                ? PlatformIndependentImage(
                    imageUrl: game.thumbnail!,
                    fit: BoxFit.cover,
                  )
                : Container(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.casino,
                      size: 22,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                  ),
          ),
        ),
        title: Text(game.name),
        subtitle: _buildTileSubtitle(context, game, expansionCount),
        onTap: () => context.push(
          '${r.Router.gameDetailRoute}/${game.name.replaceAll(' ', '+')}/${game.id}',
        ),
      ),
    );
  }

  /// Games owned longest without a play surface first; those missing an
  /// ownership date sink to the bottom, ordered by name for stability.
  int _worstOffenderFirst(Game a, Game b) {
    final da = a.lastModified;
    final db = b.lastModified;
    if (da == null && db == null) return a.name.compareTo(b.name);
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }

  /// Whole years between [date] and today, floored (0 if less than a year).
  int _yearsSince(DateTime date) {
    final now = DateTime.now();
    var years = now.year - date.year;
    if (now.month < date.month ||
        (now.month == date.month && now.day < date.day)) {
      years--;
    }
    return years < 0 ? 0 : years;
  }

  /// A game is a "worst offender" once it has sat unplayed for three-plus years.
  static const int _worstOffenderYears = 3;

  Widget _buildTileSubtitle(
    BuildContext context,
    Game game,
    int expansionCount,
  ) {
    final owned = game.lastModified;
    final playerLine = _buildPlayerCountLine(context, game);

    if (owned == null && expansionCount == 0) {
      return playerLine;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        playerLine,
        if (owned != null) ...[
          const SizedBox(height: 2),
          _buildOwnershipLine(context, owned),
        ],
        if (expansionCount > 0) ...[
          const SizedBox(height: 2),
          _buildExpansionsLine(context, game, expansionCount),
        ],
      ],
    );
  }

  /// The nudge that the game's expansions were bought too, with the toggle
  /// that unfolds them.
  Widget _buildExpansionsLine(BuildContext context, Game game, int count) {
    return Row(
      key: ValueKey('shelf-expansions-line-${game.id}'),
      children: [
        ExpansionsFoldToggle(
          key: ValueKey('shelf-expansions-toggle-${game.id}'),
          count: count,
          unfolded: _unfolded.contains(game.id),
          onTap: () => setState(() {
            if (!_unfolded.remove(game.id)) _unfolded.add(game.id);
          }),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            count == 1
                ? 'You even bought the expansion!'
                : 'You even bought the expansions!',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerCountLine(BuildContext context, Game game) {
    return Text(
      '${game.minPlayers}-${game.maxPlayers} players',
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.secondary,
      ),
    );
  }

  Widget _buildOwnershipLine(BuildContext context, DateTime owned) {
    final years = _yearsSince(owned);

    if (years >= _worstOffenderYears) {
      return Text(
        "$years years owned, still unplayed!",
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.error,
        ),
      );
    }

    return Text(
      _ownershipLabel(owned, years),
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  String _ownershipLabel(DateTime owned, int years) {
    final ownedSince = 'Owned since ${_monthYear(owned)}';
    if (years < 1) return ownedSince;
    final duration = years == 1 ? '1 year' : '$years years';
    return '$ownedSince • $duration unplayed';
  }

  static const List<String> _monthAbbreviations = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _monthYear(DateTime date) =>
      '${_monthAbbreviations[date.month - 1]} ${date.year}';

  Widget _buildBgStatsPlug(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                Icons.bar_chart,
                size: 24,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Track your plays',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Log plays with BG Stats to keep your shelf of shame up to date',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.open_in_new),
                onPressed: () => launchUrl(
                  Uri.parse('https://www.bgstatsapp.com/'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
