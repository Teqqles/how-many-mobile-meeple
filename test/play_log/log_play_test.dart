@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/game_search_service.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/log_play.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/play_log/share_play_dialog.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_service.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

PlayData _played(int id, String name) => PlayData(
  gameId: id,
  gameName: name,
  totalPlays: 1,
  plays: [BggPlay(playId: id, date: DateTime(2026, 1, id))],
);

void main() {
  late AppModel model;

  void resetServices() {
    BgStatsLogging.instance = BgStatsLogging();
    PlayLogService.resetForTesting();
    FavouritesService.resetForTesting();
    RecentlyViewedService.resetForTesting();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    resetServices();
    HttpRetryClient.setTestClient(
      SyncMockClient((_) => http.Response('', 404)),
    );
  });
  tearDown(() {
    resetServices();
    HttpRetryClient.resetTestClient();
    GameSearchService.resetTestClient();
  });

  /// Opens the drawer and taps Log a Play, with [games] as past plays.
  Future<void> openPicker(
    WidgetTester tester, {
    Map<int, String> games = const {1: 'Wingspan', 2: 'Azul'},
  }) async {
    model = AppModel()
      ..setPlaysForTest(
        playsData: {
          for (final MapEntry(key: id, value: name) in games.entries)
            id: _played(id, name),
        },
        collectionGameIds: const {},
      );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(
          home: Scaffold(
            drawer: const FeatureDrawer(),
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => Scaffold.of(context).openDrawer(),
                child: const Text('Open Drawer'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Drawer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log a Play'));
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  void answerSearch(http.Response Function() respond) =>
      GameSearchService.setTestClient(SyncMockClient((_) => respond()));

  testWidgets('picks a known game and logs a play of it', (tester) async {
    await openPicker(tester);
    expect(find.text('What did you play?'), findsOneWidget);

    await type(tester, 'win');
    expect(find.text('Azul'), findsNothing);
    await tester.tap(find.text('Wingspan'));
    await tester.pumpAndSettle();

    expect(find.text('Log a play'), findsOneWidget);
    expect(find.text('Wingspan'), findsOneWidget);
    await tester.tap(find.text('Save play'));
    await tester.pumpAndSettle();

    final entry = PlayLogService.cached!.entries.single;
    expect((entry.gameId, entry.name), (1, 'Wingspan'));
    expect(find.text('Logged a play of Wingspan'), findsOneWidget);

    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SharePlayDialog>(find.byType(SharePlayDialog)).entry,
      entry,
    );
  });

  group('with plays logged in BG Stats', () {
    late List<String> opened;
    setUp(() {
      opened = [];
      BgStatsLogging.instance = BgStatsLogging(
        openLink: (link) => opened.add('$link'),
      );
    });

    testWidgets('Log a Play opens BG Stats', (tester) async {
      await BgStatsLogging.instance.setEnabled(true);
      await openPicker(tester);

      expect(opened, ['https://app.bgstatsapp.com/addPlay.html']);
      expect(find.text('What did you play?'), findsNothing);
    });

    testWidgets('a known game is chosen there already', (tester) async {
      await BgStatsLogging.instance.setEnabled(true);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => logPlayOf(context, (
                id: 36218,
                name: 'Dominion',
                thumbnail: null,
              )),
              child: const Text('Played it'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Played it'));
      await tester.pumpAndSettle();

      expect(opened, ['https://app.bgstatsapp.com/addPlay.html?gameId=36218']);
      expect(find.text('Log a play'), findsNothing);
    });
  });

  testWidgets('keeps the BGG username of a suggested player', (tester) async {
    await openPicker(tester);
    model.setPlaysForTest(
      playsData: {
        1: PlayData(
          gameId: 1,
          gameName: 'Wingspan',
          totalPlays: 1,
          plays: [
            BggPlay(
              playId: 1,
              date: DateTime(2026),
              players: [BggPlayer(name: 'Ann Lee', username: 'annl')],
            ),
          ],
        ),
      },
      collectionGameIds: const {},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wingspan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ann Lee'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save play'));
    await tester.tap(find.text('Save play'));
    await tester.pumpAndSettle();

    final player = PlayLogService.cached!.entries.single.players.single;
    expect((player.name, player.username), ('Ann Lee', 'annl'));
  });

  testWidgets('dismissing the picker logs nothing', (tester) async {
    await openPicker(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('What did you play?'), findsNothing);
    expect(find.text('Log a play'), findsNothing);
  });

  testWidgets('searches BGG only when asked, for an unknown game', (
    tester,
  ) async {
    var searches = 0;
    answerSearch(() {
      searches++;
      return http.Response(
        jsonEncode([
          {'id': 1, 'name': 'Wingspan'},
          {'id': 9, 'name': 'Wingspan Asia'},
        ]),
        200,
      );
    });
    await openPicker(tester);
    await type(tester, 'wingspan');
    expect(searches, 0);

    await tester.tap(find.text('Search BoardGameGeek for "wingspan"'));
    await tester.pumpAndSettle();

    expect(searches, 1);
    expect(find.text('Wingspan'), findsOneWidget, reason: 'not listed twice');
    await tester.tap(find.text('Wingspan Asia'));
    await tester.pumpAndSettle();
    expect(find.text('Log a play'), findsOneWidget);
  });

  testWidgets('drops search results once the text changes', (tester) async {
    answerSearch(
      () => http.Response(
        jsonEncode([
          {'id': 9, 'name': 'Strasbourg'},
        ]),
        200,
      ),
    );
    await openPicker(tester);
    await type(tester, 'stras');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Strasbourg'), findsOneWidget);

    await type(tester, 'brass');
    expect(find.text('Strasbourg'), findsNothing);
    expect(find.text('Search BoardGameGeek for "brass"'), findsOneWidget);
  });

  testWidgets('a failed search can be tried again', (tester) async {
    var fail = true;
    answerSearch(
      () => fail
          ? http.Response('', 503)
          : http.Response(
              jsonEncode([
                {'id': 9, 'name': 'Strasbourg'},
              ]),
              200,
            ),
    );
    await openPicker(tester);
    await type(tester, 'stras');
    await tester.tap(find.text('Search BoardGameGeek for "stras"'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't search BoardGameGeek"), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Tap to try again'));
    await tester.pumpAndSettle();
    expect(find.text('Strasbourg'), findsOneWidget);
  });

  testWidgets('works with nothing known yet', (tester) async {
    await openPicker(tester, games: const {});
    expect(find.text('Type the name of the game you played'), findsOneWidget);
    await type(tester, 'ab');
    expect(find.text('Keep typing to search BoardGameGeek'), findsOneWidget);
  });
}
