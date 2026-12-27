@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/components/more_plays_notice.dart';
import 'package:how_many_mobile_meeple/favourites/kept_games_service.dart';
import 'package:how_many_mobile_meeple/meeple_theme.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/shelf_of_shame/shelf_of_shame_page.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_api_client.dart';

final _lastMonth = DateTime.now()
    .subtract(const Duration(days: 30))
    .toIso8601String()
    .substring(0, 10);

Map<String, dynamic> _gameJson(
  int id,
  String name, {
  int maxPlayers = 4,
  double weight = 2.5,
}) => {
  'id': id,
  'name': name,
  'minplayers': 2,
  'maxplayers': maxPlayers,
  'maxplaytime': 60,
  'image': '',
  'thumbnail': null,
  'stats': {'average': 7.5, 'averageweight': weight},
  'lastmodified': '2015-01-01',
};

/// Azul is played by four, lately. Lairs seats two and Speakeasy is heavy,
/// both unplayed; Catan is unplayed with nothing else against it.
final _collection = [
  _gameJson(1, 'Azul'),
  _gameJson(2, 'Catan'),
  _gameJson(3, 'Lairs', maxPlayers: 2, weight: 4),
  _gameJson(4, 'Speakeasy', weight: 4.4),
];

final _plays = [
  {
    'game_id': 1,
    'game_name': 'Azul',
    'total_plays': 1,
    'plays': [
      {
        'play_id': 1,
        'date': _lastMonth,
        'players': [
          {'name': 'testuser', 'username': 'testuser'},
          for (final name in ['Ann', 'Bob', 'Cat']) {'name': name},
        ],
      },
    ],
  },
];

Future<AppModel> _pumpShelf(
  WidgetTester tester, {
  List<Map<String, dynamic>>? collection,
  bool playsComplete = true,
  String? username,
  ThemeData? theme,
  bool coldOpen = false,
}) async {
  HttpRetryClient.setTestClient(
    mockApiClient(
      collection: collection ?? _collection,
      plays: _plays,
      playsComplete: playsComplete,
      retryAfterSeconds: 600,
    ),
  );
  final model = AppModel();
  addTearDown(model.dispose);
  if (!coldOpen) {
    await model.addItem(Item('testuser'));
    model.hasLoadedPersistedData = true;
  }
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: MaterialApp(
        theme: theme,
        home: ShelfOfShamePage(username: username),
      ),
    ),
  );
  // Not pumpAndSettle: the waiting state's spinner never settles.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return model;
}

