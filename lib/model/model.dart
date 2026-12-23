import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:how_many_mobile_meeple/api/collection_analytics_service.dart';
import 'package:how_many_mobile_meeple/api/game_detail_service.dart';
import 'package:how_many_mobile_meeple/model/collection_analytics.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/model/filter_seeder.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/duplicate_plays.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/play_log/player_suggestions.dart';
import 'package:how_many_mobile_meeple/play_log/player_usernames.dart';
import 'package:how_many_mobile_meeple/platform/web/url_fragment_extractor.dart';
import 'package:how_many_mobile_meeple/storage/preferences_history_interface.dart';
import 'package:how_many_mobile_meeple/storage/storage_factory.dart';
import 'package:how_many_mobile_meeple/storage/stored_preferences.dart';
import 'package:how_many_mobile_meeple/util/retry_scheduler.dart';
import 'package:provider/provider.dart';
import 'package:how_many_mobile_meeple/model/setting.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:how_many_mobile_meeple/model/app_preferences.dart';
import 'package:how_many_mobile_meeple/model/bgg_cache.dart';
import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

import '../api/prefetch_service.dart';
import '../app_common.dart';
import '../load_games.dart';
import 'game_play.dart';
import 'play_features.dart';
import 'owned_expansions.dart';
import 'collection_snapshot.dart';
import 'game_lookups.dart';
import 'game.dart';
import 'games.dart';
import 'items.dart';

class AppModel extends ChangeNotifier {
  static AppModel of(BuildContext context, {bool listen = true}) =>
      Provider.of<AppModel>(context, listen: listen);

  static int _defaultCacheDurationInMinutes = 30;
  static int _unsetCacheDurationInMinutes = -1;

  bool hasLoadedPersistedData = false;
  bool pageRefreshed = false;
  bool _urlConsumed = false;

  String? title;

  final PreferencesHistoryInterface _preferencesHistory;

  Items _items = Items([]);
  BggCache _bggCache = BggCache(Games(), _unsetCacheDurationInMinutes);
  StoredPreferences? _store;
  List<AppPreferences>? _cachedPreferences;

  String? _primaryPlayer;
  Map<int, PlayData> _playsData = {};
  bool _playsLoaded = false;
  bool _playsComplete = true;
  Set<int> _collectionGameIds = {};
  Set<int> _ownedExpansionIds = {};
  Map<int, List<Game>> _ownedExpansionsByBase = {};
  Map<int, Game> _collectionBaseGames = {};
  Map<int, String> _collectionThumbnails = {};
  Map<int, int> _collectionMinPlaytimes = {};

  /// Thumbnails looked up for played games outside the collection, as their
  /// rows come on screen. Kept across player changes and reloads: a game's
  /// thumbnail is the same for everyone. Notifies on its own, so an arrival
  /// rebuilds the thumbnails waiting on it, not every page on this model.
  final GameLookups<String> thumbnailLookups;

  /// Minimum playtimes looked up for played games outside the collection,
  /// to estimate plays logged without a length. Kept like [thumbnailLookups].
  final GameLookups<int> minPlaytimeLookups;
  PlayLogService? _playLog;
  bool _disposed = false;

  late Settings _settings;
  Orientation? screenOrientation;

  Items get items => _items;

  BggCache get bggCache => _bggCache;

  Settings get settings => _settings;

  String? get primaryPlayer => _primaryPlayer;

  set primaryPlayer(String? value) => _switchPrimaryPlayer(value);

  /// Every change of primary player comes through here: the last player's
  /// plays and collection go, so nothing shows them under the new name.
  /// The new player's plays start loading at once: what shows only with
  /// plays (Year in Review in the drawer, say) waits on them.
  void _switchPrimaryPlayer(String? value) {
    if (_primaryPlayer == value) return;
    _playsRetry.cancel();
    _primaryPlayer = value;
    _playsLoaded = false;
    _playsComplete = true;
    _playsData = {};
    _collectionGameIds = {};
    _ownedExpansionIds = {};
    _ownedExpansionsByBase = {};
    _collectionBaseGames = {};
    _collectionThumbnails = {};
    _collectionMinPlaytimes = {};
    _persistPrimaryPlayer();
    notifyListeners();
    // Nothing awaits this load; a failure leaves the plays unloaded, for
    // the next page that wants them to try again.
    if (value != null) unawaited(loadPlays().catchError((_) {}));
  }

  Map<int, PlayData> get playsData => _playsData;

  bool get playsLoaded => _playsLoaded;

  /// False while the loaded plays are only part of the primary player's
  /// history, BGG still handing over the rest (they reload until complete).
  bool get playsComplete => _playsComplete;

  /// The set of game ids in the primary player's collection, as loaded
  /// alongside their plays. Empty until [loadPlays] has run.
  Set<int> get collectionGameIds => _collectionGameIds;

  /// The ids of the expansions the primary player owns, loaded with their
  /// collection but kept apart from [collectionGameIds] so collection stats
  /// still count base games only. Empty until [loadPlays] has run.
  Set<int> get ownedExpansionIds => _ownedExpansionIds;

  /// The expansions the primary player owns for the base game [baseId], by
  /// name. Empty when they own none, or until [loadPlays] has run.
  List<Game> ownedExpansionsFor(int baseId) =>
      _ownedExpansionsByBase[baseId] ?? const [];

