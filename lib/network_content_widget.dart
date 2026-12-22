import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';
import 'package:how_many_mobile_meeple/api/top_up_loop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:how_many_mobile_meeple/screen_tools.dart';

import 'package:how_many_mobile_meeple/components/app_default_padding.dart';
import 'package:how_many_mobile_meeple/components/loading_fun_facts.dart';

import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';

import 'model/games.dart';

abstract class NetworkWidget extends StatelessWidget with ScreenTools {
  static const String speedDisclaimer =
      "Waiting for BoardGameGeek to respond - hang tight!";
  static const String pageErrorNoItemsSupplied =
      "You must provide at least one source of games";
  static const String pageErrorOneOrMoreItemsInvalid =
      "One or more of your sources cannot be loaded";

  static String errorForItems(AppModel model) {
    final hasHot = model.items.itemList.any(
      (i) => i.itemType == ItemType.hotList,
    );
    final hasBgg = model.items.itemList.any(
      (i) => i.itemType != ItemType.hotList,
    );
    if (hasHot && !hasBgg) {
      return "Unable to load trending games - BGG may be unavailable";
    } else if (!hasHot && hasBgg) {
      return "One or more of your collections or geeklists cannot be loaded";
    }
    return pageErrorOneOrMoreItemsInvalid;
  }

  static const String pageErrorNoGamesAvailable =
      "Your filters have eliminated all games, try relaxing them to be able to select a game";

  static const String findingGames = "Finding games to play";

