@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/components/loading_screen.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/network_content_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/sync_mock_client.dart';

class _TestNetworkWidget extends NetworkWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: loadNetworkContent(
        (context, model) => model.bggCache.games.games.isEmpty
            ? const Text('Game content loaded')
            : Text('${model.bggCache.games.games.length} games'),
      ),
    );
  }
}

Map<String, dynamic> _game(int id) => {
  'id': id,
  'name': 'Game $id',
  'minplayers': 1,
  'maxplayers': 4,
  'maxplaytime': 60,
  'image': '',
  'stats': {'average': 7.0, 'averageweight': 2.0},
};

Widget _buildTestWidget(AppModel model) {
  return ChangeNotifierProvider<AppModel>.value(
    value: model,
    child: MaterialApp(home: _TestNetworkWidget()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NetworkWidget', () {
    group('error messages', () {
      test('errorForItems returns hot list message when only hot items', () {
        final model = AppModel();
        model.items.itemList.add(Item('hot', itemType: ItemType.hotList));

        expect(
          NetworkWidget.errorForItems(model),
          'Unable to load trending games - BGG may be unavailable',
        );
      });

      test('errorForItems returns collection message when only BGG items', () {
        final model = AppModel();
        model.items.itemList.add(
          Item('user123', itemType: ItemType.collection),
        );

        expect(
          NetworkWidget.errorForItems(model),
          'One or more of your collections or geeklists cannot be loaded',
        );
      });

      test('errorForItems returns generic message when mixed items', () {
        final model = AppModel();
        model.items.itemList.add(Item('hot', itemType: ItemType.hotList));
        model.items.itemList.add(
          Item('user123', itemType: ItemType.collection),
        );

        expect(
          NetworkWidget.errorForItems(model),
          NetworkWidget.pageErrorOneOrMoreItemsInvalid,
        );
      });
    });

    group('no sources state', () {
      testWidgets('shows empty state when items are empty and data loaded', (
        tester,
      ) async {
        final model = AppModel();
        model.hasLoadedPersistedData = true;

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pumpAndSettle();

        expect(find.text('No game sources set up yet'), findsOneWidget);
        expect(
          find.text('Add a BGG collection or geeklist to get started'),
          findsOneWidget,
        );
        expect(find.text('Go to Home'), findsOneWidget);
      });
    });

    group('loading state', () {
      testWidgets('shows finding games text during initial load', (
        tester,
      ) async {
        final model = AppModel();

        await tester.pumpWidget(_buildTestWidget(model));

        expect(find.byType(LoadingScreen), findsOneWidget);
      });
    });

    group('partly loaded sources', () {
      late List<http.Response> answers;

      setUp(() {
        HttpRetryClient.setDelayFunction((_) async {});
        HttpRetryClient.setTestClient(
          SyncMockClient((_) => answers.removeAt(0)),
        );
      });

      tearDown(() {
        HttpRetryClient.resetTestClient();
        HttpRetryClient.resetDelayFunction();
        PartialLoads.instance.reset();
      });

      http.Response serve(List<int> ids, {String? progress}) => http.Response(
        jsonEncode([for (final id in ids) _game(id)]),
        200,
        headers: {
          if (progress != null) ...{
            'bgg-complete': 'false',
            'bgg-progress': progress,
          },
        },
      );

      testWidgets('shows what has loaded, then fills in the rest', (
        tester,
      ) async {
        answers = [
          serve([1], progress: '1/2'),
          serve([1, 2]),
        ];
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();

        expect(find.text('1 games'), findsOneWidget);
        expect(
          find.text('Still loading from BoardGameGeek: 1 of 2 games so far'),
          findsOneWidget,
        );

        await tester.pump(PartialLoads.defaultRetryAfter);
        await tester.pump();
        await tester.pump();

        expect(find.text('2 games'), findsOneWidget);
        expect(find.textContaining('Still loading'), findsNothing);
        expect(answers, isEmpty);
      });

      testWidgets('keeps loading while nothing has been cached yet', (
        tester,
      ) async {
        answers = [
          serve([], progress: '0/2'),
          serve([1, 2]),
        ];
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();

        expect(find.byType(LoadingScreen), findsOneWidget);
        expect(
          find.text(NetworkWidget.pageErrorNoGamesAvailable),
          findsNothing,
        );
      });

      testWidgets('comes back for more within seconds at first', (
        tester,
      ) async {
        answers = [
          serve([1], progress: '1/2'),
          serve([1, 2]),
        ];
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();
        expect(find.text('1 games'), findsOneWidget);

        await tester.pump(PartialLoads.firstTopUp);
        await tester.pump();
        await tester.pump();

        expect(find.text('2 games'), findsOneWidget);
        expect(answers, isEmpty);
      });

      testWidgets('keeps loading through more empty parts', (tester) async {
        answers = [
          serve([], progress: '0/2'),
          serve([], progress: '0/2'),
          serve([1, 2]),
        ];
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();
        await tester.pump(PartialLoads.firstTopUp);
        await tester.pump();
        await tester.pump();

        expect(find.byType(LoadingScreen), findsOneWidget);
        expect(find.text('Game content loaded'), findsNothing);

        await tester.pump(PartialLoads.firstTopUp);
        await tester.pump();
        await tester.pump();

        expect(find.text('2 games'), findsOneWidget);
        expect(answers, isEmpty);
      });

      testWidgets('shows a ready source without waiting on a slow one', (
        tester,
      ) async {
        var bobReady = false;
        HttpRetryClient.setTestClient(
          SyncMockClient((request) {
            if (request.url.path.endsWith('/bob')) {
              return bobReady ? serve([2]) : http.Response('processing', 202);
            }
            return serve([1]);
          }),
        );
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.addAll([
            Item('alice', itemType: ItemType.collection),
            Item('bob', itemType: ItemType.collection),
          ]);

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();

        expect(find.text('1 games'), findsOneWidget);
        expect(
          find.text('Still loading from BoardGameGeek: more games on the way'),
          findsOneWidget,
        );

        bobReady = true;
        await tester.pump(PartialLoads.firstTopUp);
        await tester.pump();
        await tester.pump();

        expect(find.text('2 games'), findsOneWidget);
        expect(find.textContaining('Still loading'), findsNothing);
      });

      testWidgets('gives up on a source that never starts loading', (
        tester,
      ) async {
        HttpRetryClient.setTestClient(
          SyncMockClient((_) => http.Response('processing', 202)),
        );
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();
        expect(find.byType(LoadingScreen), findsOneWidget);

        final cycles =
            PartialLoads.giveUpAfter.inSeconds ~/
                PartialLoads.firstTopUp.inSeconds +
            2;
        for (var i = 0; i < cycles; i++) {
          await tester.pump(PartialLoads.firstTopUp);
          await tester.pump();
          await tester.pump();
        }

        expect(find.text(NetworkWidget.errorForItems(model)), findsOneWidget);
      });

      testWidgets('shows how far loading has got while nothing can show', (
        tester,
      ) async {
        answers = [
          serve([], progress: '120/8172'),
          serve([1, 2]),
        ];
        final model = AppModel()
          ..hasLoadedPersistedData = true
          ..items.itemList.add(Item('alice', itemType: ItemType.collection));

        await tester.pumpWidget(_buildTestWidget(model));
        await tester.pump();
        await tester.pump();

        expect(
          find.text(
            'Still loading from BoardGameGeek: 120 of 8,172 games so far',
          ),
          findsOneWidget,
        );

        await tester.pump(PartialLoads.firstTopUp);
        await tester.pump();
        await tester.pump();

        expect(find.text('2 games'), findsOneWidget);
      });
    });

    group('static constants', () {
      test('has expected error messages', () {
        expect(
          NetworkWidget.pageErrorNoItemsSupplied,
          'You must provide at least one source of games',
        );
        expect(
          NetworkWidget.pageErrorNoGamesAvailable,
          contains('filters have eliminated all games'),
        );
      });
    });
  });
}
