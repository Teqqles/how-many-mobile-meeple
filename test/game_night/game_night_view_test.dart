@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/favourites/favourite_game.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';
import 'package:how_many_mobile_meeple/game_night/game_night_view.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/game_sources.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';

Game _game(
  int id,
  String name,
  int maxPlaytime,
  double weight, {
  List<String> mechanics = const [],
}) => Game(
  id: id,
  name: name,
  maxPlayers: 4,
  minPlayers: 2,
  maxPlaytime: maxPlaytime,
  imageUrl: '',
  averageRating: 7,
  averageWeight: weight,
  mechanics: mechanics,
);

List<Game> _pool() => [
  _game(1, 'Quick', 15, 2.0),
  _game(2, 'Epic', 120, 3.5),
  _game(3, 'Mid', 60, 2.5),
  _game(4, 'Alt', 100, 1.5),
];

/// [plays] plays of a game, the latest last month, so play features show.
PlayData _recentlyPlayed(int id, String name, int plays) => PlayData(
  gameId: id,
  gameName: name,
  totalPlays: plays,
  plays: [
    BggPlay(
      playId: id,
      date: DateTime.now().subtract(const Duration(days: 30)),
    ),
  ],
);

AppModel _modelWithDuration(int minutes) {
  final model = AppModel();
  final duration = model.settings.setting(
    Settings.gameNightDurationMinutes.name,
  )..value = minutes;
  model.settings.updateSetting(duration);
  return model;
}

Widget _wrap(
  AppModel model, {
  List<Game>? pool,
  List<Game> expansions = const [],
  GameSources? sources,
}) => MaterialApp(
  home: Scaffold(
    body: GameNightView(
      model: model,
      pool: pool ?? _pool(),
      expansions: expansions,
      sources: sources ?? const GameSources.empty(),
      planner: GameNightPlanner(pick: (_) => 0),
    ),
  ),
);

