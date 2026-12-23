@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_inject/flutter_inject.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_directory.dart';
import 'package:how_many_mobile_meeple/components/game_expansion_card.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/recommendation.dart';
import 'package:how_many_mobile_meeple/platform/common/game_detail_page.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_service.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../cafes/cafe_fixtures.dart';

final _testGame = Game.fromJson(const {
  'id': 42,
  'name': 'Wingspan',
  'maxplayers': 5,
  'minplayers': 1,
  'maxplaytime': 70,
  'image': '',
  'stats': {'average': 8.1, 'averageweight': 2.4},
});

class _FakeGameDetailFetcher implements GameDetailFetcher {
  final Game? game;
  final Exception? error;
  int callCount = 0;

  _FakeGameDetailFetcher({this.game, this.error});

  @override
  Future<Game> fetchGame(int gameId) {
    callCount++;
    if (error != null) return Future.error(error!);
    return Future.value(game);
  }
}

/// Serves each game by id, for pages that also load an expansion's parents.
class _ByIdGameDetailFetcher implements GameDetailFetcher {
  final Map<int, Game> games;
  final List<int> requested = [];

  _ByIdGameDetailFetcher(this.games);

  @override
  Future<Game> fetchGame(int gameId) {
    requested.add(gameId);
    final game = games[gameId];
    return game == null
        ? Future.error(Exception('missing $gameId'))
        : Future.value(game);
  }
}

class _FakeExpansionsFetcher implements ExpansionsFetcher {
  final Map<int, List<Game>> byGame;
  final List<int> requested = [];

  _FakeExpansionsFetcher([this.byGame = const {}]);

  @override
  Future<List<Game>> fetchExpansions(int gameId) {
    requested.add(gameId);
    return Future.value(byGame[gameId] ?? const []);
  }
}

class _FakeGuidesFetcher implements GuidesFetcher {
  final GameGuides guides;

  _FakeGuidesFetcher([this.guides = const GameGuides()]);

  @override
  Future<GameGuides> fetchGuides(int gameId) => Future.value(guides);
}

class _FakeRecommendationsFetcher implements RecommendationsFetcher {
  @override
  Future<List<Recommendation>> fetchRecommendations({
    required List<int> gameIds,
    required Map<String, String> headers,
    int limit = 10,
    List<int> excludeIds = const [],
  }) => Future.value([]);
}

class _FakeGameServices implements GameServices {
  final FavouritesService _favs;
  final IgnoredGamesService _ignored;
  final PlayLogService _playLog;

  _FakeGameServices(this._favs, this._ignored, this._playLog);

  @override
  Future<FavouritesService> favourites() => Future.value(_favs);
  @override
  Future<IgnoredGamesService> ignored() => Future.value(_ignored);
  @override
  Future<PlayLogService> playLog() => Future.value(_playLog);
}