  /// Every base game the primary player owns expansions for, with them.
  Map<int, List<Game>> get ownedExpansionsByBase => _ownedExpansionsByBase;

  /// The names of the base games in the primary player's collection, by id.
  /// Empty until [loadPlays] has run.
  Map<int, String> get collectionGameNames => {
    for (final game in _collectionBaseGames.values) game.id: game.name,
  };

  /// Fetches the pool for [request], with the base games that only the
  /// primary player's owned expansions seat at its player count added (see
  /// LoadGames.expansionSeatedGames).
  /// A source the API has nothing of yet doesn't hold up the rest: the pool
  /// comes back incomplete, for the caller to come back for it.
  Future<Games> fetchPool(GameRequest request) =>
      LoadGames.fetchGamesWithExpansionSeats(
        request,
        _ownedExpansionsByBase,
        ownedBaseGames: _collectionBaseGames,
        waitForPending: false,
      );

  @visibleForTesting
  void setPlaysForTest({
    required Map<int, PlayData> playsData,
    required Set<int> collectionGameIds,
    List<Game> ownedExpansions = const [],
    List<Game> collectionBaseGames = const [],
    bool loaded = true,
    bool complete = true,
  }) {
    _playsComplete = complete;
    _collectionBaseGames = {for (final g in collectionBaseGames) g.id: g};
    _playsData = playsData;
    _collectionGameIds = collectionGameIds;
    _ownedExpansionIds = {for (final e in ownedExpansions) e.id};
    _ownedExpansionsByBase = groupExpansionsByBase(ownedExpansions);
    _playsLoaded = loaded;
    notifyListeners();
  }

  /// The primary player's real name as recorded on their BGG plays, if any
  /// play lists them by [_primaryPlayer] as its username. Falls back to the
  /// username so callers always have something to show.
  String? get primaryPlayerName => switch (_primaryPlayer) {
    final username? => realNameIn(_playsData, username),
    null => null,
  };

  /// [username]'s real name as recorded on their BGG [playsData], else the
  /// username.
  static String realNameIn(Map<int, PlayData> playsData, String username) {
    final lower = username.toLowerCase();
    for (final data in playsData.values) {
      for (final play in data.plays) {
        for (final player in play.players) {
          if (player.username.toLowerCase() == lower &&
              player.name.isNotEmpty) {
            return player.name;
          }
        }
      }
    }
    return username;
  }

  /// Whether [username] names the primary player, ignoring case as BGG does.
  bool isPrimaryPlayer(String? username) =>
      username != null &&
      username.toLowerCase() == _primaryPlayer?.toLowerCase();

  /// Thumbnail URL for a game if we have it - from the collection, or looked
  /// up by [thumbnailLookups] - else null.
  String? thumbnailFor(int gameId) =>
      _collectionThumbnails[gameId] ?? thumbnailLookups[gameId];

  /// Everything the primary player owns: base games and expansions, each
  /// once. Empty until [loadPlays] has run.
  Iterable<Game> get ownedGames => {
    for (final game in _collectionBaseGames.values) game.id: game,
    for (final expansions in _ownedExpansionsByBase.values)
      for (final expansion in expansions) expansion.id: expansion,
  }.values;

  /// A game's minimum playtime in minutes if we have it - from the
  /// collection, or looked up by [minPlaytimeLookups] - else null.
  int? minPlaytimeFor(int gameId) =>
      _collectionMinPlaytimes[gameId] ?? minPlaytimeLookups[gameId];

  /// Every individual play loaded from BGG, flattened across games and paired
  /// with the game it belongs to. Aggregated-only games contribute nothing.
  List<BggPlayRecord> get bggPlays => [
    for (final data in _playsData.values)
      for (final play in data.plays)
        BggPlayRecord(
          gameId: data.gameId,
          gameName: data.gameName,
          thumbnail: _collectionThumbnails[data.gameId],
          play: play,
        ),
  ];

  /// The BGG username of the player called [name], where plays give just one.
  String? bggUsernameOf(String name) {
    final key = (_playsData, _playLog, _playLogVersion, _primaryPlayer);
    if (key != _usernamesKey) {
      _usernames = usernamesByName(
        bggPlays: [for (final record in bggPlays) record.play],
        logged: _playLog?.entries ?? const [],
        primaryPlayer: _primaryPlayer,
      );
      _usernamesKey = key;
    }
    return _usernames[name.trim().toLowerCase()];
  }

  Map<String, String> _usernames = const {};
  Object? _usernamesKey;

  /// Plays logged here that BGG has too, as the logged play's id by BGG play
  /// id. Wherever the two are put together, these count once.
  Map<int, String> get loggedIdsByBggPlayId => _duplicates.ids;

  ({Map<int, String> ids, Map<int, int> countByGame}) get _duplicates {
    final key = (_playsData, _playLog, _playLogVersion);
    if (key != _duplicatesKey) {
      final plays = bggPlays;
      final ids = loggedIdsByBggPlay(_playLog?.entries ?? const [], plays);
      final countByGame = <int, int>{};
      for (final record in plays) {
        if (!ids.containsKey(record.play.playId)) continue;
        countByGame.update(record.gameId, (n) => n + 1, ifAbsent: () => 1);
      }
      _duplicatesCache = (ids: ids, countByGame: countByGame);
      _duplicatesKey = key;
    }
    return _duplicatesCache;
  }

