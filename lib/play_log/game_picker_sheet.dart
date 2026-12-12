import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/api/game_search_service.dart';
import 'package:how_many_mobile_meeple/components/lazy_game_thumbnail.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_service.dart';

import 'known_games.dart';

/// Bottom sheet asking which game was played.
///
/// Games the app already knows show at once and narrow as the user types.
/// BGG is only searched when asked, for a game that isn't among them.
/// Returns the chosen game, or null if dismissed.
class GamePickerSheet extends StatefulWidget {
  const GamePickerSheet({super.key});

  static Future<GameRef?> show(BuildContext context) =>
      showModalBottomSheet<GameRef>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => const GamePickerSheet(),
      );

  @override
  State<GamePickerSheet> createState() => _GamePickerSheetState();
}

class _GamePickerSheetState extends State<GamePickerSheet> {
  final TextEditingController _query = TextEditingController();
  List<GameRef> _known = const [];

  /// The BGG search asked for, and the text it was for: results for anything
  /// but the current text are not shown.
  Future<List<GameRef>>? _search;
  String? _searchedFor;

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    _loadSaved();
  }

  /// Favourites and recently viewed games load once a visit; show what they
  /// add when they arrive.
  Future<void> _loadSaved() async {
    await Future.wait([
      FavouritesService.instance(),
      RecentlyViewedService.instance(),
    ]);
    if (mounted) setState(_refreshKnown);
  }

  // Also runs when the model changes, so games still loading turn up.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppModel.of(context);
    _refreshKnown();
  }

  void _refreshKnown() {
    final model = AppModel.of(context, listen: false);
    _known = knownGames(
      viewed: [
        for (final game in RecentlyViewedService.cached?.games ?? const [])
          (id: game.id, name: game.name, thumbnail: game.thumbnail),
      ],
      plays: model.allPlays,
      favourites: [
        for (final game in FavouritesService.cached?.games ?? const [])
          (id: game.id, name: game.name, thumbnail: game.thumbnail),
      ],
      owned: [
        for (final game in model.ownedGames)
          (id: game.id, name: game.name, thumbnail: game.thumbnail),
      ],
    );
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(GameRef game) {
    final model = AppModel.of(context, listen: false);
    Navigator.of(context).pop<GameRef>((
      id: game.id,
      name: game.name,
      thumbnail: game.thumbnail ?? model.thumbnailFor(game.id),
    ));
  }

  void _searchBgg() {
    final query = _query.text.trim();
    if (query.length < GameSearchService.minQueryLength) return;
    setState(() {
      _searchedFor = query;
      _search = GameSearchService.search(query).then(
        (games) => [
          for (final game in games)
            (id: game.id, name: game.name, thumbnail: game.thumbnail),
        ],
      )..ignore(); // A failure shows in the results, not as an uncaught error.
    });
  }

  /// Enter takes an only match, and searches BGG when there is none. With
  /// several it leaves the choice to the user.
  void _submit(List<GameRef> matches) {
    if (matches.length == 1) {
      _pick(matches.single);
    } else if (matches.isEmpty) {
      _searchBgg();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final matches = matchGames(_known, _query.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'What did you play?',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _query,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      hintText: 'Game name',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onSubmitted: (_) => _submit(matches),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildResults(matches)),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(List<GameRef> matches) {
    final query = _query.text.trim();
    final searched = _search != null && _searchedFor == query;
    return CustomScrollView(
      slivers: [
        SliverList.builder(
          itemCount: matches.length,
          itemBuilder: (_, index) => _buildGame(matches[index]),
        ),
        if (searched)
          _buildSearchResults({for (final game in matches) game.id})
        else if (query.length >= GameSearchService.minQueryLength)
          SliverToBoxAdapter(
            child: ListTile(
              leading: const Icon(Icons.travel_explore),
              title: Text('Search BoardGameGeek for "$query"'),
              onTap: _searchBgg,
            ),
          )
        else if (matches.isEmpty)
          _buildMessage(
            query.isEmpty
                ? 'Type the name of the game you played'
                : 'Keep typing to search BoardGameGeek',
          ),
      ],
    );
  }

  /// What BGG found, leaving out the games [shown] already.
  Widget _buildSearchResults(Set<int> shown) {
    return FutureBuilder<List<GameRef>>(
      future: _search,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        if (snapshot.hasError) {
          return SliverToBoxAdapter(
            child: ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text("Couldn't search BoardGameGeek"),
              subtitle: const Text('Tap to try again'),
              onTap: _searchBgg,
            ),
          );
        }
        final found = [
          for (final game in snapshot.data!)
            if (!shown.contains(game.id)) game,
        ];
        if (found.isEmpty) {
          return _buildMessage('No more games found on BoardGameGeek');
        }
        return SliverList.builder(
          itemCount: found.length,
          itemBuilder: (_, index) => _buildGame(found[index]),
        );
      },
    );
  }

  Widget _buildGame(GameRef game) => ListTile(
    key: ValueKey('pick-game-${game.id}'),
    leading: LazyGameThumbnail(gameId: game.id, thumbnail: game.thumbnail),
    title: Text(game.name, maxLines: 2, overflow: TextOverflow.ellipsis),
    onTap: () => _pick(game),
  );

  Widget _buildMessage(String message) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    ),
  );
}
