import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_similar_games.dart';
import 'package:how_many_mobile_meeple/components/app_default_padding.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/loading_screen.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/components/expansion_parents_section.dart';
import 'package:how_many_mobile_meeple/components/game_expansions_section.dart';
import 'package:how_many_mobile_meeple/components/game_guides_rail.dart';
import 'package:how_many_mobile_meeple/components/game_image_with_stats.dart';
import 'package:how_many_mobile_meeple/components/recommendations_widget.dart';
import 'package:how_many_mobile_meeple/favourites/game_action_buttons.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_game.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_service.dart';
import 'package:how_many_mobile_meeple/screen_tools.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';

class GameDetailPage extends StatefulWidget {
  final int gameId;

  /// The cafe whose library this was opened from, if any. The page then leaves
  /// out what is about the user's own games (logging a play, favourites, play
  /// counts, their lists, recently viewed) and offers only other games the cafe has.
  final String? cafeId;

  const GameDetailPage({super.key, required this.gameId, this.cafeId});

  bool get atCafe => cafeId != null;

  @override
  State<GameDetailPage> createState() => _GameDetailPageState();
}

class _GameDetailPageState extends State<GameDetailPage>
    with ScreenTools, AppPage {
  Future<Game>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_future == null) {
      final future = context.gameDetailFetcher.fetchGame(widget.gameId);
      _future = future;
      // Record the visit once the game loads, off the build path so it never
      // notifies listeners mid-frame.
      if (!widget.atCafe) {
        future.then(_recordRecentlyViewed).catchError((_) {});
      }
    }
  }

  void _recordRecentlyViewed(Game game) async {
    final service = await RecentlyViewedService.instance();
    service.add(
      RecentlyViewedGame(
        id: game.id,
        name: game.name,
        thumbnail: game.thumbnail,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        'Game Details',
        context: context,
        helpSection: 'game-detail',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      persistentFooterButtons: widget.atCafe
          ? null
          : [iconButtonGroup(context)],
      bottomNavigationBar: widget.atCafe
          ? const AppFooter()
          : const PlaysLoadingIndicator(),
      body: FutureBuilder<Game>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Failed to load game'));
          }
          if (!snapshot.hasData) {
            return const LoadingSpinner();
          }
          return _buildGameDisplay(context, snapshot.data!);
        },
      ),
    );
  }

  Widget _buildGameDisplay(BuildContext context, Game game) {
    final model = Provider.of<AppModel>(context, listen: false);
    // The guides rail pins to the bottom right; the page leaves room under
    // its last section so it can scroll clear of the rail.
    return GameGuidesRailHost(
      gameId: game.id,
      builder: (context, clearance) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: clearance),
        child: Center(
          child: Container(
            width: getScreenWidthPercentageInPixels(
              context,
              ScreenTools.eightyPercentScreen,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDefaultPadding(
                  child: Text(
                    game.name,
                    style: TextStyle(fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                ),
                AppDefaultPadding(
                  child: GameImageWithStats(
                    game: game,
                    showOwn: !widget.atCafe,
                  ),
                ),
                if (!widget.atCafe) ...[
                  GameActionButtons(game: game),
                  // An expansion links back to the games it expands and lists its
                  // siblings; a base game lists its own expansions. Similar games
                  // follow either way.
                  if (game.isExpansion && game.expands.isNotEmpty)
                    ExpansionParentsSection(expansion: game)
                  else if (!game.isExpansion)
                    GameExpansionsSection(baseGame: game),
                  RecommendationsWidget(sourceGame: game, model: model),
                ],
                if (widget.cafeId case final cafeId?)
                  RecommendationsWidget(
                    sourceGame: game,
                    model: model,
                    title: 'Similar Games at This Cafe',
                    find: () => similarGamesAtCafe(
                      cafeId,
                      game.id,
                      fetcher: context.recommendationsFetcher,
                    ),
                    pathTo: (similar) =>
                        r.Router.cafeGamePath(cafeId, similar.gameId),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