  ({Map<int, String> ids, Map<int, int> countByGame}) _duplicatesCache = const (
    ids: {},
    countByGame: {},
  );
  Object? _duplicatesKey;

  /// Every play the primary player has made, as summaries see them: each
  /// individual BGG play plus each play logged here, unordered, with a play
  /// found in both taken from here. The primary
  /// player is left out of each play's opponents, matched by BGG username or
  /// by the real name their plays record.
  ///
  /// Built once and reused until the plays, collection, player or play log
  /// change: pages, banners and the drawer all read it on every build.
  List<GamePlay> get allPlays {
    final key = (
      _playsData,
      _collectionThumbnails,
      _primaryPlayer,
      _playLog,
      _playLogVersion,
    );
    if (key != _allPlaysKey) {
      _allPlays = List.unmodifiable(_buildAllPlays());
      _allPlaysKey = key;
    }
    return _allPlays;
  }

  /// The people the primary player plays with, most regular lately first, from both
  /// BGG plays and plays logged here. The primary player comes last, so they
  /// can be put back on a play they were left off.
  List<String> get regularPlayerNames {
    final plays = allPlays;
    if (!identical(plays, _regularPlayersFor)) {
      _regularPlayerNames = List.unmodifiable([
        ...regularPlayers(plays, now: DateTime.now()),
        ?primaryPlayerName,
      ]);
      _regularPlayersFor = plays;
    }
    return _regularPlayerNames;
  }

  List<String> _regularPlayerNames = const [];
  List<GamePlay>? _regularPlayersFor;

  List<GamePlay> _allPlays = const [];
  Object? _allPlaysKey;
  int _playLogVersion = 0;

  List<GamePlay> _buildAllPlays() {
    final isSelf = _selfMatcher(_playsData, _primaryPlayer);
    return [
      ...bggGamePlays(
        _playsData,
        username: _primaryPlayer,
        thumbnails: _collectionThumbnails,
        isSelf: isSelf,
        without: loggedIdsByBggPlayId.keys.toSet(),
      ),
      for (final entry in _playLog?.entries ?? const <PlayLogEntry>[])
        GamePlay(
          gameId: entry.gameId,
          name: entry.name,
          thumbnail: entry.thumbnail,
          date: entry.playedAt,
          minutes: entry.minutes ?? 0,
          opponents: [
            for (final player in entry.players)
              if (!player.isUser(isSelf)) player.name,
          ],
        ),
    ];
  }

  /// [playsData] as summaries see it: one [GamePlay] per individual BGG
  /// play, leaving [username] - by username or real name - out of the
  /// opponents. Thumbnails come from [thumbnails] where known. [isSelf]
  /// saves working out who [username] is when the caller already has.
  /// Plays with an id in [without] are left out.
  static List<GamePlay> bggGamePlays(
    Map<int, PlayData> playsData, {
    required String? username,
    Map<int, String> thumbnails = const {},
    bool Function(String)? isSelf,
    Set<int> without = const {},
  }) {
    final self = isSelf ?? _selfMatcher(playsData, username);
    return [
      for (final data in playsData.values)
        for (final play in data.plays)
          if (!without.contains(play.playId))
            GamePlay(
              gameId: data.gameId,
              name: data.gameName,
              thumbnail: thumbnails[data.gameId],
              date: play.date,
              minutes: play.length,
              opponents: [
                for (final player in play.players)
                  if (!self(player.username) && !self(player.name)) player.name,
              ],
            ),
    ];
  }

  /// Whether a player name or username is the primary player's. Reads
  /// through their plays, so get it once for many names.
  bool Function(String) get primaryPlayerMatcher =>
      _selfMatcher(_playsData, _primaryPlayer);

  /// Whether a player name or username is [username] or their real name;
  /// never, without a username.
  static bool Function(String) _selfMatcher(
    Map<int, PlayData> playsData,
    String? username,
  ) {
    if (username == null) return (_) => false;
    final self = {
      username.toLowerCase(),
      realNameIn(playsData, username).toLowerCase(),
    };
    return (name) => self.contains(name.toLowerCase());
  }

  /// Attaches the local play log so locally logged plays are counted alongside
  /// the plays fetched from BGG. Listens for changes so counts update live.
  ///
  /// Safe to call after disposal: the play log loads asynchronously, so the
  /// model may already be torn down (hot restart, fast rebuild) when it lands.
  void attachPlayLog(PlayLogService playLog) {
    if (_disposed || identical(_playLog, playLog)) return;
    _playLog?.removeListener(_onPlayLogChanged);
    _playLog = playLog;
    _playLog!.addListener(_onPlayLogChanged);
    notifyListeners();
  }

  void _onPlayLogChanged() {
    if (_disposed) return;
    _playLogVersion++;
    notifyListeners();
  }

  /// Total plays for a game: BGG-reported plays plus any logged locally that
  /// BGG doesn't have.
  int getPlayCount(int gameId) {
    final remote = _playsData[gameId]?.totalPlays ?? 0;
    final local = _playLog?.playCount(gameId) ?? 0;
    return remote + local - (_duplicates.countByGame[gameId] ?? 0);
  }

  bool isUnplayed(int gameId) => getPlayCount(gameId) == 0;

  /// Whether the user tracks their plays (see [Settings.trackPlays]).
  bool get trackPlays => _settings.setting(Settings.trackPlays.name).getBool();