Future<void> _openTradePile(WidgetTester tester) async {
  await tester.tap(find.text('Trade pile'));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void reset() {
    PlaysService.clearCache();
    PlayLogService.resetForTesting();
    KeptGamesService.resetForTesting();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    reset();
    HttpRetryClient.setDelayFunction((_) async {});
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    reset();
  });

  group('opened first, by a refresh or a direct link', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'bgg-item-0': jsonEncode(Item('testuser')),
        'primary_player': 'testuser',
        ShelfOfShamePage.viewKey: ShelfView.tradePile.name,
      });
    });

    for (final username in ['testuser', null]) {
      testWidgets('knows your own shelf (username: $username)', (tester) async {
        await _pumpShelf(tester, username: username, coldOpen: true);

        expect(find.byKey(const ValueKey('shelf-view-toggle')), findsOneWidget);
        expect(find.textContaining('to consider trading'), findsOneWidget);
        expect(find.textContaining('Viewing'), findsNothing);
      });
    }

    testWidgets("still knows someone else's", (tester) async {
      await _pumpShelf(tester, username: 'someoneelse', coldOpen: true);

      expect(find.textContaining("Viewing someoneelse's"), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('shelf-view-toggle')), findsNothing);
    });
  });

  for (final palette in MeepleTheme.darkPalettes) {
    testWidgets('Keep it reads clearly on dark ${palette.surface}', (
      tester,
    ) async {
      await _pumpShelf(tester, theme: MeepleTheme.dark(palette));
      await _openTradePile(tester);

      final label = tester.renderObject<RenderParagraph>(
        find.text('Keep it').first,
      );
      // WCAG AA for text, on the lighter of the alternating rows.
      final text = label.text.style!.color!.computeLuminance();
      final row = palette.zebra.computeLuminance();
      expect((text + 0.05) / (row + 0.05), greaterThanOrEqualTo(4.5));
    });
  }

  testWidgets('opens on Unplayed and switches to the trade pile', (
    tester,
  ) async {
    await _pumpShelf(tester);
    expect(find.textContaining('3 unplayed'), findsOneWidget);
    expect(find.text('Catan'), findsOneWidget);

    await _openTradePile(tester);

    expect(find.text('testuser • 2 to consider trading'), findsOneWidget);
    expect(find.text('Catan'), findsNothing);
    expect(find.text('Azul'), findsNothing);
    expect(find.textContaining('Unplayed '), findsNWidgets(2));
    expect(find.text("Doesn't seat 4"), findsOneWidget);
    expect(find.text('Heavier than you play'), findsNWidgets(2));
    // Two reasons beat one.
    expect(
      tester.getTopLeft(find.text('Lairs')).dy,
      lessThan(tester.getTopLeft(find.text('Speakeasy')).dy),
    );
  });

  testWidgets('remembers the view', (tester) async {
    await _pumpShelf(tester);
    await _openTradePile(tester);
    await tester.pumpWidget(const SizedBox());

    await _pumpShelf(tester);

    expect(find.textContaining('to consider trading'), findsOneWidget);
  });

  testWidgets('ignores a remembered view it does not know', (tester) async {
    SharedPreferences.setMockInitialValues({
      ShelfOfShamePage.viewKey: 'somethingElse',
    });
    await _pumpShelf(tester);
    expect(find.textContaining('3 unplayed'), findsOneWidget);
  });

  testWidgets('Keep it hides a game, and Undo brings it back', (tester) async {
    await _pumpShelf(tester);
    await _openTradePile(tester);

    await tester.tap(find.byKey(const ValueKey('trade-keep-3')));
    await tester.pumpAndSettle();

    expect(find.text('Lairs'), findsNothing);
    expect(find.text('Keeping Lairs'), findsOneWidget);
    expect(find.text("Games you're keeping (1)"), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Lairs'), findsOneWidget);
    expect(find.textContaining("Games you're keeping"), findsNothing);
  });

  testWidgets('a kept game stays kept, and can be put back later', (
    tester,
  ) async {
    await _pumpShelf(tester);
    await _openTradePile(tester);
    await tester.tap(find.byKey(const ValueKey('trade-keep-3')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    KeptGamesService.resetForTesting();

    await _pumpShelf(tester);
    expect(find.text('Lairs'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('trade-kept-header')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('trade-put-back-3')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trade-keep-3')), findsOneWidget);
    expect(find.textContaining("Games you're keeping"), findsNothing);
  });

  testWidgets('says when there is nothing to trade', (tester) async {
    await _pumpShelf(tester, collection: _collection.take(2).toList());
    await _openTradePile(tester);

    expect(find.text('Nothing to trade'), findsOneWidget);
    expect(find.text("Everything's earning its place."), findsOneWidget);
    expect(find.textContaining('to consider trading'), findsNothing);
  });

  testWidgets('waits for the whole play history', (tester) async {
    final model = await _pumpShelf(tester, playsComplete: false);
    await _openTradePile(tester);

    expect(find.text('Still fetching your plays'), findsOneWidget);
    expect(find.text(MorePlaysNotice.message), findsNothing);
    expect(find.text('Lairs'), findsNothing);

    // Stops the model asking for the rest once the test is over.
    await tester.pumpWidget(const SizedBox());
    model.primaryPlayer = null;
  });

  testWidgets('folds owned expansions under their game', (tester) async {
    await _pumpShelf(
      tester,
      collection: [
        ..._collection,
        {
          ..._gameJson(20, 'Speakeasy: Jazz'),
          'expansion': true,
          'expands': [4],
        },
      ],
    );
    await _openTradePile(tester);

    await tester.tap(find.byKey(const ValueKey('trade-expansions-toggle-4')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('trade-expansions-4')), findsOneWidget);
    expect(find.text('Jazz'), findsOneWidget);
  });

  testWidgets("has no toggle on someone else's shelf", (tester) async {
    SharedPreferences.setMockInitialValues({
      ShelfOfShamePage.viewKey: ShelfView.tradePile.name,
    });
    await _pumpShelf(tester, username: 'linkeduser');

    expect(find.byKey(const ValueKey('shelf-view-toggle')), findsNothing);
    expect(find.textContaining("Viewing linkeduser's shelf"), findsOneWidget);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpShelf(tester);
    await _openTradePile(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Lairs'), findsOneWidget);
  });
}
