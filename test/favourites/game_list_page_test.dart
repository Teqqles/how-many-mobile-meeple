@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/game_list_page.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Game _expansion(int id, String name, int baseId) => Game(
  id: id,
  name: name,
  maxPlayers: 4,
  minPlayers: 2,
  maxPlaytime: 30,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  isExpansion: true,
  expands: [baseId],
);

Future<void> _pumpFavourites(WidgetTester tester) async {
  final model = AppModel()
    ..setPlaysForTest(
      playsData: {},
      collectionGameIds: {1, 2},
      ownedExpansions: [_expansion(10, 'Wingspan: Oceania Expansion', 1)],
      loaded: false,
    );
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: const MaterialApp(
        home: GameListPage(
          title: 'Favourites',
          emptyIcon: Icons.favorite_border,
          emptyTitle: 'No favourites yet',
          emptyDescription: 'Swipe right on a game in the list.',
          serviceFactory: FavouritesService.instance,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FavouritesService.resetForTesting();
    SharedPreferences.setMockInitialValues({
      'favourite_games': jsonEncode([
        {'id': 1, 'name': 'Wingspan'},
        {'id': 2, 'name': 'Catan'},
      ]),
    });
  });

  tearDown(FavouritesService.resetForTesting);

  group('GameListPage owned expansions', () {
    testWidgets('offers a fold only for games with owned expansions', (
      tester,
    ) async {
      await _pumpFavourites(tester);

      expect(
        find.byKey(const ValueKey('game-list-expansions-toggle-1')),
        findsOneWidget,
      );
      expect(find.text('1 expansion'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('game-list-expansions-toggle-2')),
        findsNothing,
      );
    });

    testWidgets('unfolds and folds the expansions', (tester) async {
      await _pumpFavourites(tester);

      await tester.tap(
        find.byKey(const ValueKey('game-list-expansions-toggle-1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('game-list-expansions-1')),
        findsOneWidget,
      );
      expect(find.text('Oceania Expansion'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('game-list-expansions-toggle-1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('game-list-expansions-1')),
        findsNothing,
      );
    });
  });
}
