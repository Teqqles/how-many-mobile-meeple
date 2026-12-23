import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:how_many_mobile_meeple/api/top_up_loop.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';
import 'package:how_many_mobile_meeple/game_night/game_night_view.dart';
import 'package:how_many_mobile_meeple/guided_flow/step1_select_source.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/load_games.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/game_sources.dart';
import 'package:how_many_mobile_meeple/model/games.dart';
import 'package:how_many_mobile_meeple/model/model.dart';

/// Fetches the game-night pool - the collection with per-game duration filters
/// removed so the evening budget alone governs playtime - and hands it to the
/// [GameNightView] planner. The single-game recommendation cache cannot be
/// reused because that request carries the duration filters this mode drops.
///
/// The same source picker as the one-game flow is available from this page, so
/// sources can be added or changed without leaving Game Night. The pool
/// refetches whenever the sources (or other filters) change.
///
/// Sources still loading from BGG don't hold up the rest: the night is
/// planned from what's ready, under a "more on the way" strip, and the pool
/// is fetched again until complete (see [TopUpLoop]).
class GameNightContent extends StatefulWidget {
  final AppModel model;
  final GameNightPlanner? planner;

  const GameNightContent({super.key, required this.model, this.planner});

  @override
  State<GameNightContent> createState() => _GameNightContentState();
}

class _GameNightContentState extends State<GameNightContent> {
  Future<({Games games, GameSources sources})>? _pool;
  GameRequest? _poolRequest;
  ({Games games, GameSources sources})? _splitFrom;
  ({List<Game> pool, List<Game> expansions})? _split;
  final _topUps = TopUpLoop();

  /// Came back for the rest until [PartialLoads.giveUpAfter] without a game
  /// to show.
  bool _gaveUp = false;

  @override
  void dispose() {
    _topUps.cancel();
    super.dispose();
  }

  Future<({Games games, GameSources sources})> _fetch(GameRequest request) =>
      LoadGames.fetchGamesWithSources(request, waitForPending: false).then((
        fetched,
      ) {
        _comeBackWhilePartial(fetched, request);
        return fetched;
      });

  /// Fetches the pool again while [request] stands and [fetched] is partial
  /// (see [TopUpLoop]). The whole pool comes back each time, so it replaces
  /// the one shown; a failed attempt keeps that one and tries again.
  void _comeBackWhilePartial(
    ({Games games, GameSources sources}) fetched,
    GameRequest request,
  ) {
    _topUps.after(
      complete: fetched.games.complete,
      empty: fetched.games.games.isEmpty,
      onGiveUp: () {
        if (mounted && fetched.games.games.isEmpty) {
          setState(() => _gaveUp = true);
        }
      },
      topUp: () async {
        if (!mounted || request != _poolRequest) return;
        try {
          final more = await LoadGames.fetchGamesWithSources(
            request,
            waitForPending: false,
          );
          if (!mounted || request != _poolRequest) return;
          setState(() {
            _pool = Future.value(more);
          });
          _comeBackWhilePartial(more, request);
        } catch (_) {
          if (mounted) _comeBackWhilePartial(fetched, request);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.model.items.itemList.isEmpty) {
      // Drop the stale pool so re-adding a source triggers a fresh fetch.
      _pool = null;
      _poolRequest = null;
      _topUps.restart();
      return const SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 16),
        child: Step1SelectSource(offerCafes: false),
      );
    }

    final request = widget.model.buildGameNightRequest();
    if (_pool == null || request != _poolRequest) {
      _topUps.restart();
      _gaveUp = false;
      _poolRequest = request;
      _pool = _fetch(request);
    }

    return Column(
      children: [
        _buildSourcesPanel(context),
        const PartialLoadStrip(),
        Expanded(
          child: FutureBuilder<({Games games, GameSources sources})>(
            future: _pool,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _message(
                  context,
                  'Could not load your games. Check your connection and '
                  'try again.',
                );
              }
              final nothingYet =
                  snapshot.hasData &&
                  snapshot.data!.games.games.isEmpty &&
                  !snapshot.data!.games.complete;
              if (_gaveUp && nothingYet) {
                return _message(
                  context,
                  'Could not load your games from BoardGameGeek. Try again '
                  'later.',
                );
              }
              if (!snapshot.hasData || nothingYet) {
                return Center(
                  child: SpinKitCubeGrid(
                    size: 64,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                );
              }
              final split = _splitExpansions(snapshot.data!);
              return GameNightView(
                model: widget.model,
                pool: split.pool,
                expansions: split.expansions,
                sources: snapshot.data!.sources,
                planner: widget.planner,
              );
            },
          ),
        ),
      ],
    );
  }

  /// The fetch split into pool and owned expansions, memoised per fetch so the
  /// view keeps getting the same pool list and only re-plans when the fetch
  /// really changes.
  ({List<Game> pool, List<Game> expansions}) _splitExpansions(
    ({Games games, GameSources sources}) fetched,
  ) {
    if (!identical(fetched, _splitFrom)) {
      _splitFrom = fetched;
      _split = splitOwnedExpansions(fetched.games.games, fetched.sources);
    }
    return _split!;
  }

  Widget _buildSourcesPanel(BuildContext context) {
    final count = widget.model.items.itemList.length;
    return Card(
      margin: const EdgeInsets.fromLTRB(10, 12, 10, 0),
      child: ExpansionTile(
        leading: const Icon(Icons.source),
        title: const Text('Sources'),
        subtitle: Text('$count added - tap to add or change'),
        childrenPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        children: const [Step1SelectSource(offerCafes: false)],
      ),
    );
  }

  Widget _message(BuildContext context, String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}
