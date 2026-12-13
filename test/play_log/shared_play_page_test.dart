@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/play_log/shared_play.dart';
import 'package:how_many_mobile_meeple/play_log/shared_play_page.dart';
import 'package:how_many_mobile_meeple/storage/stored_preferences.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

final _play = PlayLogEntry(
  id: 'play-1',
  gameId: 266192,
  name: 'Wingspan',
  playedAt: DateTime(2026, 3, 4, 19),
  players: [
    PlayerResult(name: 'Ann', won: true, score: 80),
    PlayerResult(name: 'Bob', score: 71),
  ],
  location: 'Home',
);

void main() {
  late List<Uri> opened;

  void reset() {
    PlayLogService.resetForTesting();
    BgStatsLogging.instance = BgStatsLogging();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    reset();
    HttpRetryClient.setTestClient(
      SyncMockClient(
        // Any other request, such as for analytics, finds nothing to retry.
        (request) => request.url.path.startsWith('/plays/')
            ? http.Response('{"plays": [], "meta": {"complete": true}}', 200)
            : http.Response('', 404),
      ),
    );
    opened = [];
  });
  tearDown(() {
    reset();
    HttpRetryClient.resetTestClient();
  });

  Future<void> open(
    WidgetTester tester,
    String? data, {
    String? user,
    Map<int, PlayData> onBgg = const {},
  }) async {
    final model = AppModel()
      ..setPlaysForTest(playsData: onBgg, collectionGameIds: const {});
    addTearDown(model.dispose);
    if (user != null) {
      // Saved by an earlier visit, as the link opens this page first.
      final prefs = await SharedPreferences.getInstance();
      await StoredPreferences(prefs).saveItems(Items([Item(user)]), 1);
      await prefs.setString('primary_player', user);
    }
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => SharedPlayPage(data: data, openLink: opened.add),
        ),
        GoRoute(
          path: '/play-log',
          builder: (_, _) => const Scaffold(body: Text('History page')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the play, and saves it only when asked', (tester) async {
    await open(tester, sharedPlayData(_play));

    expect(find.text('Wingspan'), findsOneWidget);
    expect(find.textContaining('Home'), findsOneWidget);
    expect(find.text('Ann 🏆'), findsOneWidget);
    expect(find.text('71'), findsOneWidget);
    final service = await PlayLogService.instance();
    expect(service.entries, isEmpty);

    await tester.tap(find.text('Add to my plays'));
    await tester.pumpAndSettle();

    expect(service.entries.single.toJson(), _play.toJson());
    expect(find.text('History page'), findsOneWidget);
  });

  testWidgets('a play already saved is not added again', (tester) async {
    (await PlayLogService.instance()).logPlay(_play);
    await open(tester, sharedPlayData(_play));

    expect(find.text('Add to my plays'), findsNothing);
    await tester.tap(find.text('Already in your play history'));
    await tester.pumpAndSettle();
    expect(find.text('History page'), findsOneWidget);
    expect(PlayLogService.cached!.entries, hasLength(1));
  });

  testWidgets('puts the user under their own name', (tester) async {
    await open(tester, sharedPlayData(_play), user: 'bobby99');
    expect(find.text('Which one is you?'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to my plays'));
    await tester.pumpAndSettle();

    final players = PlayLogService.cached!.entries.single.players;
    expect(
      [for (final p in players) (p.name, p.username, p.score)],
      [('Ann', null, 80), ('bobby99', 'bobby99', 71)],
    );
  });

  testWidgets('asks who the user is only when it helps', (tester) async {
    await open(tester, sharedPlayData(_play), user: 'ann');
    expect(find.text('Which one is you?'), findsNothing);

    await open(tester, sharedPlayData(_play));
    expect(find.text('Which one is you?'), findsNothing);
  });

  testWidgets(
    'offers BG Stats on a phone, first when plays are logged there',
    (tester) async {
      double top(String label) => tester.getTopLeft(find.text(label)).dy;

      await open(tester, sharedPlayData(_play));
      expect(top('Add to my plays'), lessThan(top('Add to BG Stats')));
      await tester.tap(find.text('Add to BG Stats'));
      expect(opened, [bgStatsLink(_play)]);

      await tester.pumpWidget(const SizedBox());
      await BgStatsLogging.instance.setEnabled(true);
      await open(tester, sharedPlayData(_play));
      expect(top('Add to BG Stats'), lessThan(top('Add to my plays')));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('does not offer BG Stats on a computer', (tester) async {
    await open(tester, sharedPlayData(_play));
    expect(find.text('Add to BG Stats'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('says so when the link is broken', (tester) async {
    await open(tester, 'broken');
    expect(find.text("This link doesn't work"), findsOneWidget);
    expect(find.text('Add to my plays'), findsNothing);
  });

  testWidgets('knows the user by BGG username without asking', (tester) async {
    final play = _play.withPlayers([
      PlayerResult(name: 'Bob', username: 'Bobby99'),
    ]);
    await open(tester, sharedPlayData(play), user: 'bobby99');
    expect(find.text('Which one is you?'), findsNothing);
  });

  testWidgets("does not add the user's own BGG play again", (tester) async {
    final play = BggPlay(playId: 900, date: DateTime(2026, 5));
    final entry = playFromBgg(
      BggPlayRecord(gameId: 7, gameName: 'Catan', play: play),
    )!;
    await open(
      tester,
      sharedPlayData(entry),
      onBgg: {
        7: PlayData(gameId: 7, gameName: 'Catan', totalPlays: 1, plays: [play]),
      },
    );
    expect(find.text('Already in your play history'), findsOneWidget);
    expect(find.text('Add to my plays'), findsNothing);
  });
}
