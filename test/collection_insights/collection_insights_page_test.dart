@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/collection_insights/collection_insights_page.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/insights_charts.dart';
import 'package:how_many_mobile_meeple/components/loading_screen.dart';
import 'package:how_many_mobile_meeple/model/collection_analytics.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

Widget _buildTestWidget(AppModel model) {
  return MaterialApp(
    home: ChangeNotifierProvider.value(
      value: model,
      child: const CollectionInsightsPage(),
    ),
  );
}

Map<String, dynamic> _fullBody() => {
  'summary': {
    'total_games': 113,
    'base_games': 85,
    'expansions': 28,
    'average_rating': 7.39,
    'median_rating': 7.42,
    'average_weight': 2.3,
  },
  'complexity_distribution': [
    {'label': 'light [0, 2.0)', 'count': 40},
    {'label': 'heavy [4.0+)', 'count': 2},
  ],
  'playtime_distribution': [
    {'label': 'filler [0, 30)', 'count': 14},
    {'label': 'short [30, 60)', 'count': 32},
  ],
  'player_count_coverage': [
    {'player_count': 2, 'best_or_recommended': 82, 'supported': 103},
    {'player_count': 4, 'best_or_recommended': 99, 'supported': 109},
  ],
  'top_mechanics': [
    {'name': 'Hand Management', 'count': 43},
    {'name': 'Dice Rolling', 'count': 38},
  ],
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    HttpRetryClient.setDelayFunction((_) async {});
    HttpRetryClient.setTestClient(
      SyncMockClient((_) => http.Response('[]', 200)),
    );
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
  });

  testWidgets('shows the title', (tester) async {
    final model = AppModel();
    await tester.pumpWidget(_buildTestWidget(model));
    expect(find.text('Collection Insights'), findsOneWidget);
  });

  testWidgets('shows a soft empty state when analytics are absent', (
    tester,
  ) async {
    final model = AppModel()..hasLoadedPersistedData = true;
    await tester.pumpWidget(_buildTestWidget(model));

    expect(find.byType(HorizontalBarChart), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.textContaining('once'), findsOneWidget);
  });

  testWidgets('loads the saved player when opened first', (tester) async {
    SharedPreferences.setMockInitialValues({
      'bgg-item-0': jsonEncode(Item('testuser')),
      'primary_player': 'testuser',
    });
    HttpRetryClient.setTestClient(
      SyncMockClient(
        (request) => http.Response(switch (request.url.path) {
          final path when path.endsWith('/analytics') => jsonEncode(
            _fullBody(),
          ),
          final path when path.startsWith('/plays/') =>
            '{"plays": [], "meta": {"complete": true}}',
          _ => '[]',
        }, 200),
      ),
    );
    final model = AppModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(_buildTestWidget(model));

    expect(find.byType(LoadingScreen), findsOneWidget);
    expect(find.text('Insights are on their way'), findsNothing);

    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(model.primaryPlayer, 'testuser');
    expect(find.byType(InsightsSummaryGrid), findsOneWidget);
  });

  testWidgets('says what to do when opened first with nothing saved', (
    tester,
  ) async {
    final model = AppModel();
    addTearDown(model.dispose);
    await tester.pumpWidget(_buildTestWidget(model));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(LoadingScreen), findsNothing);
    expect(find.text('Insights are on their way'), findsOneWidget);
  });

  testWidgets('renders the dashboard when analytics are present', (
    tester,
  ) async {
    final model = AppModel();
    model.setCollectionAnalyticsForTest(
      CollectionAnalytics.fromJson(_fullBody()),
    );

    await tester.pumpWidget(_buildTestWidget(model));

    // Summary grid.
    expect(find.byType(InsightsSummaryGrid), findsOneWidget);
    expect(find.text('113'), findsOneWidget);
    // Section headings.
    expect(find.text('Complexity'), findsOneWidget);
    expect(find.text('Play Time'), findsOneWidget);
    // Chart content near the top.
    expect(find.text('light'), findsOneWidget);
    expect(find.text('filler'), findsOneWidget);

    // Sections further down the lazy list — scroll them into view.
    final listView = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Player Counts'),
      200,
      scrollable: listView,
    );
    expect(find.byType(PlayerCoverageChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Top Mechanics'),
      200,
      scrollable: listView,
    );
    expect(find.text('Hand Management'), findsOneWidget);
  });

  testWidgets('includes BGG attribution', (tester) async {
    final model = AppModel();
    model.setCollectionAnalyticsForTest(
      CollectionAnalytics.fromJson(_fullBody()),
    );

    await tester.pumpWidget(_buildTestWidget(model));

    await tester.scrollUntilVisible(
      find.byType(BGGAttribution),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(BGGAttribution), findsOneWidget);
  });

  testWidgets('renders play sections once plays have loaded', (tester) async {
    final model = AppModel();
    model.setCollectionAnalyticsForTest(
      CollectionAnalytics.fromJson(_fullBody()),
    );
    model.setPlaysForTest(
      collectionGameIds: {1, 2, 3},
      playsData: {
        1: PlayData(
          gameId: 1,
          gameName: 'Gloomhaven',
          totalPlays: 5,
          plays: [BggPlay(playId: 1, date: DateTime(2026, 1, 1), length: 120)],
        ),
        2: PlayData(
          gameId: 2,
          gameName: 'Azul',
          totalPlays: 1,
          plays: [BggPlay(playId: 2, date: DateTime(2025, 1, 1), length: 30)],
        ),
      },
    );

    await tester.pumpWidget(_buildTestWidget(model));

    // Backlog donut lives in the Overview card near the top.
    expect(find.text('Played'), findsOneWidget);
    expect(find.text('Unplayed'), findsOneWidget);

    final listView = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('insights-play-calendar')),
      200,
      scrollable: listView,
    );
    expect(find.text('Play Calendar'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Most Played'),
      200,
      scrollable: listView,
    );
    expect(find.text('Gloomhaven'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Plays Per Year'),
      200,
      scrollable: listView,
    );
    expect(find.byType(PlaysPerYearChart), findsOneWidget);
    expect(find.text('From collection'), findsOneWidget);
  });

  group('expansions section', () {
    Game expansion(int id, int baseId) => Game(
      id: id,
      name: 'Expansion $id',
      maxPlayers: 4,
      minPlayers: 2,
      maxPlaytime: 30,
      imageUrl: '',
      averageRating: 7,
      averageWeight: 2,
      isExpansion: true,
      expands: [baseId],
    );

    Game base(int id, String name) => Game(
      id: id,
      name: name,
      maxPlayers: 4,
      minPlayers: 1,
      maxPlaytime: 60,
      imageUrl: '',
      averageRating: 8,
      averageWeight: 3,
    );

    testWidgets('sums up the owned expansions and the most expanded', (
      tester,
    ) async {
      final model = AppModel();
      model.setCollectionAnalyticsForTest(
        CollectionAnalytics.fromJson(_fullBody()),
      );
      model.setPlaysForTest(
        collectionGameIds: {1, 2},
        collectionBaseGames: [base(1, 'Gloomhaven'), base(2, 'Azul')],
        playsData: {
          1: PlayData(
            gameId: 1,
            gameName: 'Gloomhaven',
            totalPlays: 5,
            plays: [
              BggPlay(
                playId: 1,
                date: DateTime.now().subtract(const Duration(days: 30)),
              ),
            ],
          ),
        },
        ownedExpansions: [expansion(10, 1), expansion(11, 1), expansion(20, 2)],
      );

      await tester.pumpWidget(_buildTestWidget(model));
      final section = find.byKey(const ValueKey('insights-expansions'));
      await tester.scrollUntilVisible(
        section,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      Finder inSection(String text) =>
          find.descendant(of: section, matching: find.text(text));
      expect(inSection('Expansions Owned'), findsOneWidget);
      expect(inSection('3'), findsOneWidget);
      expect(inSection('Games Expanded'), findsOneWidget);
      expect(inSection('Expanded, Unplayed'), findsOneWidget);
      expect(inSection('Gloomhaven'), findsOneWidget);
      expect(inSection('Azul'), findsOneWidget);
    });

    testWidgets('leaves out play counts without recent plays', (tester) async {
      final model = AppModel();
      model.setCollectionAnalyticsForTest(
        CollectionAnalytics.fromJson(_fullBody()),
      );
      model.setPlaysForTest(
        collectionGameIds: {1, 2},
        collectionBaseGames: [base(1, 'Gloomhaven'), base(2, 'Azul')],
        playsData: {
          1: PlayData(
            gameId: 1,
            gameName: 'Gloomhaven',
            totalPlays: 5,
            plays: [BggPlay(playId: 1, date: DateTime(2019, 3, 1))],
          ),
        },
        ownedExpansions: [expansion(10, 1), expansion(20, 2)],
      );

      await tester.pumpWidget(_buildTestWidget(model));
      final section = find.byKey(const ValueKey('insights-expansions'));
      await tester.scrollUntilVisible(
        section,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(
        find.descendant(of: section, matching: find.text('Expanded, Unplayed')),
        findsNothing,
      );
      expect(find.text('Play Activity'), findsNothing);
      expect(
        find.byKey(const ValueKey('insights-play-calendar')),
        findsNothing,
      );
    });

    testWidgets('is absent without owned expansions', (tester) async {
      final model = AppModel();
      model.setCollectionAnalyticsForTest(
        CollectionAnalytics.fromJson(_fullBody()),
      );

      await tester.pumpWidget(_buildTestWidget(model));

      expect(
        find.byKey(const ValueKey('insights-expansions'), skipOffstage: false),
        findsNothing,
      );
    });
  });

  testWidgets('re-renders when analytics arrive after the first build', (
    tester,
  ) async {
    final model = AppModel();
    await tester.pumpWidget(_buildTestWidget(model));

    expect(find.byType(InsightsSummaryGrid), findsNothing);

    model.setCollectionAnalyticsForTest(
      CollectionAnalytics.fromJson(_fullBody()),
    );
    await tester.pump();

    expect(find.byType(InsightsSummaryGrid), findsOneWidget);
  });
}
