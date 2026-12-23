@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

Widget _buildTestApp({AppModel? model}) {
  final appModel = model ?? AppModel();
  addTearDown(appModel.dispose);
  return ChangeNotifierProvider<AppModel>.value(
    value: appModel,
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
  );
}

/// A model whose primary player played something last month.
AppModel _withRecentPlays() => AppModel()
  ..setPlaysForTest(
    playsData: {
      1: PlayData(
        gameId: 1,
        gameName: 'Catan',
        totalPlays: 1,
        plays: [
          BggPlay(
            playId: 1,
            date: DateTime.now().subtract(const Duration(days: 30)),
          ),
        ],
      ),
    },
    collectionGameIds: {1},
  );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Adding a collection seeds filter defaults from analytics; a 404 resolves
    // that fetch synchronously to a final result, so no retry timer is armed.
    HttpRetryClient.setTestClient(
      SyncMockClient((_) => http.Response('', 404)),
    );
  });
  tearDown(HttpRetryClient.resetTestClient);

  group('FeatureDrawer', () {
    testWidgets('displays Play section header', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Play'), findsOneWidget);
    });

    testWidgets('displays Discover section header', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Discover'), findsOneWidget);
    });

    testWidgets('offers cafes without any sources', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('BG Cafe'), findsOneWidget);
    });

    testWidgets('displays My Games section header', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('My Games'), findsOneWidget);
    });

    testWidgets('displays Quick Pick in Play section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Quick Pick'), findsOneWidget);
    });

    testWidgets('displays Random Game in Play section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Random Game'), findsOneWidget);
    });

    testWidgets('displays View List in Play section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('View List'), findsOneWidget);
    });

    testWidgets('displays Shelf of Shame when plays are recent', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp(model: _withRecentPlays()));
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Shelf of Shame'), findsOneWidget);
      expect(find.text('My Collection'), findsNothing);
      // Still under Discover, above Collection Insights.
      expect(
        tester.getTopLeft(find.text('Shelf of Shame')).dy,
        lessThan(tester.getTopLeft(find.text('Collection Insights')).dy),
      );
      await tester.scrollUntilVisible(
        find.text('Play History'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Play History'), findsOneWidget);
    });

    testWidgets('offers a plain collection without recent plays', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('My Collection'), findsOneWidget);
      expect(find.text('Shelf of Shame'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Favourites'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Play History'), findsNothing);
    });

    testWidgets('lists My Collection under My Games', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('My Collection'), greaterThan(top('My Games')));
      expect(top('My Collection'), lessThan(top('Favourites')));
      expect(top('Collection Insights'), lessThan(top('My Games')));
    });

    testWidgets('keeps Year in Review for a collection that grew', (
      tester,
    ) async {
      final model = AppModel();
      await model.setTrackPlays(false);
      model.setPlaysForTest(
        playsData: {},
        collectionGameIds: {1},
        collectionBaseGames: [
          Game(
            id: 1,
            name: 'Catan',
            maxPlayers: 4,
            minPlayers: 3,
            maxPlaytime: 90,
            imageUrl: '',
            averageRating: 7,
            averageWeight: 2,
            lastModified: DateTime(2026, 3, 1),
          ),
        ],
      );
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Year in Review'), findsOneWidget);
    });

    testWidgets('hides play features when play tracking is off', (
      tester,
    ) async {
      final model = _withRecentPlays();
      await model.setTrackPlays(false);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('My Collection'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Favourites'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Play History'), findsNothing);
    });

    testWidgets('displays Collection Insights in Discover section', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Collection Insights'), findsOneWidget);
    });

    testWidgets(
      'shows collection-specific snackbar when tapping Collection Insights without collection',
      (tester) async {
        final model = AppModel();
        await model.addItem(Item('trending', itemType: ItemType.hotList));

        await tester.pumpWidget(_buildTestApp(model: model));
        await tester.tap(find.text('Open Drawer'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Collection Insights'));
        await tester.pumpAndSettle();

        expect(find.text('Add a BGG collection first'), findsOneWidget);
      },
    );

    testWidgets('displays Favourites in My Games section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Favourites'), findsOneWidget);
    });

    testWidgets('hides Year in Review with no year to review', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      expect(find.text('Year in Review'), findsNothing);
    });

    testWidgets('displays Ignored Games in My Games section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Ignored Games'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Ignored Games'), findsOneWidget);
    });

    testWidgets('displays Board Game News in My Games section', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Board Game News'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Board Game News'), findsOneWidget);
    });

    testWidgets('shows snackbar when tapping Quick Pick with no sources', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Quick Pick'));
      await tester.pumpAndSettle();

      expect(find.text('Add a source first'), findsOneWidget);
    });

    testWidgets('shows snackbar when tapping Random Game with no sources', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Random Game'));
      await tester.pumpAndSettle();

      expect(find.text('Add a source first'), findsOneWidget);
    });

    testWidgets('shows snackbar when tapping View List with no sources', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('View List'));
      await tester.pumpAndSettle();

      expect(find.text('Add a source first'), findsOneWidget);
    });

    testWidgets(
      'shows collection-specific snackbar when tapping My Collection without collection',
      (tester) async {
        final model = AppModel();
        await model.addItem(Item('trending', itemType: ItemType.hotList));

        await tester.pumpWidget(_buildTestApp(model: model));
        await tester.tap(find.text('Open Drawer'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('My Collection'));
        await tester.pumpAndSettle();

        expect(find.text('Add a BGG collection first'), findsOneWidget);
      },
    );

    testWidgets('Play items are enabled when sources exist', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));

      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open Drawer'));
      await tester.pumpAndSettle();

      final quickPickTile = tester.widget<ListTile>(
        find.ancestor(
          of: find.text('Quick Pick'),
          matching: find.byType(ListTile),
        ),
      );
      expect(quickPickTile.onTap, isNotNull);
    });
  });
}