  Widget pageErrors(BuildContext context, String error) {
    final iconSize = getScreenWidthPercentageInPixels(
      context,
      ScreenTools.fiftyPercentScreen,
    ).clamp(0.0, 200.0);

    return Center(
      child: Container(
        width: getScreenWidthPercentageInPixels(
          context,
          ScreenTools.fiftyPercentScreen,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            AppDefaultPadding(
              child: Icon(
                Icons.error,
                color: Theme.of(context).colorScheme.error,
                size: iconSize,
              ),
            ),
            Text(
              error,
              style: TextStyle(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget loadingSpinner(BuildContext context) {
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
            AppDefaultPadding(
              child: SpinKitCubeGrid(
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
            ),
            Text(findingGames, style: TextStyle(fontWeight: FontWeight.bold)),
            Text(speedDisclaimer, style: TextStyle(fontSize: 12)),
            const PartialLoadProgress(),
            const BggLoadingNotice(),
            const SizedBox(height: 16),
            const LoadingFunFacts(),
          ],
        ),
      ),
    );
  }

  Widget loadNetworkContent(
    Widget displayWidgetFn(BuildContext context, AppModel model),
  ) {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        if (model.items.isEmpty && !model.hasLoadedPersistedData) {
          return _DataLoader(model: model, child: loadingSpinner(context));
        }
        if (model.items.isEmpty) {
          return _noSourcesMessage(context);
        }
        return _GameFetcher(
          model: model,
          pageErrors: pageErrors,
          loadingSpinner: loadingSpinner,
          pageFrameOutline: pageFrameOutline,
          displayWidgetFn: displayWidgetFn,
        );
      },
    );
  }

  Widget _noSourcesMessage(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.casino_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'No game sources set up yet',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Add a BGG collection or geeklist to get started',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.go('/'),
              icon: const Icon(Icons.home),
              label: const Text('Go to Home'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataLoader extends StatefulWidget {
  final AppModel model;
  final Widget child;

  const _DataLoader({required this.model, required this.child});

  @override
  State<_DataLoader> createState() => _DataLoaderState();
}

class _DataLoaderState extends State<_DataLoader> {
  @override
  void initState() {
    super.initState();
    widget.model.loadStoredData();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Stateful widget that owns the fetch Future so that model notifications
/// (notifyListeners) do not abandon an in-flight request and restart it.
/// A new fetch is started when the cache is stale and no fetch is in progress,
/// or when the request (items + headers) has changed from the one in-flight.
///
/// A pool fetched while some sources are still being gathered shows what's
/// cached so far, under a "more on the way" strip, and is fetched again
/// until complete, merging the newcomers in (see [AppModel.mergeIntoCache]).
class _GameFetcher extends StatefulWidget {
  final AppModel model;
  final Widget Function(BuildContext, String) pageErrors;
  final Widget Function(BuildContext) loadingSpinner;
  final Widget Function(BuildContext, Widget) pageFrameOutline;
  final Widget Function(BuildContext, AppModel) displayWidgetFn;

  const _GameFetcher({
    required this.model,
    required this.pageErrors,
    required this.loadingSpinner,
    required this.pageFrameOutline,
    required this.displayWidgetFn,
  });

  @override
  State<_GameFetcher> createState() => _GameFetcherState();
}

class _GameFetcherState extends State<_GameFetcher> {
  Future<(Games, GameRequest)>? _future;
  bool _fetching = false;
  GameRequest? _inflightRequest;
  final _topUps = TopUpLoop();

  /// Came back for the rest until [PartialLoads.giveUpAfter] without a game
  /// to show.
  bool _gaveUp = false;

  @override
  void dispose() {
    _topUps.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.model.bggCache.isStale()) {
      _startFetch();
    }
  }

  @override
  void didUpdateWidget(_GameFetcher old) {
    super.didUpdateWidget(old);
    final currentRequest = widget.model.buildRequest();
    final cacheIsStale = widget.model.bggCache.isStale();
    final requestChanged =
        _inflightRequest != null && _inflightRequest != currentRequest;

    if ((cacheIsStale && !_fetching) || requestChanged) {
      setState(_startFetch);
    }
  }

  /// Fetches the pool; a [topUp] carries on the current request's
  /// [TopUpLoop] rather than starting it over.
  void _startFetch({bool topUp = false}) {
    final request = widget.model.buildRequest();
    if (!topUp) {
      _topUps.restart();
      _gaveUp = false;
    }
    _fetching = true;
    _inflightRequest = request;
    _future = widget.model.fetchPool(request).then((games) {
      _comeBackWhilePartial(games, request);
      return (games, request);
    });
    _future!.then(
      (_) {
        if (mounted) setState(() => _fetching = false);
      },
      onError: (_) {
        if (mounted) setState(() => _fetching = false);
      },
    );
  }

  /// Comes back for the rest of a partial [games] while [request] stands
  /// (see [TopUpLoop]). A failed attempt tries again: the part already shown
  /// stays.
  void _comeBackWhilePartial(Games games, GameRequest request) {
    _topUps.after(
      complete: games.complete,
      empty: games.games.isEmpty,
      // Whatever shows stays; with nothing, say the source can't be loaded.
      onGiveUp: () {
        if (mounted && widget.model.bggCache.isStale()) {
          setState(() => _gaveUp = true);
        }
      },
      topUp: () async {
        if (!mounted || widget.model.buildRequest() != request) return;
        // Nothing shown yet, so nothing to merge into: fetch afresh instead.
        if (widget.model.bggCache.isStale()) {
          setState(() => _startFetch(topUp: true));
          return;
        }
        try {
          final more = await widget.model.fetchPool(request);
          if (!mounted) return;
          widget.model.mergeIntoCache(more, request);
          _comeBackWhilePartial(more, request);
        } catch (_) {
          if (mounted) _comeBackWhilePartial(games, request);
        }
      },
    );
  }

  /// The page, under the strip while more games are on the way. One shape
  /// either way, so the strip leaving doesn't rebuild the page from scratch.
  Widget _display(BuildContext context) => Column(
    children: [
      const PartialLoadStrip(),
      Expanded(child: widget.displayWidgetFn(context, widget.model)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!widget.model.bggCache.isStale()) {
      return _display(context);
    }
    if (_gaveUp) {
      return widget.pageErrors(
        context,
        NetworkWidget.errorForItems(widget.model),
      );
    }
    return FutureBuilder<(Games, GameRequest)>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          final (games, request) = snapshot.data!;
          // Nothing cached yet but more coming: still loading, not filtered out.
          if (games.games.isEmpty && !games.complete) {
            return widget.pageFrameOutline(
              context,
              widget.loadingSpinner(context),
            );
          }
          if (games.games.isEmpty) {
            return widget.pageErrors(
              context,
              NetworkWidget.pageErrorNoGamesAvailable,
            );
          }
          widget.model.replaceCache(games, request);
          if (!widget.model.bggCache.isStale()) {
            return _display(context);
          }
          return widget.pageFrameOutline(
            context,
            widget.loadingSpinner(context),
          );
        } else if (snapshot.hasError) {
          return widget.pageErrors(
            context,
            NetworkWidget.errorForItems(widget.model),
          );
        }
        return widget.pageFrameOutline(context, widget.loadingSpinner(context));
      },
    );
  }
}
