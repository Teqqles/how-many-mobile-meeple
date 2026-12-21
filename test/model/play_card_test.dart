@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';

Map<String, dynamic> _fullCard() => {
  'edition': '2nd edition',
  'players': '2-4',
  'goal': 'Have the most points after four rounds.',
  'game_end': {'text': 'After round four.', 'page': 12},
  'setup': [
    {'text': 'Shuffle the deck.', 'page': 3},
    {'text': 'Deal five cards each.', 'page': 3},
  ],
  'turn_summary': 'Take one action, then draw.',
  'phases': [
    {
      'name': 'Action phase',
      'steps': [
        {'text': 'Play a card.', 'page': 8},
      ],
    },
  ],
  'scoring': [
    {'text': 'One point per bird.', 'page': 11},
  ],
  'often_forgotten': [
    {'text': 'Discard down to five.', 'page': 9},
  ],
  'uncertain': ['Whether ties share the bonus.'],
};

void main() {
  group('PlayCard.tryParse', () {
    test('reads every part of a card', () {
      final card = PlayCard.tryParse(_fullCard())!;

      expect(card.edition, '2nd edition');
      expect(card.players, '2-4');
      expect(card.goal, 'Have the most points after four rounds.');
      expect(card.gameEnd!.text, 'After round four.');
      expect(card.gameEnd!.page, 12);
      expect(card.setup.map((l) => l.text), [
        'Shuffle the deck.',
        'Deal five cards each.',
      ]);
      expect(card.turnSummary, 'Take one action, then draw.');
      expect(card.phases.single.name, 'Action phase');
      expect(card.phases.single.steps.single.page, 8);
      expect(card.scoring.single.text, 'One point per bird.');
      expect(card.oftenForgotten.single.text, 'Discard down to five.');
    });

    for (final json in [null, 42, 'card', <String, dynamic>{}]) {
      test('is null for $json', () {
        expect(PlayCard.tryParse(json), isNull);
      });
    }

    test('is null when nothing in it could be shown', () {
      expect(
        PlayCard.tryParse({
          'edition': '1st',
          'goal': '  ',
          'setup': [
            {'text': '', 'page': 1},
          ],
          'phases': [
            {'name': 'Empty', 'steps': <Object>[]},
          ],
        }),
        isNull,
      );
    });

    test('drops lines without text and keeps the rest', () {
      final json = _fullCard()
        ..['setup'] = [
          {'text': ' ', 'page': 2},
          'not a line',
          {'page': 2},
          {'text': 'Shuffle the deck.', 'page': 3},
        ];

      final card = PlayCard.tryParse(json)!;

      expect(card.setup.single.text, 'Shuffle the deck.');
    });

    for (final page in [null, 0, -1, '3', 2.5]) {
      test('keeps a line whose page is $page, without a page', () {
        final json = _fullCard()
          ..['scoring'] = [
            {'text': 'One point per bird.', 'page': page},
          ];

        final line = PlayCard.tryParse(json)!.scoring.single;

        expect(line.text, 'One point per bird.');
        expect(line.page, isNull);
      });
    }

    test('drops phases with no name or no steps', () {
      final json = _fullCard()
        ..['phases'] = [
          {
            'name': '',
            'steps': [
              {'text': 'Lost', 'page': 1},
            ],
          },
          {'name': 'Empty', 'steps': <Object>[]},
          {
            'name': 'Kept',
            'steps': [
              {'text': 'Do it', 'page': 4},
            ],
          },
        ];

      final card = PlayCard.tryParse(json)!;

      expect(card.phases.single.name, 'Kept');
    });

    test('reads a card with only a goal', () {
      final card = PlayCard.tryParse({'goal': 'Win.'})!;

      expect(card.goal, 'Win.');
      expect(card.gameEnd, isNull);
      expect(card.setup, isEmpty);
      expect(card.phases, isEmpty);
    });

    test('treats wrongly typed lists as empty', () {
      final card = PlayCard.tryParse({
        'goal': 'Win.',
        'setup': 'shuffle',
        'phases': {'name': 'x'},
      })!;

      expect(card.setup, isEmpty);
      expect(card.phases, isEmpty);
    });
  });
}
