@Tags(['widget'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:confetti/confetti.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/components/home_banner.dart';
import 'package:how_many_mobile_meeple/components/pwa_install_banner.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';
import 'package:how_many_mobile_meeple/year_in_review/curtains.dart';
import 'package:how_many_mobile_meeple/year_in_review/story_card.dart';
import 'package:how_many_mobile_meeple/year_in_review/story_cards.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_banner.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

GamePlay _play(
  int gameId,
  DateTime date, {
  int minutes = 0,
  List<String> opponents = const [],
}) => GamePlay(
  gameId: gameId,
  name: 'Game $gameId',
  thumbnail: null,
  date: date,
  minutes: minutes,
  opponents: opponents,
);

/// Logs [plays] locally, one entry each, and attaches the log to a model.
Future<AppModel> _modelWith(
  WidgetTester tester,
  List<(int, String, DateTime)> plays,
) async {
  late AppModel model;
  await tester.runAsync(() async {
    final log = await PlayLogService.instance();
    for (final (i, (id, name, date)) in plays.indexed) {
      log.logPlay(
        PlayLogEntry(id: 'p$i', gameId: id, name: name, playedAt: date),
      );
    }
    model = AppModel(lookUpThumbnail: (_) async => null)..attachPlayLog(log);
  });
  return model;
}

/// A model whose collection gained [added] games, with play tracking off.
Future<AppModel> _collectionOnly(WidgetTester tester, List<Game> added) async {
  final model = await _modelWith(tester, []);
  await model.setTrackPlays(false);
  model.setPlaysForTest(
    playsData: {},
    collectionGameIds: {for (final game in added) game.id},
    collectionBaseGames: added,
  );
  return model;
}

Future<void> _show(
  WidgetTester tester,
  AppModel model, {
  int? year,
  CardImageSaver? saveImage,
  CardImageSaver? shareImage,
  DateTime? now,
}) async {
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await mockNetworkImagesFor(() async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(
          // Reduced motion keeps the card background still so the test can
          // settle; entrance animations still run.
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: YearInReviewPage(
            year: year,
            now: now ?? DateTime(2027, 12, 11),
            saveImage: saveImage,
            shareImage: shareImage,
          ),
        ),
      ),
    );
    await _settle(tester);
  });
}

