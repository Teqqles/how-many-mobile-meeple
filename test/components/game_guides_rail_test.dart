@Tags(['widget'])
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inject/flutter_inject.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/game_guides_rail.dart';
import 'package:how_many_mobile_meeple/components/rulebook_page.dart';
import 'package:how_many_mobile_meeple/components/video_player_page.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';

class _FakeGuidesFetcher implements GuidesFetcher {
  final Future<GameGuides> Function() respond;
  final List<int> requested = [];

  _FakeGuidesFetcher(this.respond);

  @override
  Future<GameGuides> fetchGuides(int gameId) {
    requested.add(gameId);
    return respond();
  }
}

final _rulebook = GuideLink(
  url: Uri.parse('https://example.com/rules.pdf'),
  source: 'publisher',
  detail: '2nd edition',
);
final _video = GuideLink(
  url: Uri.parse('https://youtu.be/abc'),
  source: 'Watch It Played',
  detail: 'How to Play Wingspan',
);
final _youTubeVideo = GuideLink(
  url: Uri.parse('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
  source: 'Watch It Played',
  detail: 'How to Play Wingspan',
);
const _card = PlayCard(
  edition: '2nd edition',
  players: '2-4',
  goal: 'Have the most points.',
  setup: [CardLine('Shuffle the deck.', page: 3)],
  oftenForgotten: [CardLine('Discard down to five.', page: 9)],
);

void main() {
  const rail = ValueKey('game-guides');
  const rulebookButton = ValueKey('game-guides-rulebook');
  const cardButton = ValueKey('game-guides-play-card');
  const videoButton = ValueKey('game-guides-video');
  const page = ValueKey('page');

  late List<Uri> opened;
  late List<double> clearances;
  setUp(() {
    opened = [];
    clearances = [];
  });

  Future<_FakeGuidesFetcher> pump(
    WidgetTester tester,
    Future<GameGuides> Function() respond,
  ) async {
    final fetcher = _FakeGuidesFetcher(respond);
    await tester.pumpWidget(
      InjectAll(
        dependencies: [Dependency<GuidesFetcher>((_) => fetcher)],
        builder: (_) => MaterialApp(
          home: Scaffold(
            body: GameGuidesRailHost(
              gameId: 42,
              openLink: opened.add,
              builder: (_, clearance) {
                clearances.add(clearance);
                return const SizedBox.expand(key: page);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return fetcher;
  }

  testWidgets('pins all three buttons, marked beta', (tester) async {
    final fetcher = await pump(
      tester,
      () async =>
          GameGuides(rulebook: _rulebook, playCard: _card, howToPlay: _video),
    );

    expect(fetcher.requested, [42]);
    expect(find.byKey(page), findsOneWidget);
    expect(find.byKey(rulebookButton), findsOneWidget);
    expect(find.byKey(cardButton), findsOneWidget);
    expect(find.byKey(videoButton), findsOneWidget);
    expect(find.text('BETA'), findsOneWidget);
  });

  testWidgets('sits against the right edge, above the bottom', (tester) async {
    await pump(tester, () async => GameGuides(rulebook: _rulebook));

    final screen = tester.getRect(find.byKey(page));
    final pill = tester.getRect(find.byKey(rail));
    expect(pill.right, screen.right);
    expect(pill.bottom, screen.bottom - GameGuidesRail.bottomGap);
  });

  testWidgets('leaves the page room to scroll clear of the rail', (
    tester,
  ) async {
    await pump(tester, () async => GameGuides(rulebook: _rulebook));

    final pill = tester.getRect(find.byKey(rail));
    expect(
      clearances.last,
      greaterThan(pill.height + GameGuidesRail.bottomGap),
    );
  });

  testWidgets('leaves no room when there is no rail', (tester) async {
    await pump(tester, () async => const GameGuides());

    expect(clearances.last, 0);
  });

  testWidgets(
    'opens the rulebook outside the app on a phone',
    (tester) async {
      await pump(tester, () async => GameGuides(rulebook: _rulebook));

      await tester.tap(find.byKey(rulebookButton));
      await tester.pumpAndSettle();

      expect(opened, [_rulebook.url]);
      expect(find.byType(RulebookPage), findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('opens the rulebook in a window on a computer', (tester) async {
    await pump(tester, () async => GameGuides(rulebook: _rulebook));

    await tester.tap(find.byKey(rulebookButton));
    await tester.pumpAndSettle();

    expect(find.byType(RulebookPage), findsOneWidget);
    expect(opened, isEmpty);

    await tester.tap(find.byKey(const ValueKey('rulebook-close')));
    await tester.pumpAndSettle();

    expect(find.byType(RulebookPage), findsNothing);
    expect(find.byKey(rulebookButton), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('opens a rulebook it cannot frame outside the app', (
    tester,
  ) async {
    final page = GuideLink(
      url: Uri.parse('https://boardgamegeek.com/filepage/1/rules'),
    );
    await pump(tester, () async => GameGuides(rulebook: page));

    await tester.tap(find.byKey(rulebookButton));
    await tester.pumpAndSettle();

    expect(opened, [page.url]);
    expect(find.byType(RulebookPage), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('opens the window at a card line\'s page', (tester) async {
    await pump(
      tester,
      () async => GameGuides(rulebook: _rulebook, playCard: _card),
    );
    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('play-card-page-9')));
    await tester.pumpAndSettle();

    final window = tester.widget<RulebookPage>(find.byType(RulebookPage));
    expect(window.source.fragment, 'page=9');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('reports an error in the quick reference', (tester) async {
    await pump(tester, () async => const GameGuides(playCard: _card));
    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();

    final report = find.byKey(const ValueKey('report-error'));
    await tester.ensureVisible(report);
    await tester.tap(report);

    expect(
      opened.single.queryParameters['title'],
      startsWith('Problem with the quick reference'),
    );
  });

  testWidgets('names the rulebook edition and video in tooltips', (
    tester,
  ) async {
    await pump(
      tester,
      () async => GameGuides(rulebook: _rulebook, howToPlay: _video),
    );

    expect(find.byTooltip('Rulebook: 2nd edition'), findsOneWidget);
    expect(find.byTooltip('How to play: How to Play Wingspan'), findsOneWidget);
  });

  testWidgets('shows only the buttons the game has', (tester) async {
    await pump(tester, () async => GameGuides(howToPlay: _video));

    expect(find.byKey(rulebookButton), findsNothing);
    expect(find.byKey(cardButton), findsNothing);
    expect(find.byKey(videoButton), findsOneWidget);
  });

  testWidgets('is hidden when the game has no guides', (tester) async {
    await pump(tester, () async => const GameGuides());

    expect(find.byKey(rail), findsNothing);
    expect(find.byKey(page), findsOneWidget);
  });

  testWidgets('is hidden while loading', (tester) async {
    await pump(tester, () => Completer<GameGuides>().future);

    expect(find.byKey(rail), findsNothing);
    expect(find.byKey(page), findsOneWidget);
  });

  testWidgets('is hidden when the request fails', (tester) async {
    await pump(tester, () => Future.error(Exception('down')));

    expect(find.byKey(rail), findsNothing);
    expect(find.byKey(page), findsOneWidget);
  });

  testWidgets('plays a YouTube video in a full-window player', (tester) async {
    await pump(tester, () async => GameGuides(howToPlay: _youTubeVideo));

    await tester.tap(find.byKey(videoButton));
    await tester.pumpAndSettle();

    expect(find.byType(VideoPlayerPage), findsOneWidget);
    expect(opened, isEmpty);

    await tester.tap(find.byKey(const ValueKey('video-player-close')));
    await tester.pumpAndSettle();

    expect(find.byType(VideoPlayerPage), findsNothing);
    expect(find.byKey(videoButton), findsOneWidget);
  });

  testWidgets('opens a video it cannot play outside the app', (tester) async {
    final vimeo = GuideLink(url: Uri.parse('https://vimeo.com/123456'));
    await pump(tester, () async => GameGuides(howToPlay: vimeo));

    await tester.tap(find.byKey(videoButton));
    await tester.pumpAndSettle();

    expect(find.byType(VideoPlayerPage), findsNothing);
    expect(opened, [vimeo.url]);
  });

  testWidgets('opens the play card unfolded in a sheet', (tester) async {
    await pump(
      tester,
      () async => GameGuides(rulebook: _rulebook, playCard: _card),
    );

    expect(find.text('Have the most points.'), findsNothing);

    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();

    expect(find.byType(PlayCardSheet), findsOneWidget);
    expect(find.text('Have the most points.'), findsOneWidget);
    expect(find.text('Discard down to five.'), findsOneWidget);
    expect(find.textContaining('Experimental'), findsOneWidget);
  });

  testWidgets('opens the rulebook at a card line\'s page', (tester) async {
    await pump(
      tester,
      () async => GameGuides(rulebook: _rulebook, playCard: _card),
    );
    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('play-card-page-9')));

    expect(opened, [Uri.parse('https://example.com/rules.pdf#page=9')]);
  });

  testWidgets('shows pages as plain text when there is no rulebook', (
    tester,
  ) async {
    await pump(tester, () async => const GameGuides(playCard: _card));
    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();

    expect(find.text('p. 9'), findsOneWidget);
    expect(find.byKey(const ValueKey('play-card-page-9')), findsNothing);
  });

  testWidgets('fits a long card in the sheet on a small screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(280, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(
      tester,
      () async => GameGuides(
        rulebook: _rulebook,
        playCard: PlayCard(
          edition: 'Long edition ' * 10,
          goal: 'Long goal ' * 30,
          setup: [for (var i = 0; i < 20; i++) CardLine('Long step ' * 8)],
        ),
      ),
    );
    await tester.tap(find.byKey(cardButton));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
