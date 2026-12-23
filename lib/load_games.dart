import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api/http_retry_client.dart';
import 'api/partial_loads.dart';
import 'app_common.dart';

import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

import 'model/game.dart';
import 'model/owned_expansions.dart';
import 'model/settings.dart';
import 'model/game_sources.dart';
import 'model/games.dart';

class LoadGames {
  static Future<Games> fetchGames(
    GameRequest request, {
    bool acceptPartial = true,
    bool waitForPending = true,
  }) async => (await fetchGamesWithSources(
    request,
    acceptPartial: acceptPartial,
    waitForPending: waitForPending,
  )).games;

  /// Fetches the pool plus a [GameSources] map of each game's origin, built
  /// here because the merged pool keys games by name and loses it. Sources keep
  /// request order so [GameSources] can apply its ranking.
  ///
  /// Without [waitForPending], a source the API has nothing of yet adds
  /// nothing and leaves the pool incomplete, so the sources that are ready
  /// show at once: only for callers that come back for the rest. Without
  /// [acceptPartial], waits until the API has the whole of each source.
  static Future<({Games games, GameSources sources})> fetchGamesWithSources(
    GameRequest request, {
    bool acceptPartial = true,
    bool waitForPending = true,
  }) async {
    Games games = Games(gamesByName: Map<String, Game>());

    final items = request.items.itemList;
    final responses = await Future.wait(
      items.map(
        (item) =>
            _fetchItem(item, request.headers, acceptPartial, waitForPending),
      ),
    );

    final loaded = <({Item item, List<Game> games})>[];
    for (var i = 0; i < items.length; i++) {
      final response = responses[i];
      final loadedGames = PartialLoads.isPending(response)
          ? Games(complete: false)
          : (Games.fromJson(jsonDecode(response.body))
              ..complete = !PartialLoads.isPartial(response));
      games.addGames(loadedGames);
      loaded.add((item: items[i], games: loadedGames.games));
    }

    return (games: games, sources: GameSources.fromSources(loaded));
  }

  /// Fetches the pool for [request], plus the games only expansions seat
  /// (see [expansionSeatedGames]).
  /// [waitForPending] is as for [fetchGamesWithSources].
  static Future<Games> fetchGamesWithExpansionSeats(
    GameRequest request,
    Map<int, List<Game>> ownedExpansionsByBase, {
    Map<int, Game> ownedBaseGames = const {},
    bool waitForPending = true,
  }) async {
    final games = await fetchGames(request, waitForPending: waitForPending);
    final extras = await expansionSeatedGames(
      request,
      games,
      ownedExpansionsByBase,
      ownedBaseGames: ownedBaseGames,
      waitForPending: waitForPending,
    );
    return extras.isEmpty ? games : games.addGames(Games(gamesByName: extras));
  }

  /// The base games, keyed by name, that [games] - fetched for [request] -
  /// lacks but that seat the requested player count thanks to expansions the
  /// primary player owns ([ownedExpansionsByBase], keyed by base game id).
  /// The API filters on a game's own player counts, so these are fetched again
  /// without the player filters - every other filter still applies - and kept
  /// only if the game with its expansions seats the count. No request is made
  /// unless an owned expansion seats the count for a game [games] lacks.
  ///
  /// [ownedBaseGames] - the base games in the primary player's collection, by
  /// id - narrows that further: a base game that seats the count on its own
  /// was left out by another filter, so fetching it again cannot help.
  static Future<Map<String, Game>> expansionSeatedGames(
    GameRequest request,
    Games games,
    Map<int, List<Game>> ownedExpansionsByBase, {
    Map<int, Game> ownedBaseGames = const {},
    bool waitForPending = true,
  }) async {
    final count = int.tryParse(
      request.headers[Settings.filterNumberOfPlayers.header!] ?? '',
    );
    if (count == null || ownedExpansionsByBase.isEmpty) return const {};

    bool mightSeat(int baseId, List<Game> expansions) {
      final base = ownedBaseGames[baseId];
      final seatsAlone = base != null && rangeSeats(base.playerRange, count);
      return !seatsAlone &&
          expansions.any((e) => rangeSeats(e.playerRange, count));
    }

    final present = {for (final g in games.games) g.id};
    final candidates = {
      for (final MapEntry(key: baseId, value: expansions)
          in ownedExpansionsByBase.entries)
        if (!present.contains(baseId) && mightSeat(baseId, expansions)) baseId,
    };
    if (candidates.isEmpty) return const {};

    final unfiltered = Map<String, String>.from(request.headers)
      ..remove(Settings.filterNumberOfPlayers.header)
      ..remove(Settings.filterUsingUserRecommendations.header);
    final everyCount = await fetchGames(
      GameRequest(items: request.items, headers: unfiltered),
      waitForPending: waitForPending,
    );
    return {
      for (final game in everyCount.games)
        if (candidates.contains(game.id) &&
            seatsWithExpansions(game, ownedExpansionsByBase[game.id]!, count))
          game.name: game,
    };
  }

  static Uri _urlOf(Item item) => item.itemType == ItemType.hotList
      ? Uri.parse("${AppCommon.boardGameGeekProxyUrl}/hot")
      : Uri.parse(
          "${AppCommon.boardGameGeekProxyUrl}/${item.itemType.name}/${Uri.encodeComponent(item.name)}",
        );

  /// What [PartialLoads] knows [items] by.
  static Set<String> loadingKeys(List<Item> items) => {
    for (final item in items) HttpRetryClient.loadingKey(_urlOf(item)),
  };

  static Future<http.Response> _fetchItem(
    Item item,
    Map<String, String> headers,
    bool acceptPartial,
    bool waitForPending,
  ) async {
    // The pool shows what's cached so far and comes back for the rest (see
    // the game fetcher in network_content_widget.dart).
    final response = await HttpRetryClient.getWithRetry(
      _urlOf(item),
      headers: headers,
      acceptPartial: acceptPartial,
      waitForPending: waitForPending,
    );

    if (response.statusCode == 200 || PartialLoads.isPending(response)) {
      return response;
    }

    final source = item.itemType == ItemType.hotList
        ? 'trending games'
        : '${item.itemType.name} "${item.name}"';
    throw Exception('Failed to load $source');
  }
}