Widget _buildTestApp(
  AppModel model, {
  required GameDetailFetcher fetcher,
  RecommendationsFetcher? recommendations,
  ExpansionsFetcher? expansions,
  GuidesFetcher? guides,
  GameServices? services,
  int gameId = 42,
  String? cafeId,
}) {
  return ChangeNotifierProvider<AppModel>.value(
    value: model,
    child: InjectAll(
      dependencies: [
        Dependency<GameDetailFetcher>((_) => fetcher),
        Dependency<RecommendationsFetcher>(
          (_) => recommendations ?? _FakeRecommendationsFetcher(),
        ),
        Dependency<ExpansionsFetcher>(
          (_) => expansions ?? _FakeExpansionsFetcher(),
        ),
        Dependency<GuidesFetcher>((_) => guides ?? _FakeGuidesFetcher()),
        if (services != null) Dependency<GameServices>((_) => services),
      ],
      builder: (_) => MaterialApp(
        home: GameDetailPage(gameId: gameId, cafeId: cafeId),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppModel model;
  late FavouritesService favs;
  late IgnoredGamesService ignored;
  late PlayLogService playLog;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FavouritesService.resetForTesting();
    IgnoredGamesService.resetForTesting();
    PlayLogService.resetForTesting();
    RecentlyViewedService.resetForTesting();
    favs = await FavouritesService.instance();
    ignored = await IgnoredGamesService.instance();
    playLog = await PlayLogService.instance();
    model = AppModel();
  });

  tearDown(() {
    FavouritesService.resetForTesting();
    IgnoredGamesService.resetForTesting();
    PlayLogService.resetForTesting();
    RecentlyViewedService.resetForTesting();
  });

  group('GameDetailPage', () {
    testWidgets('shows Game Details title in app bar', (tester) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pump();
      });

      expect(find.text('Game Details'), findsOneWidget);
    });

    setUp(() => CafeDirectory.instance = cafeDirectory());

    testWidgets("at a cafe, leaves out what is the user's own", (tester) async {
      model.setPlaysForTest(
        playsData: {
          42: PlayData(
            gameId: 42,
            gameName: 'Wingspan',
            totalPlays: 3,
            plays: [BggPlay(playId: 1, date: DateTime.now())],
          ),
        },
        collectionGameIds: {42},
      );
      Future<void> open({required bool atCafe}) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: _FakeGameDetailFetcher(game: _testGame),
            services: _FakeGameServices(favs, ignored, playLog),
            cafeId: atCafe ? 'york-cafe' : null,
          ),
        );
        await tester.pumpAndSettle();
      }

      final own = [
        find.text('Played it'),
        find.text('Favourite'),
        find.text('Ignore'),
        find.text('3 plays'),
        find.text('Owned'),
        find.byTooltip('View List'),
      ];
      await open(atCafe: false);
      for (final finder in own) {
        expect(finder, findsOneWidget);
      }
      SharedPreferences.setMockInitialValues({});
      RecentlyViewedService.resetForTesting();
      await open(atCafe: true);
      expect((await RecentlyViewedService.instance()).games, isEmpty);
      for (final finder in own) {
        expect(finder, findsNothing);
      }
      expect(find.text('1-5p'), findsOneWidget);
      expect(find.text('70 min'), findsOneWidget);
    });

    testWidgets('shows loading indicator when fetch is pending', (
      tester,
    ) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await tester.pumpWidget(_buildTestApp(model, fetcher: fetcher));

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('renders game name after data arrives', (tester) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pump();
      });

      expect(find.text('Wingspan'), findsOneWidget);
    });

    testWidgets('shows error message on fetch failure', (tester) async {
      final fetcher = _FakeGameDetailFetcher(error: Exception('network error'));
      await tester.pumpWidget(_buildTestApp(model, fetcher: fetcher));
      await tester.pump();

      expect(find.text('Failed to load game'), findsOneWidget);
    });

    testWidgets('calls fetchGame with the provided gameId', (tester) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
            gameId: 99,
          ),
        );
        await tester.pump();
      });

      expect(fetcher.callCount, 1);
    });

    testWidgets('does not refetch on rebuild', (tester) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
      });

      expect(fetcher.callCount, 1);
    });

    testWidgets('renders game action buttons when services loaded', (
      tester,
    ) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pump();
        await tester.pump();
      });

      expect(find.text('Favourite'), findsOneWidget);
    });

    testWidgets('links to the guides found for the game', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: _FakeGameDetailFetcher(game: _testGame),
            guides: _FakeGuidesFetcher(
              GameGuides(
                rulebook: GuideLink(url: Uri.parse('https://example.com/r')),
              ),
            ),
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pump();
        await tester.pump();
      });

      expect(
        find.byKey(const ValueKey('game-guides-rulebook')),
        findsOneWidget,
      );
    });

    testWidgets('records the game as recently viewed once it loads', (
      tester,
    ) async {
      final fetcher = _FakeGameDetailFetcher(game: _testGame);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: fetcher,
            services: _FakeGameServices(favs, ignored, playLog),
          ),
        );
        await tester.pumpAndSettle();
      });

      final recentlyViewed = await RecentlyViewedService.instance();
      expect(recentlyViewed.games.map((g) => g.id), [42]);
      expect(recentlyViewed.games.first.name, 'Wingspan');
    });
  });

  group('GameDetailPage expansions', () {
    Game game(
      int id,
      String name, {
      bool expansion = false,
      List<int> expands = const [],
    }) => Game(
      id: id,
      name: name,
      maxPlayers: 4,
      minPlayers: 2,
      maxPlaytime: 30,
      imageUrl: '',
      averageRating: 7,
      averageWeight: 2,
      isExpansion: expansion,
      expands: expands,
    );

    final wonders = game(68448, '7 Wonders');
    final leaders = game(
      92539,
      '7 Wonders: Leaders',
      expansion: true,
      expands: [68448],
    );
    final cities = game(
      111661,
      '7 Wonders: Cities',
      expansion: true,
      expands: [68448, 92539],
    );
    final armada = game(
      247315,
      '7 Wonders: Armada',
      expansion: true,
      expands: [68448],
    );

    Future<void> pumpPage(
      WidgetTester tester, {
      required int gameId,
      required _FakeExpansionsFetcher expansions,
    }) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(
            model,
            fetcher: _ByIdGameDetailFetcher({
              for (final g in [wonders, leaders, cities, armada]) g.id: g,
            }),
            expansions: expansions,
            services: _FakeGameServices(favs, ignored, playLog),
            gameId: gameId,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump();
      });
    }

    testWidgets('a base game lists its expansions, owned first with a tick', (
      tester,
    ) async {
      model.setPlaysForTest(
        playsData: const {},
        collectionGameIds: const {68448},
        ownedExpansions: [cities],
      );
      final expansions = _FakeExpansionsFetcher({
        68448: [armada, cities, leaders],
      });

      await pumpPage(tester, gameId: 68448, expansions: expansions);

      expect(expansions.requested, [68448]);
      expect(find.text('Expansions'), findsOneWidget);
      expect(find.text('3 in all · you own 1'), findsOneWidget);
      // Names drop the base game's prefix.
      final labels = tester
          .widgetList<GameExpansionCard>(find.byType(GameExpansionCard))
          .map((c) => c.label)
          .toList();
      expect(labels, ['Cities', 'Armada', 'Leaders']);
      final owned = tester
          .widgetList<GameExpansionCard>(find.byType(GameExpansionCard))
          .where((c) => c.owned)
          .map((c) => c.expansion.id);
      expect(owned, [111661]);
    });

    testWidgets('no ticks without a primary player', (tester) async {
      await pumpPage(
        tester,
        gameId: 68448,
        expansions: _FakeExpansionsFetcher({
          68448: [armada, cities],
        }),
      );

      expect(find.text('2 in all'), findsOneWidget);
      expect(
        tester
            .widgetList<GameExpansionCard>(find.byType(GameExpansionCard))
            .where((c) => c.owned),
        isEmpty,
      );
    });

    testWidgets('a base game without expansions shows no section', (
      tester,
    ) async {
      await pumpPage(
        tester,
        gameId: 68448,
        expansions: _FakeExpansionsFetcher(),
      );

      expect(find.byKey(const ValueKey('game-expansions')), findsNothing);
    });

    testWidgets('an expansion links to every game it expands', (tester) async {
      await pumpPage(
        tester,
        gameId: 111661,
        expansions: _FakeExpansionsFetcher({
          68448: [armada, cities, leaders],
        }),
      );

      expect(find.text('Expands'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('expansion-parent-68448')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('expansion-parent-92539')),
        findsOneWidget,
      );
    });

    testWidgets("an expansion lists its base game's family, itself outlined", (
      tester,
    ) async {
      final expansions = _FakeExpansionsFetcher({
        68448: [armada, cities, leaders],
      });

      await pumpPage(tester, gameId: 111661, expansions: expansions);

      // Leaders is also a parent, but the family comes from the base game.
      expect(expansions.requested, [68448]);
      expect(find.text('Expansions for 7 Wonders'), findsOneWidget);
      final current = tester
          .widgetList<GameExpansionCard>(find.byType(GameExpansionCard))
          .where((c) => c.current)
          .map((c) => c.expansion.id);
      expect(current, [111661]);
    });

    testWidgets('more than twelve expansions sit behind +N more', (
      tester,
    ) async {
      final many = [
        for (var i = 0; i < 15; i++)
          game(1000 + i, '7 Wonders: Pack $i', expansion: true),
      ];
      await pumpPage(
        tester,
        gameId: 68448,
        expansions: _FakeExpansionsFetcher({68448: many}),
      );

      expect(find.byType(GameExpansionCard), findsNWidgets(12));
      expect(find.text('+3 more'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('game-expansions-more')),
      );
      await tester.tap(find.byKey(const ValueKey('game-expansions-more')));
      await mockNetworkImagesFor(() => tester.pump());

      expect(find.byType(GameExpansionCard), findsNWidgets(15));
      expect(find.text('Show fewer'), findsOneWidget);
    });
  });
}
