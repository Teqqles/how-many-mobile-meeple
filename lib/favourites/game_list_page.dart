import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/game_thumbnail.dart';
import 'package:how_many_mobile_meeple/components/list_empty_state.dart';
import 'package:how_many_mobile_meeple/components/owned_expansions_strip.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:provider/provider.dart';

import 'favourite_game.dart';
import 'game_list_service.dart';

class GameListPage extends StatefulWidget {
  final String title;
  final IconData emptyIcon;
  final String emptyTitle;
  final String emptyDescription;
  final Future<GameListService> Function() serviceFactory;

  const GameListPage({
    super.key,
    required this.title,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.emptyDescription,
    required this.serviceFactory,
  });

  @override
  State<GameListPage> createState() => _GameListPageState();
}

class _GameListPageState extends State<GameListPage>
    with AppPage, FoldedExpansions {
  @override
  String get expansionsKeyPrefix => 'game-list';

  GameListService? _service;

  /// Games whose owned expansions are unfolded under their tile.

  @override
  void initState() {
    super.initState();
    _loadService();
  }

  Future<void> _loadService() async {
    final service = await widget.serviceFactory();
    service.addListener(_onChanged);
    setState(() => _service = service);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service?.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        widget.title,
        context: context,
        helpSection: 'favourites',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const AppFooter(),
      body: _service == null
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final games = _service!.games;
    if (games.isEmpty) {
      return ListEmptyState(
        icon: widget.emptyIcon,
        title: widget.emptyTitle,
        description: widget.emptyDescription,
      );
    }

    // Rebuilds the list only when the owned expansions change, not on every
    // model notification.
    final expansionsByBase = context.select(
      (AppModel model) => model.ownedExpansionsByBase,
    );
    return ListView.builder(
      itemCount: games.length,
      itemBuilder: (context, index) {
        final game = games[index];
        return Dismissible(
          key: ValueKey(game.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            color: Theme.of(context).colorScheme.error,
            child: const Icon(Icons.delete, color: Colors.white),
          ),
          onDismissed: (_) => _service!.remove(game.id),
          child: _buildGameTileWithExpansions(
            context,
            game,
            index,
            expansionsByBase[game.id] ?? const [],
          ),
        );
      },
    );
  }

  /// The game's tile, with the primary player's owned expansions for it folded
  /// underneath behind a toggle in the tile.
  Widget _buildGameTileWithExpansions(
    BuildContext context,
    FavouriteGame game,
    int index,
    List<Game> expansions,
  ) {
    return withUnfoldedExpansions(
      _buildGameTile(context, game, index, expansions.length),
      baseId: game.id,
      baseName: game.name,
      expansions: expansions,
    );
  }

  Widget _buildGameTile(
    BuildContext context,
    FavouriteGame game,
    int index,
    int expansionCount,
  ) {
    final isEven = index % 2 == 0;
    return Material(
      color: isEven
          ? Colors.transparent
          : Theme.of(context).colorScheme.primary.withAlpha(8),
      child: ListTile(
        leading: GameThumbnail(thumbnail: game.thumbnail),
        title: Text(game.name),
        subtitle: expansionCount == 0
            ? null
            : Align(
                alignment: Alignment.centerLeft,
                child: expansionsFoldToggle(game.id, expansionCount),
              ),
        trailing: IconButton(
          icon: Icon(
            Icons.remove_circle_outline,
            color: Theme.of(context).colorScheme.error,
          ),
          tooltip: 'Remove',
          onPressed: () => _service!.remove(game.id),
        ),
        onTap: () => context.push(
          '${r.Router.gameDetailRoute}/${game.name.replaceAll(' ', '+')}/${game.id}',
        ),
      ),
    );
  }
}