/// Lets page turns and entrance animations run their course. The card
/// background is still (reduced motion), but count-ups and confetti keep
/// pumpAndSettle from finishing, so time is stepped instead.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Game _owned(int id, DateTime added) => Game(
  id: id,
  name: 'Owned $id',
  maxPlayers: 4,
  minPlayers: 1,
  maxPlaytime: 60,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  lastModified: added,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlayLogService.resetForTesting();
  });

  tearDown(PlayLogService.resetForTesting);

  group('storyCardsFor', () {
    YearInReview review(
      List<GamePlay> plays, {
      Set<int> owned = const {},
      List<Game> ownedGames = const [],
    }) => YearInReview.from(
      plays,
      year: 2026,
      now: DateTime(2026, 12, 11),
      collectionGameIds: owned,
      ownedGames: ownedGames,
    );

    test('shows nothing without plays or additions', () {
      expect(storyCardsFor(review([])), isEmpty);
    });

    test('holds the whole collection, newest additions first', () {
      final review = YearInReview.from(
        const [],
        year: 2026,
        now: DateTime(2026, 12, 11),
        ownedGames: [
          _owned(1, DateTime(2024, 1, 1)),
          _owned(2, DateTime(2026, 6, 1)),
          _owned(3, DateTime(2025, 1, 1)),
        ],
      );

      expect(review.collection.map((game) => game.gameId), [2, 3, 1]);
      expect(review.newOnShelf.map((game) => game.gameId), [2]);
    });

    test('a year of additions alone gets the intro and the new shelf', () {
      expect(
        storyCardsFor(
          review([], ownedGames: [_owned(1, DateTime(2026, 4, 1))]),
        ),
        [StoryCardKind.intro, StoryCardKind.newOnShelf],
      );
    });

    test('a single play gets the intro, months and outro', () {
      expect(storyCardsFor(review([_play(1, DateTime(2026, 3, 1))])), [
        StoryCardKind.intro,
        StoryCardKind.months,
        StoryCardKind.newGames,
        StoryCardKind.outro,
      ]);
    });

    test('a full year shows every card, in order', () {
      final plays = [
        for (final day in [1, 2, 3])
          for (final game in [1, 2, 3])
            _play(
              game,
              DateTime(2026, 3, day),
              minutes: 60,
              opponents: ['Ann'],
            ),
      ];

      final added = [
        for (var id = 1; id <= 5; id++) _owned(id, DateTime(2026, 2, id)),
      ];

      expect(
        storyCardsFor(review(plays, owned: {1}, ownedGames: added)),
        StoryCardKind.values,
      );
    });

    test('shows the new shelf only past four additions', () {
      List<Game> added(int n) => [
        for (var id = 1; id <= n; id++) _owned(100 + id, DateTime(2026, 5, id)),
        _owned(99, DateTime(2025, 5, 1)),
      ];
      final plays = [_play(1, DateTime(2026, 3, 1))];

      expect(
        storyCardsFor(review(plays, ownedGames: added(4))),
        isNot(contains(StoryCardKind.newOnShelf)),
      );
      expect(
        storyCardsFor(review(plays, ownedGames: added(5))),
        contains(StoryCardKind.newOnShelf),
      );
    });

    test('hides cards whose data is missing', () {
      final cards = storyCardsFor(
        review([
          _play(1, DateTime(2025, 1, 1)),
          _play(1, DateTime(2026, 3, 1)),
        ]),
      );

      expect(cards, isNot(contains(StoryCardKind.top)));
      expect(cards, isNot(contains(StoryCardKind.newGames)));
      expect(cards, isNot(contains(StoryCardKind.calendar)));
      expect(cards, isNot(contains(StoryCardKind.hIndex)));
      expect(cards, isNot(contains(StoryCardKind.time)));
      expect(cards, isNot(contains(StoryCardKind.table)));
      expect(cards, isNot(contains(StoryCardKind.shelf)));
    });
  });

  group('YearInReviewPage', () {
    final plays = [
      (1, 'Catan', DateTime(2027, 3, 1)),
      (1, 'Catan', DateTime(2027, 3, 2)),
      (2, 'Azul', DateTime(2027, 4, 2)),
      (3, 'Brass', DateTime(2026, 6, 1)),
    ];

    testWidgets('opens on the intro for the year', (tester) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027);

      expect(
        find.byKey(const ValueKey('year-in-review-card-intro')),
        findsOneWidget,
      );
      expect(find.text('2027'), findsWidgets);
      expect(find.text('3 plays · 2 games'), findsOneWidget);
    });

    testWidgets('says when more plays are still arriving', (tester) async {
      final model = await _modelWith(tester, plays);
      model.setPlaysForTest(
        playsData: const {},
        collectionGameIds: const {},
        complete: false,
      );
      await _show(tester, model, year: 2027);

      expect(
        find.byKey(const ValueKey('year-in-review-more-plays')),
        findsOneWidget,
      );
      expect(find.text('3 plays · 2 games'), findsOneWidget);
    });

    testWidgets('has no badge once every play is in', (tester) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027);

      expect(
        find.byKey(const ValueKey('year-in-review-more-plays')),
        findsNothing,
      );
    });

    testWidgets("keeps the curtains shut until the player's plays load", (
      tester,
    ) async {
      final remote = Completer<http.Response>();
      HttpRetryClient.setTestClient(
        MockClient(
          (request) => request.url.path.startsWith('/plays/')
              ? remote.future
              : Future.value(http.Response('[]', 200)),
        ),
      );
      addTearDown(HttpRetryClient.resetTestClient);
      final model = await _modelWith(tester, plays);
      model.primaryPlayer = 'someone';
      await _show(tester, model, year: 2027);

      // Locally logged plays are there, but not yet the player's own.
      expect(find.byType(Curtains), findsOneWidget);
      expect(find.text('3 plays · 2 games'), findsNothing);
      expect(
        find.byKey(const ValueKey('year-in-review-close')),
        findsOneWidget,
      );

      remote.complete(
        http.Response(
          jsonEncode({
            'plays': [],
            'meta': {'complete': true},
          }),
          200,
        ),
      );
      await _settle(tester);

      expect(find.text('3 plays · 2 games'), findsOneWidget);
    });

    testWidgets('the arrow keys move between cards', (tester) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);
      expect(find.text('Month by month'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await _settle(tester);
      expect(find.text('3 plays · 2 games'), findsOneWidget);
    });

    testWidgets('a tap on the right moves on', (tester) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027);

      final pages = find.byKey(const ValueKey('year-in-review-pages'));
      await tester.tapAt(tester.getCenter(pages) + const Offset(100, 0));
      await _settle(tester);

      expect(find.text('Month by month'), findsOneWidget);
    });

    for (final device in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      testWidgets('a ${device.name} swipe moves on', (tester) async {
        final model = await _modelWith(tester, plays);
        await _show(tester, model, year: 2027);

        await tester.dragFrom(
          tester.getCenter(find.byKey(const ValueKey('year-in-review-pages'))),
          const Offset(-300, 0),
          kind: device,
        );
        await _settle(tester);

        expect(find.text('Month by month'), findsOneWidget);
      });
    }

    testWidgets('survives swiping back and forth quickly', (tester) async {
      // A busy year, so the story has most of its cards.
      final model = await _modelWith(tester, [
        for (var i = 0; i < 120; i++)
          (i % 15, 'Game ${i % 15}', DateTime(2027, 1 + i % 12, 1 + i % 28)),
      ]);
      await _show(tester, model, year: 2027);
      final pages = find.byKey(const ValueKey('year-in-review-pages'));

      // Forwards and back faster than each turn animates, by key and swipe.
      for (var i = 0; i < 40; i++) {
        await tester.sendKeyEvent(
          i % 7 < 4
              ? LogicalKeyboardKey.arrowRight
              : LogicalKeyboardKey.arrowLeft,
        );
        await tester.pump(const Duration(milliseconds: 40));
        if (i % 5 == 0) {
          await tester.fling(pages, Offset(i.isEven ? -400 : 400, 0), 3000);
          await tester.pump(const Duration(milliseconds: 16));
        }
      }
      await _settle(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets('switches year from the picker', (tester) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027);

      await tester.tap(find.byKey(const ValueKey('year-in-review-year')));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('2026').last);
      await _settle(tester);

      expect(find.text('1 play · 1 game'), findsOneWidget);
    });

    for (final (button, how) in [
      ('year-in-review-share', 'shares'),
      ('year-in-review-download', 'downloads'),
    ]) {
      testWidgets('$how the card in view as a PNG', (tester) async {
        final model = await _modelWith(tester, plays);
        final exported = <String, Uint8List>{};
        await _show(
          tester,
          model,
          year: 2027,
          shareImage: (name, png) async => exported['share:$name'] = png,
          saveImage: (name, png) async => exported['save:$name'] = png,
        );

        await tester.runAsync(() async {
          await tester.tap(find.byKey(ValueKey(button)));
          await tester.pump();
          // Rendering the image completes outside the fake clock.
          for (var i = 0; i < 20 && exported.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });

        final kind = button.endsWith('share') ? 'share' : 'save';
        expect(exported.keys, ['$kind:howmanymeeple-2027-intro.png']);
        expect(exported.values.single.sublist(1, 4), 'PNG'.codeUnits);
      });
    }

    Future<void> showCard(
      WidgetTester tester,
      StoryCardKind kind,
      YearInReview review, {
      bool lite = false,
      bool reducedMotion = true,
    }) async {
      tester.view.physicalSize = const Size(440, 782);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final model = await _modelWith(tester, []);
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          ChangeNotifierProvider<AppModel>.value(
            value: model,
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reducedMotion),
                child: child!,
              ),
              home: VisualEffectsScope(
                effects: VisualEffects(softwareRendered: () => lite)..detect(),
                child: buildStoryCard(kind, review, true),
              ),
            ),
          ),
        );
        await _settle(tester);
      });
    }

    YearInReview reviewOf(
      List<GamePlay> plays, {
      List<Game> ownedGames = const [],
    }) => YearInReview.from(
      plays,
      year: 2027,
      now: DateTime(2027, 12, 11),
      ownedGames: ownedGames,
    );

    testWidgets('names the favourite day at the table', (tester) async {
      await showCard(
        tester,
        StoryCardKind.calendar,
        reviewOf([
          _play(1, DateTime(2027, 3, 6)), // Saturday
          _play(2, DateTime(2027, 3, 13)), // Saturday
          _play(1, DateTime(2027, 3, 10)), // Wednesday
        ]),
      );

      expect(
        find.text('plays on Saturdays, your favourite day'),
        findsOneWidget,
      );
      // The whole year fits the card, in two halves, at a readable size.
      final card = tester.getRect(find.byType(StoryCard));
      for (final month in ['Jan', 'Jul', 'Dec']) {
        expect(card.contains(tester.getRect(find.text(month)).topLeft), isTrue);
      }
      final day = tester.getRect(
        find.byKey(const ValueKey('play-calendar-day-2027-3-6')),
      );
      expect(day.width, greaterThan(10));
      expect(tester.takeException(), isNull);
    });

    testWidgets('fills the card with new games before counting the rest', (
      tester,
    ) async {
      final plays = [
        for (var game = 1; game <= 200; game++)
          _play(game, DateTime(2027, 3, 1)),
      ];
      await showCard(tester, StoryCardKind.newGames, reviewOf(plays));

      final shown = find.byType(Tooltip).evaluate().length;
      expect(shown, greaterThan(18));
      expect(find.text('+${200 - shown}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows every new game when they fit', (tester) async {
      final plays = [
        for (var game = 1; game <= 20; game++)
          _play(game, DateTime(2027, 3, 1)),
      ];
      await showCard(tester, StoryCardKind.newGames, reviewOf(plays));

      expect(find.byType(Tooltip), findsNWidgets(20));
      expect(find.textContaining('+'), findsNothing);
    });

    testWidgets('closes on a top five of games and players', (tester) async {
      final review = reviewOf([
        for (final game in [1, 2, 3, 4, 5, 6])
          for (var i = 0; i < 7 - game; i++)
            _play(game, DateTime(2027, 3, 1 + i), opponents: ['P$game']),
      ]);
      await showCard(tester, StoryCardKind.outro, review);

      expect(find.text('TOP GAMES'), findsOneWidget);
      expect(find.text('TOP PLAYERS'), findsOneWidget);
      expect(find.text('Game 5'), findsOneWidget);
      expect(find.text('Game 6'), findsNothing);
      expect(find.text('P5'), findsOneWidget);
      expect(find.text('P6'), findsNothing);
      expect(find.text(review.persona.title), findsOneWidget);
      expect(find.text('new games'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    group('outro effects', () {
      final review = reviewOf([_play(1, DateTime(2027, 3, 1))]);

      testWidgets('blurs and bursts three ways in full', (tester) async {
        await showCard(
          tester,
          StoryCardKind.outro,
          review,
          reducedMotion: false,
        );

        expect(find.byType(ImageFiltered), findsOneWidget);
        expect(find.byType(BackdropFilter), findsWidgets);
        expect(find.byType(ConfettiWidget), findsNWidgets(3));
      });

      testWidgets('skips blurs and extra bursts in the light effects', (
        tester,
      ) async {
        await showCard(
          tester,
          StoryCardKind.outro,
          review,
          lite: true,
          reducedMotion: false,
        );

        expect(find.byType(ImageFiltered), findsNothing);
        expect(find.byType(BackdropFilter), findsNothing);
        final confetti = tester.widget<ConfettiWidget>(
          find.byType(ConfettiWidget),
        );
        expect(confetti.numberOfParticles, 10);
        expect(tester.takeException(), isNull);
      });

      testWidgets('throws no confetti for reduced motion', (tester) async {
        await showCard(tester, StoryCardKind.outro, review);

        expect(find.byType(ConfettiWidget), findsNothing);
      });
    });

    testWidgets('marks estimated hours with a ~', (tester) async {
      final review = YearInReview.from(
        [for (var day = 1; day <= 3; day++) _play(1, DateTime(2027, 3, day))],
        year: 2027,
        now: DateTime(2027, 12, 11),
        minPlaytimeOf: (_) => 60,
      );
      await showCard(tester, StoryCardKind.outro, review);

      expect(find.text('~3'), findsOneWidget);
      expect(find.text('hours'), findsOneWidget);
    });

    testWidgets('puts the new games that hit the table first', (tester) async {
      await showCard(
        tester,
        StoryCardKind.newOnShelf,
        reviewOf(
          [
            _play(2, DateTime(2027, 3, 1)),
            _play(2, DateTime(2027, 3, 8)),
            _play(5, DateTime(2027, 6, 1)),
          ],
          ownedGames: [
            for (var id = 1; id <= 6; id++) _owned(id, DateTime(2027, id, 1)),
          ],
        ),
      );

      final order = [
        for (final tip in tester.widgetList<Tooltip>(find.byType(Tooltip)))
          tip.message,
      ];
      expect(order.take(2), ['Owned 5', 'Owned 2']);
      expect(order, hasLength(6));
      expect(find.text('2×'), findsOneWidget);
      expect(find.text('1×'), findsOneWidget);
      expect(find.textContaining('2 of them hit the table'), findsOneWidget);
    });

    testWidgets('closes on how much the collection grew', (tester) async {
      await showCard(
        tester,
        StoryCardKind.outro,
        reviewOf(
          [_play(1, DateTime(2027, 3, 1))],
          ownedGames: [
            _owned(1, DateTime(2027, 2, 1)),
            _owned(2, DateTime(2027, 4, 1)),
            _owned(3, DateTime(2026, 4, 1)),
          ],
        ),
      );

      expect(find.text('new games'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('opens on last year while this one is under way', (
      tester,
    ) async {
      final model = await _modelWith(tester, plays);
      await _show(tester, model, year: 2027, now: DateTime(2027, 6, 1));

      expect(find.text('1 play · 1 game'), findsOneWidget);
    });

    testWidgets('waits for December for a first review', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ]);
      await _show(tester, model, now: DateTime(2026, 11, 1));

      expect(
        find.text('Your Year in Review arrives in December'),
        findsOneWidget,
      );
    });

    test("links back to the player's year", () {
      final review = YearInReview.from(
        const [],
        year: 2026,
        now: DateTime(2026, 12, 11),
        player: 'teqqles',
      );

      expect(
        YearInReviewPage.permalink(review),
        endsWith('/year-in-review/teqqles/2026'),
      );
    });

    testWidgets('tells the story of a collection without plays', (
      tester,
    ) async {
      final model = await _collectionOnly(tester, [
        _owned(1, DateTime(2025, 3, 1)),
        _owned(2, DateTime(2027, 3, 1)),
        _owned(3, DateTime(2027, 5, 1)),
      ]);
      await _show(tester, model);

      expect(find.text('2027'), findsWidgets);
      expect(
        find.text('2 games added to your collection of 3'),
        findsOneWidget,
      );
      expect(find.textContaining('play'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);
      expect(find.text('New on your shelf'), findsOneWidget);
      // The new games up front, by name; the rest of the shelf behind them.
      expect(find.text('Owned 3'), findsOneWidget);
      expect(find.text('Owned 2'), findsOneWidget);
      expect(find.byTooltip('Owned 1'), findsOneWidget);
      expect(find.text('Owned 1'), findsNothing);
    });

    testWidgets('fits three new games on a small phone', (tester) async {
      final model = await _collectionOnly(tester, [
        for (var id = 1; id <= 3; id++) _owned(id, DateTime(2027, 2, id)),
      ]);
      await _show(tester, model);
      tester.view.physicalSize = const Size(320, 568);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);

      expect(find.text('Owned 1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('counts a single addition as one game', (tester) async {
      final model = await _collectionOnly(tester, [
        _owned(1, DateTime(2025, 3, 1)),
        _owned(2, DateTime(2027, 3, 1)),
      ]);
      await _show(tester, model);

      expect(find.text('1 game added to your collection of 2'), findsOneWidget);
    });

    testWidgets('rings many new games ahead of the rest of the shelf', (
      tester,
    ) async {
      final model = await _collectionOnly(tester, [
        for (var id = 1; id <= 5; id++) _owned(id, DateTime(2027, 2, id)),
        _owned(9, DateTime(2024, 1, 1)),
      ]);
      await _show(tester, model);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await _settle(tester);

      expect(find.text('Owned 5'), findsNothing, reason: 'no names past three');
      for (final id in [1, 2, 3, 4, 5, 9]) {
        expect(find.byTooltip('Owned $id'), findsOneWidget);
      }
    });

    testWidgets('says so when there are no plays', (tester) async {
      final model = await _modelWith(tester, []);
      await _show(tester, model);

      expect(find.text('No plays to review yet'), findsOneWidget);
    });
  });

  group('reviewableYears', () {
    final plays = [
      for (final year in [2025, 2026, 2027]) _play(1, DateTime(year, 3, 1)),
    ];

    test('holds past years from 2026, and this year in December', () {
      expect(YearInReview.reviewableYears(plays, DateTime(2027, 12, 1)), [
        2027,
        2026,
      ]);
    });

    test('holds this year back until December', () {
      expect(YearInReview.reviewableYears(plays, DateTime(2027, 11, 30)), [
        2026,
      ]);
    });

    test('holds years the collection grew in, without plays', () {
      expect(
        YearInReview.reviewableYears(
          const [],
          DateTime(2027, 12, 1),
          ownedGames: [
            _owned(1, DateTime(2026, 5, 1)),
            _owned(2, DateTime(2027, 2, 1)),
          ],
        ),
        [2027, 2026],
      );
    });

    test('never holds a year before 2026', () {
      expect(
        YearInReview.reviewableYears(plays, DateTime(2026, 6, 1)),
        isEmpty,
      );
    });
  });

  group('HomeBanner', () {
    Future<void> showHome(
      WidgetTester tester,
      List<(int, String, DateTime)> plays,
      DateTime now,
    ) async {
      final model = await _modelWith(tester, plays);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppModel>.value(
          value: model,
          child: MaterialApp(
            home: Scaffold(body: HomeBanner(now: now)),
          ),
        ),
      );
    }

    final strip = find.byKey(const ValueKey('year-in-review-strip'));

    testWidgets('points to this year in December', (tester) async {
      await showHome(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ], DateTime(2026, 12, 11));

      expect(strip, findsOneWidget);
      expect(find.text('Your 2026 in board games is ready'), findsOneWidget);
      expect(find.byType(PwaInstallBanner), findsNothing);
    });

    testWidgets('still points to last year early in January', (tester) async {
      await showHome(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ], DateTime(2027, 1, 10));

      expect(find.text('Your 2026 in board games is ready'), findsOneWidget);
    });

    testWidgets('leaves the install prompt after the second week of January', (
      tester,
    ) async {
      await showHome(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ], DateTime(2027, 1, 15));

      expect(strip, findsNothing);
      expect(find.byType(PwaInstallBanner), findsOneWidget);
    });

    testWidgets('points to a year the collection grew in, plays or not', (
      tester,
    ) async {
      final model = await _collectionOnly(tester, [
        _owned(1, DateTime(2026, 3, 1)),
      ]);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppModel>.value(
          value: model,
          child: MaterialApp(
            home: Scaffold(body: HomeBanner(now: DateTime(2026, 12, 11))),
          ),
        ),
      );

      expect(strip, findsOneWidget);
    });

    testWidgets('leaves the install prompt the rest of the year', (
      tester,
    ) async {
      await showHome(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ], DateTime(2026, 11, 30));

      expect(strip, findsNothing);
      expect(find.byType(PwaInstallBanner), findsOneWidget);
    });

    testWidgets('leaves the install prompt without plays this year', (
      tester,
    ) async {
      await showHome(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ], DateTime(2027, 12, 11));

      expect(strip, findsNothing);
      expect(find.byType(PwaInstallBanner), findsOneWidget);
    });
  });

  group('YearInReviewBanner', () {
    test('is in season from December to the second week of January', () {
      expect(YearInReview.inSeason(DateTime(2027, 11, 30, 23, 59)), isFalse);
      expect(YearInReview.inSeason(DateTime(2027, 12, 1)), isTrue);
      expect(YearInReview.inSeason(DateTime(2027, 12, 31, 23, 59)), isTrue);
      expect(YearInReview.inSeason(DateTime(2028, 1, 1)), isTrue);
      expect(YearInReview.inSeason(DateTime(2028, 1, 14, 23, 59)), isTrue);
      expect(YearInReview.inSeason(DateTime(2028, 1, 15)), isFalse);
      expect(YearInReview.inSeason(DateTime(2027, 6, 1)), isFalse);
    });

    test('reviews last year in January', () {
      expect(YearInReview.seasonYear(DateTime(2027, 12, 1)), 2027);
      expect(YearInReview.seasonYear(DateTime(2028, 1, 10)), 2027);
      expect(YearInReview.seasonYear(DateTime(2028, 1, 15)), isNull);
      expect(YearInReview.seasonYear(DateTime(2027, 11, 30)), isNull);
    });

    Future<void> showBanner(
      WidgetTester tester,
      AppModel model,
      YearInReviewBanner banner,
    ) => tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(home: Scaffold(body: banner)),
      ),
    );

    testWidgets('shows when promoted', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2026, 12, 11)),
      );

      expect(find.text('Your 2026 in board games'), findsOneWidget);
    });

    testWidgets('promotes last year early in January', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(seasonal: true, now: DateTime(2027, 1, 10)),
      );

      expect(find.text('Your 2026 in board games'), findsOneWidget);
      expect(
        find.text('Your Year in Review is ready - take a look'),
        findsOneWidget,
      );
    });

    testWidgets('shows for a collection that grew, with tracking off', (
      tester,
    ) async {
      final model = await _collectionOnly(tester, [
        _owned(1, DateTime(2026, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2026, 12, 11)),
      );

      expect(find.text('Your 2026 in board games'), findsOneWidget);
    });

    testWidgets('hides with tracking off and nothing added', (tester) async {
      final model = await _collectionOnly(tester, [
        _owned(1, DateTime(2025, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2026, 12, 11)),
      );

      expect(find.byKey(const ValueKey('year-in-review-banner')), findsNothing);
    });

    testWidgets('hides out of season', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2027, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2027, 6, 1)),
      );

      expect(find.byKey(const ValueKey('year-in-review-banner')), findsNothing);
    });

    testWidgets('offers last year all year, unless seasonal', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2026, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2027, 6, 1)),
      );
      expect(find.text('Your 2026 in board games'), findsOneWidget);
      expect(find.text('Look back at your year of plays'), findsOneWidget);

      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2027, 6, 1), seasonal: true),
      );
      expect(find.byKey(const ValueKey('year-in-review-banner')), findsNothing);
    });

    testWidgets('hides when the year has no plays', (tester) async {
      final model = await _modelWith(tester, [
        (1, 'Catan', DateTime(2025, 3, 1)),
      ]);
      await showBanner(
        tester,
        model,
        YearInReviewBanner(now: DateTime(2026, 12, 20)),
      );

      expect(find.byKey(const ValueKey('year-in-review-banner')), findsNothing);
    });
  });
}
