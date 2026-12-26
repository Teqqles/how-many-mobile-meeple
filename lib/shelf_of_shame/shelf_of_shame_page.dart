import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/util/retry_scheduler.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/components/loading_fun_facts.dart';
import 'package:how_many_mobile_meeple/components/owned_expansions_strip.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/games.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/play_features.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/network_content_widget.dart';
import 'package:how_many_mobile_meeple/screen_tools.dart';
import 'package:how_many_mobile_meeple/util/whole_years.dart';

import 'shelf_banner.dart';
import 'shelf_game_tile.dart';
import 'shelf_message.dart';
import 'trade_pile_view.dart';

/// The ways to look at your own shelf.
enum ShelfView { unplayed, tradePile }

class ShelfOfShamePage extends StatefulWidget {
  final String? username;

  /// Where the chosen [ShelfView] is remembered, by name.
  @visibleForTesting
  static const viewKey = 'shelf_view';

  const ShelfOfShamePage({super.key, this.username});

  @override
  State<ShelfOfShamePage> createState() => _ShelfOfShamePageState();
}

class _ShelfOfShamePageState extends State<ShelfOfShamePage>
    with AppPage, ScreenTools, FoldedExpansions {
  @override
  String get expansionsKeyPrefix => 'shelf';

  Games? _fullCollection;
  bool _loading = true;
  String? _error;

  /// Linked user's plays when viewing another shelf; null on an own shelf.
  Map<int, PlayData>? _targetPlays;
  final RetryScheduler _targetPlaysRetry = RetryScheduler();

  ShelfView _view = ShelfView.unplayed;

  @override
  void initState() {
    super.initState();
    _load();
    _restoreView();
  }

  Future<void> _restoreView() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = ShelfView.values
        .asNameMap()[prefs.getString(ShelfOfShamePage.viewKey)];
    if (saved != null && mounted) setState(() => _view = saved);
  }

  Future<void> _setView(ShelfView view) async {
    setState(() => _view = view);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(ShelfOfShamePage.viewKey, view.name);
  }

  @override
  void dispose() {
    _targetPlaysRetry.cancel();
    super.dispose();
  }

  String? get _targetUsername {
    return widget.username ?? AppModel.of(context, listen: false).primaryPlayer;
  }

  /// Whose shelf this is depends on the saved primary player. Pages reached
  /// from the home page find them loaded; on a refresh or a direct link this
  /// page is the first, so loads them itself.
  Future<void> _load() async {
    final model = AppModel.of(context, listen: false);
    if (!model.hasLoadedPersistedData) {
      await model.loadStoredData(fetchGames: false);
      if (!mounted) return;
      // Your plays, even on someone else's shelf: the loading bar waits on
      // them. A failure leaves them for the next page that wants them.
      unawaited(model.loadPlays().catchError((_) {}));
    }
    await _loadData();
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

  /// The own collection, listed whole, without play features (see
  /// AppModel.showPlayFeatures). Someone else's shelf is always one.
  bool _isPlainCollection(AppModel model) =>
      !_isViewingOtherPlayer(model) && !model.showPlayFeatures;

  @override
  Widget build(BuildContext context) {
    final model = AppModel.of(context);
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        _isViewingOtherPlayer(model)
            ? PlayFeatures.shelfTitle(true)
            : PlayFeatures.shelfTitle(model.showPlayFeatures),
        context: context,
        helpSection: 'shelf-of-shame',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const PlaysLoadingIndicator(),
      body: Consumer<AppModel>(
        builder: (context, model, child) {
          if (!model.hasLoadedPersistedData) {
            return _buildLoadingScreen(context);
          }
          final hasCollection = model.items.itemList.any(
            (item) => item.itemType == ItemType.collection,
          );
          if (!hasCollection && widget.username == null) {
            return _buildNoCollection(context);
          }
          if (_targetUsername == null) {
            return _buildNoPrimaryPlayer(context);
          }
          // Whether this is a shelf or a plain collection waits on the plays.
          final awaitingPlays =
              !_isViewingOtherPlayer(model) &&
              model.trackPlays &&
              !model.playsLoaded;
          if (_loading || awaitingPlays) {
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
    return ShelfMessage(
      icon: _messageIcon(Icons.shelves),
      title: 'No collection added',
      body: 'Shelf of Shame requires a BGG collection. Add your BGG username in Step 1 to get started.',
    );
  }

  Widget _buildNoPrimaryPlayer(BuildContext context) {
    return ShelfMessage(
      icon: _messageIcon(Icons.shelves),
      title: 'No primary player set',
      body: 'Add a BGG collection in Step 1 and tap the crown icon to designate your primary player for play tracking.',
    );
  }

  Widget _messageIcon(IconData icon) =>
      Icon(icon, size: 64, color: Theme.of(context).colorScheme.secondary);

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
    if (_isPlainCollection(model)) {
      return _buildGameList(
        context,
        model,
        allGames.getGamesByName(SortOrder.Asc),
        '${_targetUsername ?? ''}\'s collection • '
        '${allGames.gamesByName.length} games',
      );
    }
    // The other views judge a shelf by its owner's plays and taste, so they
    // are only for your own.
    if (_isViewingOtherPlayer(model)) return _buildUnplayed(context, model);
    return Column(
      children: [
        _buildViewToggle(),
        Expanded(
          child: switch (_view) {
            ShelfView.unplayed => _buildUnplayed(context, model),
            ShelfView.tradePile => TradePileView(
              collection: allGames,
              model: model,
            ),
          },
        ),
      ],
    );
  }

  Widget _buildViewToggle() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: SegmentedButton<ShelfView>(
          key: const ValueKey('shelf-view-toggle'),
          showSelectedIcon: false,
          // The light theme's default outline is white on white.
          style: SegmentedButton.styleFrom(
            side: BorderSide(color: Theme.of(context).colorScheme.primary),
          ),
          segments: const [
            ButtonSegment(value: ShelfView.unplayed, label: Text('Unplayed')),
            ButtonSegment(
              value: ShelfView.tradePile,
              label: Text('Trade pile'),
            ),
          ],
          selected: {_view},
          onSelectionChanged: (selection) => _setView(selection.single),
        ),
      ),
    );
  }

  Widget _buildUnplayed(BuildContext context, AppModel model) {
    final unplayedGames =
        _fullCollection!.gamesByName.values
            .where((game) => _isUnplayed(model, game.id))
            .toList()
          ..sort(_worstOffenderFirst);

    if (unplayedGames.isEmpty) {
      return ShelfMessage(
        icon: _messageIcon(Icons.celebration),
        title: 'No shame here!',
        body: 'All your games have been played at least once. Well done!',
      );
    }

    return _buildGameList(
      context,
      model,
      unplayedGames,
      _bannerLabel(model, unplayedGames.length),
    );
  }

  Widget _buildGameList(
    BuildContext context,
    AppModel model,
    List<Game> games,
    String bannerLabel,
  ) {
    return Column(
      children: [
        ShelfBanner(
          label: bannerLabel,
          viewingOther: _isViewingOtherPlayer(model),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: games.length,
            itemBuilder: (context, index) {
              return _buildGameTileWithExpansions(
                context,
                model,
                games[index],
                index,
              );
            },
          ),
        ),
      ],
    );
  }

  String _bannerLabel(AppModel model, int unplayed) {
    final displayName = _targetUsername ?? model.primaryPlayer ?? '';
    return _isViewingOtherPlayer(model)
        ? 'Viewing $displayName\'s shelf • $unplayed unplayed'
        : '$displayName\'s collection • $unplayed unplayed';
  }

  /// True when viewing a permalinked shelf for someone other than the primary
  /// player.
  bool _isViewingOtherPlayer(AppModel model) =>
      widget.username != null && !model.isPrimaryPlayer(widget.username);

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
    return withUnfoldedExpansions(
      ShelfGameTile(
        game: game,
        index: index,
        details: [
          if (game.lastModified case final owned?)
            _buildOwnershipLine(context, owned),
          if (expansions.isNotEmpty)
            _buildExpansionsLine(context, game, expansions.length),
        ],
      ),
      baseId: game.id,
      baseName: game.name,
      expansions: expansions,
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

  /// A game is a "worst offender" once it has sat unplayed for three-plus years.
  static const int _worstOffenderYears = 3;

  /// The nudge that the game's expansions were bought too, with the toggle
  /// that unfolds them.
  Widget _buildExpansionsLine(BuildContext context, Game game, int count) {
    return Row(
      key: ValueKey('shelf-expansions-line-${game.id}'),
      children: [
        expansionsFoldToggle(game.id, count),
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

  Widget _buildOwnershipLine(BuildContext context, DateTime owned) {
    final years = wholeYears(owned, DateTime.now());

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
}
