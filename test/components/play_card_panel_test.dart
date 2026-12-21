@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/play_card_panel.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';

const _card = PlayCard(
  goal: 'Hold seven castles.',
  turnSummary: 'Three phases a round.',
  sequences: [
    CardSequence('Round', [
      CardStep(
        'Westeros phase',
        condition: 'skipped on round 1',
        page: 7,
        details: [CardLine('Advance the round marker')],
      ),
      CardStep('Action phase', who: 'Each player', expands: ['Actions']),
    ]),
    CardSequence(
      'Actions',
      [CardStep('Move', optional: true), CardStep('Attack')],
      appliesTo: 'Chapters 3 and 4',
      order: StepOrder.choose,
      choose: 'up to 1',
    ),
  ],
  rules: [CardEntry('Combat strength', 'Add units and card.', page: 20)],
  symbols: [CardEntry('Castle', 'Musters one point of units.')],
  setup: [CardLine('Shuffle the deck.')],
  oftenForgotten: [CardLine('Discard down to five.')],
);

void main() {
  late List<int> pages;
  setUp(() => pages = []);

  Future<void> pump(WidgetTester tester, PlayCard card) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlayCardPanel(
              card: card,
              openPage: pages.add,
              initiallyExpanded: true,
            ),
          ),
        ),
      ),
    );
  }

  bool shows(String text) =>
      find.textContaining(text, findRichText: true).evaluate().isNotEmpty;

  testWidgets('shows turn order, rules and symbols', (tester) async {
    await pump(tester, _card);

    expect(find.text('Turn order'), findsOneWidget);
    expect(find.text('Rules'), findsOneWidget);
    expect(find.text('Symbols'), findsOneWidget);
    expect(shows('Combat strength: Add units and card.'), isTrue);
    expect(shows('Castle: Musters one point of units.'), isTrue);
  });

  testWidgets('numbers steps in order, with conditions and details', (
    tester,
  ) async {
    await pump(tester, _card);

    expect(find.text('1.'), findsOneWidget);
    expect(find.text('2.'), findsOneWidget);
    expect(shows('Westeros phase (skipped on round 1)'), isTrue);
    expect(find.text('Advance the round marker'), findsOneWidget);
    expect(shows('Each player: Action phase'), isTrue);
  });

  testWidgets('opens a step into its sequence of options, once', (
    tester,
  ) async {
    await pump(tester, _card);

    expect(find.text('Actions'), findsOneWidget);
    expect(find.text('Chapters 3 and 4'), findsOneWidget);
    expect(find.text('Choose up to 1'), findsOneWidget);
    expect(find.text('◇'), findsNWidgets(2));
    expect(shows('Move · optional'), isTrue);
  });

  testWidgets('does not loop on sequences that open into each other', (
    tester,
  ) async {
    const looping = PlayCard(
      sequences: [
        CardSequence('A', [
          CardStep('to B', expands: ['B']),
        ]),
        CardSequence('B', [
          CardStep('to A', expands: ['A']),
        ]),
      ],
    );

    await pump(tester, looping);

    expect(tester.takeException(), isNull);
    expect(find.text('to A'), findsNWidgets(2));
  });

  testWidgets('marks steps taken in any order with bullets', (tester) async {
    await pump(
      tester,
      const PlayCard(
        sequences: [
          CardSequence('Phases', [
            CardStep('Move'),
            CardStep('Act'),
          ], order: StepOrder.anyOrder),
        ],
      ),
    );

    expect(find.text('In any order'), findsOneWidget);
    expect(find.text('•'), findsNWidgets(2));
  });

  testWidgets('folds setup and scoring away', (tester) async {
    await pump(tester, _card);

    expect(find.text('Setup and scoring'), findsOneWidget);
    expect(find.text('Shuffle the deck.'), findsNothing);

    await tester.ensureVisible(find.text('Setup and scoring'));
    await tester.tap(find.text('Setup and scoring'));
    await tester.pumpAndSettle();

    expect(find.text('Shuffle the deck.'), findsOneWidget);
  });

  testWidgets('opens the rulebook at a rule\'s page', (tester) async {
    await pump(tester, _card);

    await tester.ensureVisible(find.byKey(const ValueKey('play-card-page-20')));
    await tester.tap(find.byKey(const ValueKey('play-card-page-20')));

    expect(pages, [20]);
  });

  testWidgets('fits a long card on a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(280, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(
      tester,
      PlayCard(
        sequences: [
          CardSequence(
            'Long name ' * 5,
            [
              CardStep(
                'Long step ' * 10,
                who: 'Long who ' * 3,
                condition: 'Long condition ' * 4,
                optional: true,
                page: 123,
                details: [CardLine('Long detail ' * 8, page: 45)],
              ),
            ],
            appliesTo: 'Long scope ' * 4,
            order: StepOrder.choose,
            choose: 'up to 1',
          ),
        ],
        symbols: [CardEntry('Long symbol ' * 3, 'Long meaning ' * 8)],
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