  /// Turns play tracking on or off, at once. Off drops the plays loaded and
  /// stops fetching them; on fetches them again.
  Future<void> setTrackPlays(bool value) async {
    final setting = _settings.setting(Settings.trackPlays.name)
      ..value = value
      ..enabled = true;
    _settings.updateSetting(setting);
    _playsRetry.cancel();
    if (value) {
      _playsLoaded = false;
    } else {
      _playsData = {};
      _playsComplete = true;
    }
    notifyListeners();
    await updateStore();
    if (value && _primaryPlayer != null) {
      unawaited(loadPlays().catchError((_) {}));
    }
  }

  /// Whether the play-based parts of the app show: play tracking is on and
  /// something was played in the last 12 months (see [PlayFeatures]). Hidden
  /// until plays have loaded, BGG's or those logged here.
  bool get showPlayFeatures => trackPlays && _hasRecentPlays;

  bool get _hasRecentPlays {
    final plays = allPlays;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!identical(plays, _recentPlaysFor) || today != _recentPlaysOn) {
      _recentPlays = PlayFeatures.hasRecentPlays(plays, now);
      _recentPlaysFor = plays;
      _recentPlaysOn = today;
    }
    return _recentPlays;
  }

  bool _recentPlays = false;
  List<GamePlay>? _recentPlaysFor;
  DateTime? _recentPlaysOn;

  /// Whether play counts show beside games: play features show and the
  /// primary player's plays have loaded, so a count of 0 means unplayed.
  bool get showPlayCounts => showPlayFeatures && _playsLoaded;

  /// Whether lists keep to unplayed games: the "Unplayed only" filter is on
  /// and play features show. Hidden, the filter is left alone but ignored.
  bool get unplayedOnly {
    final setting = _settings.setting(Settings.filterShelfOfShameOnly.name);
    return showPlayCounts && setting.enabled && setting.getBool();
  }

  bool isInCollection(int gameId) => _collectionGameIds.contains(gameId);

  Future<void>? _loadPlaysInFlight;

  /// Whose plays [_loadPlaysInFlight] is loading.
  String? _loadingPlaysFor;
  final RetryScheduler _playsRetry = RetryScheduler();

  /// How long after a failed plays load to try again, so what waits on plays
  /// (Year in Review in the drawer, say) still turns up later in the visit.
  static const playsRetryAfterFailure = Duration(seconds: 60);

  String? _analyticsSeededFor;
  String? _analyticsSeedTarget;
  bool _analyticsSeedInFlight = false;
  int _analyticsSeedAttempts = 0;
  final RetryScheduler _analyticsRetry = RetryScheduler();

  CollectionAnalytics? _collectionAnalytics;

  /// Latest collection analytics once fetched, or null while not-ready/failed.
  /// Drives quick-filter enhancements that degrade gracefully when absent.
  CollectionAnalytics? get collectionAnalytics => _collectionAnalytics;

  CollectionSummary? get collectionSummary => _collectionAnalytics?.summary;

  List<MechanicCount> get topMechanics =>
      _collectionAnalytics?.topMechanics ?? const [];

  List<PlayerCountCoverage> get playerCountCoverage =>
      _collectionAnalytics?.playerCountCoverage ?? const [];

  List<DistributionBucket> get complexityDistribution =>
      _collectionAnalytics?.complexityDistribution ?? const [];

  List<DistributionBucket> get playtimeDistribution =>
      _collectionAnalytics?.playtimeDistribution ?? const [];

  @visibleForTesting
  void setCollectionAnalyticsForTest(CollectionAnalytics? analytics) {
    _collectionAnalytics = analytics;
    notifyListeners();
  }

  @visibleForTesting
  void setGamesForTest(Games games) {
    _bggCache = BggCache(games, _defaultCacheDurationInMinutes);
    notifyListeners();
  }

  static const int _maxAnalyticsSeedAttempts = 5;

  /// Base retry delay (seconds), scaled by attempt for linear backoff.
  /// Overridable so tests drive retries without real waits.
  @visibleForTesting
  static int analyticsRetryDelaySeconds = 3;

  /// Completes when the latest seed attempt finishes. Test seam.
  @visibleForTesting
  Future<void>? analyticsSeedFuture;

  /// Loads the primary player's plays and collection. A load already under
  /// way for the same player is shared; one for a previous primary player
  /// is left to finish unheard.
  Future<void> loadPlays() {
    final player = _primaryPlayer;
    if (player == null) return Future.value();
    analyticsSeedFuture = _seedFiltersFromAnalytics(player);
    if (_loadPlaysInFlight case final loading?
        when _loadingPlaysFor == player) {
      return loading;
    }
    _loadingPlaysFor = player;
    return _loadPlaysInFlight = _doLoadPlays(player);
  }

  // Analytics compute async; early requests can be not-ready (non-200, or an
  // empty 200). Retry (bounded), marking seeded only once usable data arrives.
  Future<void> _seedFiltersFromAnalytics(String username) async {
    if (_analyticsSeededFor == username) return;
    if (username != _analyticsSeedTarget) {
      _analyticsSeedTarget = username;
      _analyticsSeedAttempts = 0;
      _analyticsRetry.cancel();
    } else if (_analyticsSeedInFlight || _analyticsRetry.isActive) {
      return;
    }
    _analyticsSeedInFlight = true;
    try {
      final result = await CollectionAnalyticsService.fetch(username);
      if (_disposed) return;
      final analytics = result.analytics;
      if (analytics != null && analytics.hasData) {
        _analyticsSeededFor = username;
        _collectionAnalytics = analytics;
        _analyticsRetry.cancel();
        FilterSeeder.seed(analytics, _settings);
        notifyListeners();
        return;
      }
      if (result.retryable) _scheduleAnalyticsSeedRetry(username);
    } finally {
      _analyticsSeedInFlight = false;
    }
  }

  void _scheduleAnalyticsSeedRetry(String username) {
    if (_analyticsSeedAttempts >= _maxAnalyticsSeedAttempts) return;
    _analyticsSeedAttempts++;
    _analyticsRetry.schedule(
      Duration(seconds: analyticsRetryDelaySeconds * _analyticsSeedAttempts),
      () {
        if (_disposed || _analyticsSeededFor == username) return;
        analyticsSeedFuture = _seedFiltersFromAnalytics(username);
      },
    );
  }

  Future<void> _doLoadPlays(String player) async {
    try {
      // The collection was warmed when it was added as a source; this
      // readies the plays for next time without holding up this load.
      unawaited(PrefetchService.warmPlayer(player));
      // Without play tracking, no plays are fetched: the collection still is.
      final results = await Future.wait([
        trackPlays
            ? PlaysService.fetchPlays(player)
            : Future.value(PlaysResult(plays: {}, complete: true)),
        fetchCollection(player, acceptPartial: true),
      ]);
      // Switched player while this loaded: theirs is loading instead.
      if (player != _primaryPlayer) return;
      final playsResult = results[0] as PlaysResult;
      final fetched = results[1] as ({List<dynamic> items, bool complete});
      final collection = CollectionSnapshot.fromJson(fetched.items);
      _playsData = playsResult.plays;
      _playsComplete = playsResult.complete;
      _collectionGameIds = collection.baseGameIds;
      _ownedExpansionIds = {for (final e in collection.expansions) e.id};
      _collectionBaseGames = collection.baseGames;
      _ownedExpansionsByBase = groupExpansionsByBase(collection.expansions);
      unawaited(_topUpCacheForExpansionSeats());
      _collectionThumbnails = collection.thumbnails;
      _collectionMinPlaytimes = collection.minPlaytimes;
      _playsLoaded = true;
      notifyListeners();

      // Either still being gathered: load both again for the rest.
      if (!playsResult.complete) {
        _schedulePlaysRetry(playsResult.retryAfterSeconds);
      } else if (!fetched.complete) {
        _schedulePlaysRetry(PartialLoads.instance.retryAfter.inSeconds);
      }
    } catch (error) {
      // Nothing else asks again before the next page that wants plays: after
      // an outage (a 5xx, or no answer at all) try again in a while, so the
      // drawer and banners catch up regardless.
      final transient = switch (error) {
        PlaysLoadException() => error.isTransient,
        http.ClientException() || TimeoutException() => true,
        _ => false,
      };
      if (transient && player == _primaryPlayer && !_disposed) {
        _playsRetry.schedule(
          playsRetryAfterFailure,
          () => loadPlays().catchError((_) {}),
        );
      }
      rethrow;
    } finally {
      if (_loadingPlaysFor == player) {
        _loadPlaysInFlight = null;
        _loadingPlaysFor = null;
      }
    }
  }

  /// Adds to the cached pool the games that only the owned expansions just
  /// loaded seat at the filtered player count (see
  /// LoadGames.expansionSeatedGames). Merged in place rather than refetched,
  /// so a random pick on screen stays put. A stale cache is left alone: its
  /// next fetch includes them. A failed top-up is dropped - the pool is still
  /// right for the games' own player counts.
  Future<void> _topUpCacheForExpansionSeats() async {
    if (_ownedExpansionsByBase.isEmpty || _bggCache.isStale()) return;
    final request = buildRequest();
    final cache = _bggCache;
    try {
      final extras = await LoadGames.expansionSeatedGames(
        request,
        cache.games,
        _ownedExpansionsByBase,
        ownedBaseGames: _collectionBaseGames,
      );
      if (extras.isEmpty || _disposed) return;
      if (!identical(cache, _bggCache) || request != buildRequest()) return;
      cache.addGames(extras);
      notifyListeners();
    } catch (error) {
      debugPrint('Expansion seat top-up failed: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _playsRetry.cancel();
    thumbnailLookups.dispose();
    minPlaytimeLookups.dispose();
    _analyticsRetry.cancel();
    // Flush any pending debounced write so a change made just before the user
    // navigates away is not lost.
    if (_storeDebounceTimer?.isActive ?? false) {
      _flushStore();
    }
    _playLog?.removeListener(_onPlayLogChanged);
    super.dispose();
  }

  void _schedulePlaysRetry(int delaySeconds) {
    final seconds = delaySeconds > 0 ? delaySeconds : 30;
    _playsRetry.schedule(Duration(seconds: seconds), () {
      PlaysService.clearCache();
      loadPlays();
    });
  }

  /// [username]'s collection as the API's raw JSON, expansions included and
  /// flagged; empty when it can't be loaded. With [acceptPartial], the part
  /// cached so far while the API gathers the rest, marked incomplete.
  static Future<({List<dynamic> items, bool complete})> fetchCollection(
    String username, {
    bool acceptPartial = false,
  }) async {
    final url = Uri.parse(
      '${AppCommon.boardGameGeekProxyUrl}/collection/${Uri.encodeComponent(username)}',
    );
    // Expansions come too, flagged and with the base games they expand, so the
    // primary player's owned expansions can be ticked on a game's expansion
    // list and folded under their base games.
    final headers = {
      Settings.fieldsToReturnFromApi.header!:
          '${Settings.fieldsToReturnFromApi.value},expansion,expands',
      Settings.filterIncludesExpansions.header!: 'true',
    };
    final response = await HttpRetryClient.getWithRetry(
      url,
      headers: headers,
      acceptPartial: acceptPartial,
    );
    if (response.statusCode == 200) {
      return (
        items: jsonDecode(response.body) as List<dynamic>,
        complete: !PartialLoads.isPartial(response),
      );
    }
    return (items: const <dynamic>[], complete: true);
  }

  Future<void> _persistPrimaryPlayer() async {
    final prefs = await SharedPreferences.getInstance();
    if (_primaryPlayer != null) {
      await prefs.setString('primary_player', _primaryPlayer!);
    } else {
      await prefs.remove('primary_player');
    }
  }

  SortOrder sortDirection = SortOrder.Desc;

  SortableGameField sortGameField = SortableGameField.rating;

  final UrlFragmentExtractor _extractor;

  AppModel({
    PreferencesHistoryInterface? preferencesHistory,
    UrlFragmentExtractor? urlExtractor,
    GameLookup<String>? lookUpThumbnail,
    LookupStore<String>? thumbnailStore,
    GameLookup<int>? lookUpMinPlaytime,
    LookupStore<int>? minPlaytimeStore,
  }) : _preferencesHistory =
           preferencesHistory ?? StorageFactory.getPreferencesHistory(),
       _extractor = urlExtractor ?? UrlFragmentExtractor(Uri.base),
       minPlaytimeLookups = GameLookups<int>(
         lookUpMinPlaytime ?? GameDetailService.fetchMinPlaytime,
         store:
             minPlaytimeStore ??
             const PrefsLookupStore<int>('looked_up_min_playtimes'),
       ),
       thumbnailLookups = GameLookups<String>(
         lookUpThumbnail ?? GameDetailService.fetchThumbnail,
         store:
             thumbnailStore ??
             const PrefsLookupStore<String>('looked_up_thumbnails'),
       ) {
    _settings = Settings.defaultSettings();
  }

  Future<void> refreshFromUrl() async {
    await _consumeUrlModel();
  }

  /// Applies items and settings encoded in the URL fragment, if any, exactly
  /// once. Safe to call from any entry point (home pages or a deep-linked
  /// list/random/detail page) and idempotent thereafter.
  Future<void> _consumeUrlModel() async {
    if (_urlConsumed) return;
    if (!_extractor.containsModel()) return;
    _urlConsumed = true;
    await _applyUrlModel(_extractor);
  }

  /// Applies the model (collection + settings) encoded in a freshly navigated
  /// route's URL.
  ///
  /// A deep link opened in an already-running app is a browser URL change, not
  /// a reload: Flutter pushes it as a new route rather than rebuilding from
  /// [Uri.base], so the construction-time [_extractor] and the one-shot
  /// [_urlConsumed] guard never see it. The home page hands us the route name
  /// once per mount (a browser URL change pushes a fresh home page) so the
  /// shared collection and lineup always load - even when re-visiting a link.
  /// Because it runs once per navigation, not per rebuild, it does not clobber
  /// edits the user makes while a link is open.
  Future<void> applyRouteUrl(String? routeName) async {
    if (routeName == null) return;
    final extractor = UrlFragmentExtractor.fromLocation(routeName);
    if (!extractor.containsModel()) return;
    _urlConsumed = true;
    await _applyUrlModel(extractor);
    notifyListeners();
  }

  Future<void> _applyUrlModel(UrlFragmentExtractor extractor) async {
    await _deferPastCurrentBuild();
    await replaceItems(extractor.extractItems());
    var extractedSettings = extractor.extractSettings();
    extractedSettings = _rebuildUrlMechanics(extractedSettings);
    if (_settings != extractedSettings) {
      _settings.updateAllSettings(extractedSettings);
      invalidateCache();
    }
  }

  /// The bootstrap methods run inside a widget build (the home pages call them
  /// from a Consumer builder), so the notifyListeners() that follows would
  /// otherwise fire during that build. Yielding to a microtask lets the current
  /// build complete first.
  Future<void> _deferPastCurrentBuild() => Future<void>.microtask(() {});

  Settings _rebuildUrlMechanics(Settings extractedSettings) {
    final mechanicsSetting = extractedSettings.setting(
      Settings.filterMechanics.name,
    );
    mechanicsSetting.value = mechanicsSetting.getList();
    return extractedSettings;
  }

  void toggleSortDirection() {
    sortDirection = sortDirection == SortOrder.Asc
        ? SortOrder.Desc
        : SortOrder.Asc;
  }

  Future<void> addItem(Item item) async {
    _items.itemList.add(item);
    final establishedPrimary =
        item.itemType == ItemType.collection && _primaryPlayer == null;
    if (establishedPrimary) _switchPrimaryPlayer(item.name);
    invalidateCache();
    await updateStore();
    // New primary player: seed filter defaults now, not on the next refresh.
    // Plays load separately via PlaysLoadingIndicator.
    if (establishedPrimary) {
      analyticsSeedFuture = _seedFiltersFromAnalytics(item.name);
    }
  }

  Future<void> replaceItems(Items items) async {
    if (items == _items) {
      return;
    }
    _items = items;
    _reconcilePrimaryPlayer();
    invalidateCache();
    await updateStore();
  }

  /// Keeps [primaryPlayer] consistent with the current collection items after
  /// the item list is swapped wholesale (e.g. following a shared permalink or
  /// searching a different collection). If the existing primary player is no
  /// longer among the collections, it falls back to the first collection in
  /// the new list, or null when none remain. Going through the setter clears
  /// the stale plays/collection data and reloads for the new player.
  void _reconcilePrimaryPlayer() {
    final collections = _items.itemList
        .where((i) => i.itemType == ItemType.collection)
        .toList();
    final stillPresent =
        _primaryPlayer != null &&
        collections.any((i) => i.name == _primaryPlayer);
    if (stillPresent) return;
    primaryPlayer = collections.isNotEmpty ? collections.first.name : null;
  }

  Future<void> replaceSettings(Settings settings) async {
    var newSettings = Settings.defaultSettings();
    for (var setting in settings.allSettings.values) {
      newSettings.updateSetting(setting);
    }
    _settings = newSettings;
    invalidateCache();
    await updateStore();
  }

  GameRequest buildRequest() => GameRequest.from(_settings, _items);

  /// The pool for a game night is the whole collection: the guided flow's
  /// filters (duration, complexity, mechanics, rating) belong to one-game picks
  /// the user configured there, never to a game night, so none of them carry
  /// over. The evening budget governs playtime. Player count is applied locally
  /// in the view rather than sent to the server, so the fetched pool stays
  /// complete - a shared lineup can then pin any game it names, even one the
  /// count would otherwise drop. Mechanics ride along in the payload so a slot
  /// can filter on mechanic locally, and owned expansion counts so a slot can
  /// credit the collection whose owner has the most expansions. Expansions are
  /// fetched too, with the base games they expand, so the view can split them
  /// out of the pool and suggest one the owner has for the main game.
  GameRequest buildGameNightRequest() {
    final settings = Settings.defaultSettings();
    settings.updateSetting(
      settings.setting(Settings.filterIncludesExpansions.name).clone()
        ..value = true
        ..enabled = true,
    );
    return GameRequest.from(settings, _items)
        .withWhitelistField('mechanics')
        .withWhitelistField('owned_expansions')
        .withWhitelistField('expansion')
        .withWhitelistField('expands');
  }

  /// Settings tuned for a shareable Game Night link: the chosen [lineup] encoded
  /// so a recipient lands on the same collection, evening length, and exact
  /// games. Game Night mode itself rides in the URL's `/gameNight` path prefix
  /// (see Router.gameNightPermalink), not here. Built from defaults and carrying
  /// only the handful of settings a Game Night reads, so the URL stays
  /// short and none of the one-game guided-flow filters (or the field whitelist,
  /// which buildGameNightRequest rebuilds from defaults anyway) leak in. The
  /// live settings are untouched.
  Settings gameNightPermalinkSettings(
    GameNightLineup lineup, {
    Map<GameNightSlot, Item?> slotSources = const {},
  }) {
    final settings = Settings.defaultSettings();

    // Evening length, player count and the outro toggle shape the recipient's
    // night; each rides along only when it differs from the default (see
    // Settings.changedSettings), keeping the link lean.
    for (final name in [
      Settings.gameNightDurationMinutes.name,
      Settings.gameNightPlayerCount.name,
      Settings.gameNightOutro.name,
    ]) {
      settings.updateSetting(_settings.setting(name).clone());
    }

    final encodedLineup =
        settings.setting(Settings.gameNightLineup.name).clone()
          ..value = GameNightPermalink.encode(lineup, slotSources: slotSources)
          ..enabled = true;
    settings.updateSetting(encodedLineup);
    return settings;
  }

  /// The search filters a shared search link carries (see
  /// Router.searchPermalink). Built from defaults plus only these filters, so
  /// the sender's own preferences (theme, advanced mode, Game Night state)
  /// never override the recipient's. The live settings are untouched.
  static final List<String> _searchFilterNames = [
    Settings.filterNumberOfPlayers.name,
    Settings.filterMinimumTimeToPlay.name,
    Settings.filterMaximumTimeToPlay.name,
    Settings.filterComplexity.name,
    Settings.filterUsingUserRecommendations.name,
    Settings.filterMechanics.name,
    Settings.filterUseAllMechanics.name,
    Settings.filterIncludesExpansions.name,
    Settings.filterMinRating.name,
    Settings.filterShelfOfShameOnly.name,
  ];

  Settings searchPermalinkSettings() {
    final settings = Settings.defaultSettings();
    for (final name in _searchFilterNames) {
      settings.updateSetting(_settings.setting(name).clone());
    }
    return settings;
  }

  void invalidateCache() {
    _bggCache.makeStale();
    notifyListeners();
  }

  /// Adds games fetched again for [request] - more of a source that was
  /// still loading - to the cached pool, keeping the random pick on screen.
  void mergeIntoCache(Games games, GameRequest request) {
    if (request != buildRequest()) return;
    _bggCache.addGames(games.gamesByName);
    _bggCache.games.complete = games.complete;
    _bggCache.refreshCacheTimestamp();
    notifyListeners();
  }

  void replaceCache(Games games, GameRequest request) {
    if (request != buildRequest()) {
      return;
    }
    if (games == _bggCache.games) {
      _bggCache.refreshCacheTimestamp();
    } else {
      _bggCache = BggCache(games, _defaultCacheDurationInMinutes);
    }
  }

  Future<void> deleteItem(Item item) async {
    _items.itemList.remove(item);
    if (item.itemType == ItemType.collection && _primaryPlayer == item.name) {
      final nextCollection = _items.itemList
          .where((i) => i.itemType == ItemType.collection)
          .toList();
      _switchPrimaryPlayer(
        nextCollection.isNotEmpty ? nextCollection.first.name : null,
      );
    }
    invalidateCache();
    await _storeItems(_items);
  }

  Timer? _storeDebounceTimer;

  /// Delay before a debounced [updateStoreDebounced] actually persists.
  /// Dragging a slider fires many calls in quick succession; only the value the
  /// user settles on is written, once the drag pauses for this long.
  @visibleForTesting
  static Duration storeDebounceDelay = const Duration(milliseconds: 300);

  /// Number of times settings/items were actually persisted. A test hook to
  /// assert debouncing collapses a burst of calls into a single write.
  @visibleForTesting
  int storeWriteCount = 0;

  Future<void> updateStore() async {
    _storeDebounceTimer?.cancel();
    _storeDebounceTimer = null;
    await _flushStore();
    notifyListeners();
  }

  /// Like [updateStore] but for high-frequency callers such as slider drags:
  /// updates the UI immediately while collapsing the burst of writes into a
  /// single persistence after the user settles ([storeDebounceDelay]). A
  /// pending write is flushed on [dispose] so nothing is lost.
  void updateStoreDebounced() {
    notifyListeners();
    _storeDebounceTimer?.cancel();
    _storeDebounceTimer = Timer(storeDebounceDelay, _flushStore);
  }

  Future<void> _flushStore() async {
    _storeDebounceTimer?.cancel();
    _storeDebounceTimer = null;
    storeWriteCount++;
    await Future.wait([_storeSettings(settings), _storeItems(_items)]);
  }

  Future<List<AppPreferences>> getSavedPreferences() async {
    _cachedPreferences ??= await _preferencesHistory.loadAllPreferences();
    return _cachedPreferences!;
  }

  void invalidatePreferencesCache() {
    _cachedPreferences = null;
    notifyListeners();
  }

  void refreshState() => notifyListeners();

  Future<StoredPreferences> _getStore() async {
    _store ??= await StorageFactory.getStoredPreferences();
    return _store!;
  }

  /// Makes sure the user's collections and plays are loading, for a page they
  /// may open directly, by a link or a refresh, without passing the home page.
  void ensureLoaded() {
    if (!hasLoadedPersistedData) {
      unawaited(loadStoredData());
    } else if (!playsLoaded && primaryPlayer != null) {
      loadPlays();
    }
  }

  /// Loads what the user has saved, then their games and plays. Without
  /// [fetchGames], for a page that shows none of those, they wait for a page
  /// that calls [ensureLoaded].
  Future<void> loadStoredData({bool fetchGames = true}) async {
    if (_extractor.containsModel()) {
      // A shared/deep link encodes the model in the URL fragment. Apply it here
      // so the parameters survive a hard refresh onto any page, not just the
      // home pages that separately call refreshFromUrl(). The primary player is
      // derived from the permalink's collections by replaceItems - the stored
      // one belongs to a previous session and must not clobber it.
      await _consumeUrlModel();
      hasLoadedPersistedData = true;
    } else {
      final store = await _getStore();
      _items = await store.loadItems(AppCommon.maxItemsFromBgg);
      replaceSettings(await store.loadSettings(settings));
      hasLoadedPersistedData = true;

      final prefs = await SharedPreferences.getInstance();
      _primaryPlayer = prefs.getString('primary_player');
      // Enforce the invariant that a set collection always has a primary
      // player: on refresh the stored value may be missing or stale (a
      // collection removed in a prior session), which would leave no crown
      // icon. Fall back to the first collection in the list.
      _reconcilePrimaryPlayer();
    }

    notifyListeners();
    if (!fetchGames) return;

    if (_primaryPlayer != null) {
      loadPlays();
    }
    for (final item in _items.itemList) {
      if (item.itemType == ItemType.hotList) continue;
      PrefetchService.warmCache(item);
    }
  }

  Future<void> _storeSettings(Settings settings) async {
    final store = await _getStore();
    await store.saveSettings(_withoutTransientSettings(settings));
  }

  /// The shared Game Night lineup is a URL-only share token: it must ride along
  /// only in a deliberately shared link, never resurface on a plain later visit
  /// or re-pin games the user never chose. So strip it back to its disabled
  /// default before anything is written to storage; the live in-memory settings
  /// keep it (each home-page mount re-reads it from the URL via applyRouteUrl).
  Settings _withoutTransientSettings(Settings settings) {
    final copy = settings.clone();
    copy.updateSetting(
      Setting(Settings.gameNightLineup.name, value: '', enabled: false),
    );
    return copy;
  }

  Future<void> _storeItems(Items items) async {
    final store = await _getStore();
    await store.saveItems(items, AppCommon.maxItemsFromBgg);
  }
}