/// Routed harness so a tap on a slot can navigate to the game-detail route,
/// which the bare [_wrap] (Navigator 1.0) cannot resolve.
GoRouter _routedGameNight(
  AppModel model, {
  List<Game>? pool,
  List<Game> expansions = const [],
}) => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Scaffold(
        body: GameNightView(
          model: model,
          pool: pool ?? _pool(),
          expansions: expansions,
          planner: GameNightPlanner(pick: (_) => 0),
        ),
      ),
    ),
    GoRoute(
      path: '/game/:name/:id',
      builder: (_, state) => Scaffold(
        body: Text(
          'detail ${state.pathParameters['name']}/${state.pathParameters['id']}',
        ),
      ),
    ),
    GoRoute(
      path: '/expansion/:name/:id',
      builder: (_, state) => Scaffold(
        body: Text(
          'expansion ${state.pathParameters['name']}/${state.pathParameters['id']}',
        ),
      ),
    ),
  ],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    IgnoredGamesService.resetForTesting();
    FavouritesService.resetForTesting();
    PlayLogService.resetForTesting();
    BgStatsLogging.instance = BgStatsLogging();
  });

  testWidgets('fills filler, main and backup from the pool', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    // Filler is the short game; main is the longest that fits 180 - 15; backup
    // is a similarly-timed game in a different complexity band.
    expect(find.text('Quick'), findsOneWidget);
    expect(find.text('Epic'), findsOneWidget);
    expect(find.text('Alt'), findsOneWidget);
    expect(find.text('Main · The centrepiece'), findsOneWidget);
  });

  testWidgets('prompts to load a collection when the pool is empty', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(AppModel(), pool: const []));

    expect(find.textContaining('Load a collection'), findsOneWidget);
  });

  testWidgets('offers a regenerate action', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(find.byKey(const ValueKey('game-night-regenerate')), findsOneWidget);
  });

  testWidgets('shows duration presets', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(find.text('2h'), findsOneWidget);
    expect(find.text('4h'), findsOneWidget);
    expect(find.text('5h'), findsOneWidget);
    // 3h is both the default preset chip and the slider readout.
    expect(find.text('3h'), findsNWidgets(2));
  });

  testWidgets('shows game details for a filled slot', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(find.text('120 min'), findsOneWidget);
    expect(find.text('2-4 players'), findsWidgets);
  });

  testWidgets('shows play counts once plays are loaded', (tester) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: {2: _recentlyPlayed(2, 'Epic', 3)},
        collectionGameIds: {2},
      );

    await tester.pumpWidget(_wrap(model));

    expect(find.text('Played 3×'), findsOneWidget);
    expect(find.text('Unplayed'), findsWidgets);
  });

  testWidgets('re-plans when a new pool arrives', (tester) async {
    final model = AppModel();
    await tester.pumpWidget(_wrap(model));
    expect(find.text('Epic'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        model,
        pool: [_game(8, 'Warmup', 20, 2.0), _game(9, 'Titan', 140, 3.0)],
      ),
    );
    await tester.pump();

    expect(find.text('Titan'), findsOneWidget);
    expect(find.text('Epic'), findsNothing);
  });

  testWidgets('keeps the lineup when more of the same pool arrives', (
    tester,
  ) async {
    final model = AppModel();
    await tester.pumpWidget(_wrap(model, pool: [_game(3, 'Mid', 60, 2.5)]));
    expect(find.text('Mid'), findsOneWidget);
    expect(find.text('Quick'), findsNothing);

    // The rest of the collection loads: Mid stays put, the empty slots fill.
    await tester.pumpWidget(_wrap(model));
    await tester.pump();

    expect(find.text('Mid'), findsOneWidget);
    expect(find.text('Quick'), findsOneWidget);
  });

  testWidgets('leaves a full lineup alone when more arrives', (tester) async {
    final model = AppModel();
    await tester.pumpWidget(_wrap(model));
    expect(find.text('Epic'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(model, pool: [_game(9, 'Titan', 140, 3.0), ..._pool()]),
    );
    await tester.pump();

    expect(find.text('Epic'), findsOneWidget);
    expect(find.text('Titan'), findsNothing);
  });

  testWidgets('tapping a slot opens its game detail', (tester) async {
    final router = _routedGameNight(AppModel());
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.text('Epic'));
    await tester.pumpAndSettle();

    // Epic is game id 2; spaces in a name become '+' in the path.
    expect(find.text('detail Epic/2'), findsOneWidget);
  });

  testWidgets('opening a game freezes the lineup so back shows it again', (
    tester,
  ) async {
    final model = AppModel();
    final router = _routedGameNight(model);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    await tester.tap(find.text('Epic'));
    await tester.pumpAndSettle();

    // Filler Quick(1), main Epic(2), backup Alt(4), no outro - stored as the
    // URL-only lineup token that re-pins the same games on a remount.
    final lineup = model.settings.setting(Settings.gameNightLineup.name);
    expect(lineup.enabled, isTrue);
    expect(lineup.getString(), '1-2-4-0');
  });

  testWidgets('Played it logs the slot\'s game and keeps the lineup', (
    tester,
  ) async {
    final model = AppModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(value: model, child: _wrap(model)),
    );

    await tester.tap(find.byKey(const ValueKey('game-night-played-main')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save play'));
    await tester.pumpAndSettle();

    final entry = PlayLogService.cached!.entries.single;
    expect((entry.gameId, entry.name), (2, 'Epic'));
    for (final name in ['Quick', 'Epic', 'Alt']) {
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets('Played it opens BG Stats when plays are logged there', (
    tester,
  ) async {
    final opened = <String>[];
    BgStatsLogging.instance = BgStatsLogging(
      openLink: (link) => opened.add('$link'),
    );
    await BgStatsLogging.instance.setEnabled(true);
    await tester.pumpWidget(_wrap(AppModel()));

    await tester.tap(find.byKey(const ValueKey('game-night-played-main')));
    await tester.pumpAndSettle();

    expect(opened, ['https://app.bgstatsapp.com/addPlay.html?gameId=2']);
  });

  testWidgets('an empty slot is not tappable', (tester) async {
    final model = _modelWithDuration(300);
    final setting = model.settings.setting(Settings.gameNightLineup.name)
      ..value = '1-2-3-0'
      ..enabled = true;
    model.settings.updateSetting(setting);
    final pool = [
      _game(1, 'Quick', 15, 2.0),
      _game(2, 'Epic', 120, 3.5),
      _game(3, 'Mid', 60, 2.5),
      _game(5, 'Closer', 20, 1.5),
    ];
    final router = _routedGameNight(model, pool: pool);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    final emptySlot = find.byKey(const ValueKey('game-night-open-outro'));
    expect(emptySlot, findsOneWidget);
    expect(tester.widget<InkWell>(emptySlot).onTap, isNull);
  });

  group('analytics', () {
    late FakeAnalytics analytics;

    Widget tracked(AppModel model) => Provider<Analytics>.value(
      value: analytics = FakeAnalytics(),
      child: _wrap(model),
    );

    testWidgets('regenerate is tracked; automatic re-plans are not', (
      tester,
    ) async {
      await tester.pumpWidget(tracked(AppModel()));
      await tester.pump();
      expect(analytics.events, isEmpty);

      final regenerate = find.byKey(const ValueKey('game-night-regenerate'));
      await tester.ensureVisible(regenerate);
      await tester.tap(regenerate);
      await tester.pump();

      expect(analytics.events.map((e) => e.$1), ['game_night_regenerated']);
    });

    testWidgets('pin and unpin send the slot and its new state', (
      tester,
    ) async {
      await tester.pumpWidget(tracked(AppModel()));

      await tester.tap(find.byIcon(Icons.push_pin_outlined).first);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.push_pin).first);
      await tester.pump();

      expect(analytics.events.map((e) => e.$1), [
        'game_night_slot_pinned',
        'game_night_slot_pinned',
      ]);
      expect(analytics.events[0].$2, {'slot': 'filler', 'pinned': true});
      expect(analytics.events[1].$2, {'slot': 'filler', 'pinned': false});
    });

    testWidgets('sharing without a share sheet tracks the clipboard copy', (
      tester,
    ) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/share');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'unavailable'),
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.pumpWidget(tracked(AppModel()));

      final share = find.byKey(const ValueKey('game-night-share'));
      await tester.ensureVisible(share);
      await tester.tap(share);
      await tester.pump();

      expect(analytics.events.single.$1, 'game_night_shared');
      expect(analytics.events.single.$2, {'via': 'clipboard'});
    });
  });

  testWidgets('pinning a slot marks it pinned', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(find.byIcon(Icons.push_pin), findsNothing);
    await tester.tap(find.byIcon(Icons.push_pin_outlined).first);
    await tester.pump();

    expect(find.byIcon(Icons.push_pin), findsOneWidget);
  });

  testWidgets('notes when every slot is pinned and clears on unpin', (
    tester,
  ) async {
    final model = AppModel();
    final setting = model.settings.setting(Settings.gameNightLineup.name)
      ..value = '1-2-4-0'
      ..enabled = true;
    model.settings.updateSetting(setting);

    await tester.pumpWidget(_wrap(model));
    await tester.pump();

    final notice = find.byKey(const ValueKey('game-night-pinned-notice'));
    expect(notice, findsOneWidget);

    await tester.tap(find.byIcon(Icons.push_pin).first);
    await tester.pump();

    expect(notice, findsNothing);
  });

  testWidgets('play-history filter appears only once plays are loaded', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(AppModel()));
    expect(find.text('Play history'), findsNothing);

    final model = AppModel()
      ..setPlaysForTest(
        playsData: {9: _recentlyPlayed(9, 'Elsewhere', 1)},
        collectionGameIds: {},
      );
    await tester.pumpWidget(_wrap(model));

    expect(find.text('Play history'), findsOneWidget);
  });

  testWidgets('leaves out the play-history filter without recent plays', (
    tester,
  ) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: {2: PlayData(gameId: 2, gameName: 'Epic', totalPlays: 3)},
        collectionGameIds: {2},
      );
    await tester.pumpWidget(_wrap(model));

    expect(find.text('Play history'), findsNothing);
    expect(find.text('Played 3×'), findsNothing);
  });

  testWidgets('filtering to played narrows the lineup to played games', (
    tester,
  ) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: {2: _recentlyPlayed(2, 'Epic', 3)},
        collectionGameIds: {2},
      );
    await tester.pumpWidget(_wrap(model));
    expect(find.text('Quick'), findsOneWidget);

    await tester.tap(find.text('Played'));
    await tester.pumpAndSettle();

    expect(find.text('Epic'), findsOneWidget);
    expect(find.text('Quick'), findsNothing);
  });

  testWidgets('pins the games carried by a shared lineup', (tester) async {
    final model = AppModel();
    final setting = model.settings.setting(Settings.gameNightLineup.name)
      ..value = '1-2-4-0'
      ..enabled = true;
    model.settings.updateSetting(setting);

    await tester.pumpWidget(_wrap(model));
    await tester.pump();

    // Filler 1, main 2 and backup 4 all arrive pinned.
    expect(find.byIcon(Icons.push_pin), findsNWidgets(3));
    expect(find.byIcon(Icons.push_pin_outlined), findsNothing);
  });

  testWidgets(
    'a shared empty slot stays empty until the recipient regenerates',
    (tester) async {
      // A long night shows the outro slot; the pool holds a short game that
      // would fit it.
      final model = _modelWithDuration(300);
      final setting = model.settings.setting(Settings.gameNightLineup.name)
        ..value = '1-2-3-0'
        ..enabled = true;
      model.settings.updateSetting(setting);
      final pool = [
        _game(1, 'Quick', 15, 2.0),
        _game(2, 'Epic', 120, 3.5),
        _game(3, 'Mid', 60, 2.5),
        _game(5, 'Closer', 20, 1.5),
      ];

      await tester.pumpWidget(_wrap(model, pool: pool));
      await tester.pump();

      // The sender left the outro empty, so it stays empty - not filled with
      // the short game that would otherwise slot in and change each reload.
      expect(find.text('No fit for this slot'), findsOneWidget);
      expect(find.text('Closer'), findsNothing);

      // Once the recipient asks for a fresh plan, the empty slot fills.
      final regenerate = find.byKey(const ValueKey('game-night-regenerate'));
      await tester.ensureVisible(regenerate);
      await tester.pumpAndSettle();
      await tester.tap(regenerate);
      await tester.pumpAndSettle();

      expect(find.text('Closer'), findsWidgets);
    },
  );

  testWidgets('shows a player count picker defaulting to any', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(find.text('Players'), findsOneWidget);
    expect(find.text('Any'), findsOneWidget);
    for (final count in [1, 2, 3, 4, 5, 6, 7, 8]) {
      expect(find.widgetWithText(ChoiceChip, '$count'), findsOneWidget);
    }
  });

  testWidgets('choosing a player count enables the game-night filter', (
    tester,
  ) async {
    final model = AppModel();
    await tester.pumpWidget(_wrap(model));

    await tester.tap(find.widgetWithText(ChoiceChip, '4'));
    await tester.pump();

    final setting = model.settings.setting(Settings.gameNightPlayerCount.name);
    expect(setting.enabled, isTrue);
    expect(setting.getInt(), 4);
  });

  testWidgets('a player count narrows the pool locally without a refetch', (
    tester,
  ) async {
    // Two games fit the evening; only the party game seats six.
    final pool = [
      Game(
        id: 1,
        name: 'Duet',
        maxPlayers: 4,
        minPlayers: 2,
        maxPlaytime: 60,
        imageUrl: '',
        averageRating: 7,
        averageWeight: 2,
      ),
      Game(
        id: 2,
        name: 'Party',
        maxPlayers: 8,
        minPlayers: 2,
        maxPlaytime: 60,
        imageUrl: '',
        averageRating: 7,
        averageWeight: 2,
      ),
    ];
    await tester.pumpWidget(_wrap(AppModel(), pool: pool));
    expect(find.text('Duet'), findsWidgets);

    // Six players excludes the four-player game from the planner's pool, in
    // hand, with no fresh fetch.
    await tester.tap(find.widgetWithText(ChoiceChip, '6'));
    await tester.pumpAndSettle();

    expect(find.text('Duet'), findsNothing);
    expect(find.text('Party'), findsWidgets);
  });

  testWidgets("counts the primary player's expansions toward the seats", (
    tester,
  ) async {
    // Duet seats four on its own; the owned 5-6 extension stretches it to six.
    final pool = [
      Game(
        id: 1,
        name: 'Duet',
        maxPlayers: 4,
        minPlayers: 2,
        maxPlaytime: 60,
        imageUrl: '',
        averageRating: 7,
        averageWeight: 2,
      ),
    ];
    final model = AppModel()
      ..setPlaysForTest(
        playsData: {},
        collectionGameIds: {1},
        ownedExpansions: [
          Game(
            id: 10,
            name: 'Duet: 5-6 Player',
            maxPlayers: 6,
            minPlayers: 5,
            maxPlaytime: 60,
            imageUrl: '',
            averageRating: 7,
            averageWeight: 2,
            isExpansion: true,
            expands: [1],
          ),
        ],
        loaded: false,
      );
    await tester.pumpWidget(_wrap(model, pool: pool));

    await tester.tap(find.widgetWithText(ChoiceChip, '6'));
    await tester.pumpAndSettle();
    expect(find.text('Duet'), findsWidgets);

    await tester.tap(find.widgetWithText(ChoiceChip, '7'));
    await tester.pumpAndSettle();
    expect(find.text('Duet'), findsNothing);
  });

  testWidgets('shows the source each slot came from', (tester) async {
    final sources = GameSources.fromSources([
      (
        item: Item('alice', itemType: ItemType.collection),
        games: [_game(1, 'Quick', 15, 2.0)],
      ),
      (
        item: Item('999', itemType: ItemType.geekList),
        games: [_game(2, 'Epic', 120, 3.5)],
      ),
    ]);

    await tester.pumpWidget(_wrap(AppModel(), sources: sources));

    // Filler is Quick (from alice's collection); main is Epic (from geeklist).
    expect(
      find.byKey(const ValueKey('game-night-source-filler')),
      findsOneWidget,
    );
    expect(find.text('alice'), findsOneWidget);
    expect(find.text('999'), findsOneWidget);
  });

  testWidgets('shows no source chip when the source is unknown', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(
      find.byKey(const ValueKey('game-night-source-filler')),
      findsNothing,
    );
  });

  testWidgets('a restored shared lineup shows the baked source', (
    tester,
  ) async {
    // The link bakes the filler's source as bob's collection; the recipient's
    // own pool says alice owns the same game. The baked source must win.
    final model = AppModel();
    final setting = model.settings.setting(Settings.gameNightLineup.name)
      ..value = '1~bob-2-4-0'
      ..enabled = true;
    model.settings.updateSetting(setting);

    final recipientSources = GameSources.fromSources([
      (
        item: Item('alice', itemType: ItemType.collection),
        games: [_game(1, 'Quick', 15, 2.0)],
      ),
    ]);

    await tester.pumpWidget(_wrap(model, sources: recipientSources));
    await tester.pump();

    expect(find.text('bob'), findsOneWidget);
    expect(find.text('alice'), findsNothing);
  });

  testWidgets('offers a share action for a filled lineup', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    final share = find.byKey(const ValueKey('game-night-share'));
    expect(share, findsOneWidget);
    expect(tester.widget<OutlinedButton>(share).onPressed, isNotNull);
  });

  testWidgets('hides the mechanic picker when the pool carries no mechanics', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(AppModel()));

    expect(
      find.byKey(const ValueKey('game-night-mechanic-main')),
      findsNothing,
    );
  });

  testWidgets('a slot mechanic narrows that slot to matching games', (
    tester,
  ) async {
    final pool = [
      _game(1, 'Quick', 15, 2.0),
      _game(2, 'Placer', 120, 3.5, mechanics: ['Worker Placement']),
      _game(3, 'Roller', 60, 2.5, mechanics: ['Dice Rolling']),
    ];
    await tester.pumpWidget(_wrap(AppModel(), pool: pool));
    // Placer is the longest fitting game, so it is the default centrepiece.
    expect(find.text('Placer'), findsOneWidget);

    final mechanicPicker = find.byKey(
      const ValueKey('game-night-mechanic-main'),
    );
    await tester.ensureVisible(mechanicPicker);
    await tester.pumpAndSettle();
    await tester.tap(mechanicPicker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dice Rolling').last);
    await tester.pumpAndSettle();

    expect(find.text('Roller'), findsOneWidget);
    expect(find.text('Placer'), findsNothing);
  });

  testWidgets('never suggests an ignored game', (tester) async {
    final ignored = await IgnoredGamesService.instance();
    ignored.toggle(FavouriteGame(id: 2, name: 'Epic', thumbnail: null));

    await tester.pumpWidget(_wrap(AppModel()));

    // Epic is the longest fitting game, but it is ignored, so the shorter Alt
    // takes the main slot instead and Epic never appears.
    expect(find.text('Epic'), findsNothing);
    expect(find.text('Alt'), findsOneWidget);
  });

  testWidgets('loads the ignored list when Game Night opens first', (
    tester,
  ) async {
    // The ignored list is cold - nothing has loaded it yet - but the store
    // already holds Epic as ignored.
    SharedPreferences.setMockInitialValues({
      'ignored_games': jsonEncode([
        {'id': 2, 'name': 'Epic', 'thumbnail': null},
      ]),
    });

    await tester.pumpWidget(_wrap(AppModel()));
    await tester.pumpAndSettle();

    // Once the list loads the view re-plans, so Epic drops out and the shorter
    // Alt takes the main slot.
    expect(find.text('Epic'), findsNothing);
    expect(find.text('Alt'), findsOneWidget);
  });

  testWidgets('shows the changeover buffer and spare time', (tester) async {
    await tester.pumpWidget(_wrap(AppModel()));

    // Quick filler (15) + Epic main (120, heavy) cost 25 + 135 = 160 of 180,
    // so 20 minutes are spare and the main's 15-min changeover is shown.
    expect(
      find.byKey(const ValueKey('game-night-changeover-main')),
      findsOneWidget,
    );
    expect(find.text('15 min to reset and set up'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-night-spare')), findsOneWidget);
    expect(find.text('20 min spare'), findsOneWidget);
  });

  testWidgets('offers the evening-ender toggle only past two hours', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(_modelWithDuration(180)));
    expect(
      find.byKey(const ValueKey('game-night-outro-toggle')),
      findsOneWidget,
    );

    await tester.pumpWidget(_wrap(_modelWithDuration(120)));
    expect(find.byKey(const ValueKey('game-night-outro-toggle')), findsNothing);
  });

  testWidgets('fills an empty closer with a well-played game', (tester) async {
    final pool = [
      _game(1, 'Quick', 15, 2.0),
      _game(2, 'Epic', 120, 3.5),
      _game(3, 'Regular', 60, 2.5),
      _game(4, 'Rare', 50, 2.5),
    ];
    final model = _modelWithDuration(240)
      ..setPlaysForTest(
        playsData: {3: PlayData(gameId: 3, gameName: 'Regular', totalPlays: 5)},
        collectionGameIds: {1, 2, 3, 4},
      );

    await tester.pumpWidget(_wrap(model, pool: pool));

    // No unused game fits the closer's 45-min ceiling, so the most-played
    // game that still fits the leftover time closes the night.
    expect(find.text('Outro · Wind-down closer'), findsOneWidget);
    expect(find.text('Regular'), findsOneWidget);
  });

  testWidgets(
    'adds a wind-down outro on a long night and lets you disable it',
    (tester) async {
      final pool = [
        _game(1, 'Quick', 15, 2.0),
        _game(2, 'Epic', 120, 3.5),
        _game(3, 'Closer', 20, 2.0),
      ];
      await tester.pumpWidget(_wrap(_modelWithDuration(240), pool: pool));

      expect(find.text('Outro · Wind-down closer'), findsOneWidget);
      expect(find.text('Closer'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('game-night-outro-toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Outro · Wind-down closer'), findsNothing);
      expect(find.text('Closer'), findsNothing);
    },
  );

  group('expansion suggestion', () {
    Game expansion(int id, String name, List<int> expands) => Game(
      id: id,
      name: name,
      maxPlayers: 4,
      minPlayers: 2,
      maxPlaytime: 30,
      imageUrl: '',
      averageRating: 7,
      averageWeight: 2.5,
      isExpansion: true,
      expands: expands,
    );

    // Epic (id 2) is the main in the default pool.
    List<Game> epicExpansions(int count) => [
      for (var i = 0; i < count; i++)
        expansion(20 + i, 'Epic: Faction $i', [2]),
    ];

    Finder tile(int id) =>
        find.byKey(ValueKey('game-night-main-expansion-$id'));

    testWidgets('suggests an owned expansion for the main', (tester) async {
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            expansion(20, 'Epic: Rising Tide', [2]),
          ],
        ),
      );

      expect(
        find.byKey(const ValueKey('game-night-main-expansions')),
        findsOneWidget,
      );
      expect(find.text('Expansion · Add to the main'), findsOneWidget);
      // The main's name is trimmed off the tile.
      expect(find.text('Rising Tide'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
        findsNothing,
      );
    });

    testWidgets('keeps a name that does not lead with the main', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            expansion(20, 'Tides of Epic', [2]),
          ],
        ),
      );

      expect(find.text('Tides of Epic'), findsOneWidget);
    });

    testWidgets('shows up to three, the rest behind +N more', (tester) async {
      await tester.pumpWidget(_wrap(AppModel(), expansions: epicExpansions(5)));

      expect(find.text('Expansions · Add to the main'), findsOneWidget);
      for (final id in [20, 21, 22]) {
        expect(tile(id), findsOneWidget);
      }
      expect(tile(23), findsNothing);
      expect(tile(24), findsNothing);
      expect(find.text('+2 more you own'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
      );
      await tester.tap(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
      );
      await tester.pump();

      expect(tile(23), findsOneWidget);
      expect(tile(24), findsOneWidget);
      expect(find.text('Show fewer'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
      );
      await tester.pump();

      expect(tile(23), findsNothing);
      expect(find.text('+2 more you own'), findsOneWidget);
    });

    testWidgets('regenerating collapses the full list again', (tester) async {
      await tester.pumpWidget(_wrap(AppModel(), expansions: epicExpansions(4)));

      await tester.ensureVisible(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
      );
      await tester.tap(
        find.byKey(const ValueKey('game-night-main-expansions-more')),
      );
      await tester.pump();
      expect(tile(23), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const ValueKey('game-night-regenerate')),
      );
      await tester.tap(find.byKey(const ValueKey('game-night-regenerate')));
      await tester.pump();

      expect(tile(23), findsNothing);
      expect(find.text('+1 more you own'), findsOneWidget);
    });

    testWidgets('no suggestion when no expansion fits the main', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            expansion(20, 'Quick: More', [1]),
          ],
        ),
      );

      expect(
        find.byKey(const ValueKey('game-night-main-expansions')),
        findsNothing,
      );
      expect(find.text('Quick: More'), findsNothing);
    });

    testWidgets('suggests owned expansions for the backup too', (tester) async {
      // Alt (id 4) is the backup in the default pool.
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            expansion(20, 'Epic: Rising Tide', [2]),
            expansion(40, 'Alt: Second Wind', [4]),
          ],
        ),
      );

      final backupCard = find.byKey(
        const ValueKey('game-night-backup-expansions'),
      );
      expect(backupCard, findsOneWidget);
      expect(find.text('Expansion · Add to the backup'), findsOneWidget);
      expect(
        find.descendant(of: backupCard, matching: find.text('Second Wind')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: backupCard, matching: find.text('Rising Tide')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('game-night-backup-expansion-40')),
        findsOneWidget,
      );
      expect(tile(20), findsOneWidget);
    });

    testWidgets('the backup card folds its own extras', (tester) async {
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            for (var i = 0; i < 4; i++) expansion(40 + i, 'Alt: Extra $i', [4]),
            ...epicExpansions(4),
          ],
        ),
      );
      Finder more(String prefix) =>
          find.byKey(ValueKey('$prefix-expansions-more'));

      await tester.ensureVisible(more('game-night-backup'));
      await tester.tap(more('game-night-backup'));
      await tester.pump();

      expect(
        find.byKey(const ValueKey('game-night-backup-expansion-43')),
        findsOneWidget,
      );
      // The main's extras stay folded.
      expect(tile(23), findsNothing);
    });

    testWidgets('no backup suggestion when none fits the backup', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          AppModel(),
          expansions: [
            expansion(20, 'Epic: Rising Tide', [2]),
          ],
        ),
      );

      expect(
        find.byKey(const ValueKey('game-night-backup-expansions')),
        findsNothing,
      );
    });

    testWidgets('no suggestion without expansions', (tester) async {
      await tester.pumpWidget(_wrap(AppModel()));

      expect(
        find.byKey(const ValueKey('game-night-main-expansions')),
        findsNothing,
      );
    });

    testWidgets('tapping a tile opens its expansion page', (tester) async {
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: _routedGameNight(
            AppModel(),
            expansions: [
              expansion(20, 'Epic Tide', [2]),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(tile(20));
      await tester.tap(tile(20));
      await tester.pumpAndSettle();

      expect(find.text('expansion Epic+Tide/20'), findsOneWidget);
    });
  });
}
