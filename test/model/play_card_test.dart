@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';

Map<String, dynamic> _step(
  String text, {
  Map<String, dynamic> extra = const {},
}) => {
  'text': text,
  'who': '',
  'condition': '',
  'optional': false,
  'page': 0,
  'details': <Object>[],
  'expands': <Object>[],
  ...extra,
};

Map<String, dynamic> _fullCard() => {
  'edition': '2nd edition',
  'players': '3-6',
  'goal': 'Hold seven castles.',
  'game_end': {'text': 'After round ten.', 'page': 4},
  'turn_summary': 'Three phases a round.',
  'sequences': [
    {
      'name': 'Round',
      'applies_to': '',
      'order': 'in_order',
      'choose': '',
      'steps': [
        _step(
          'Westeros phase',
          extra: {
            'condition': 'skipped on round 1',
            'page': 7,
            'details': [
              {'text': 'Advance the round marker', 'page': 7},
            ],
          },
        ),
        _step(
          'Action phase',
          extra: {
            'who': 'each player',
            'expands': ['Actions'],
          },
        ),
      ],
    },
    {
      'name': 'Actions',
      'applies_to': 'chapters 3 and 4',
      'order': 'choose',
      'choose': 'up to 1',
      'steps': [
        _step('Move', extra: {'optional': true}),
        _step('Attack'),
      ],
    },
  ],
  'rules': [
    {
      'name': 'Combat strength',
      'text': 'Add units, support and card.',
      'page': 20,
    },
  ],
  'symbols': [
    {'name': 'Castle', 'text': 'Musters one point of units.', 'page': 0},
  ],
  'setup': [
    {'text': 'Shuffle the deck.', 'page': 3},
  ],
  'scoring': [
    {'text': 'One point per castle.', 'page': 11},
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
      expect(card.goal, 'Hold seven castles.');
      expect(card.gameEnd!.page, 4);
      expect(card.turnSummary, 'Three phases a round.');
      expect(card.sequences.map((s) => s.name), ['Round', 'Actions']);
      expect(card.rules.single.name, 'Combat strength');
      expect(card.rules.single.page, 20);
      expect(card.symbols.single.text, 'Musters one point of units.');
      expect(card.symbols.single.page, isNull);
      expect(card.setup.single.text, 'Shuffle the deck.');
      expect(card.scoring.single.page, 11);
      expect(card.oftenForgotten.single.text, 'Discard down to five.');
    });

    test('reads a step\'s who, condition, details and what it opens', () {
      final round = PlayCard.tryParse(_fullCard())!.sequences.first;
      final westeros = round.steps.first;
      final action = round.steps.last;

      expect(westeros.condition, 'skipped on round 1');
      expect(westeros.page, 7);
      expect(westeros.details.single.text, 'Advance the round marker');
      expect(westeros.who, isNull);
      expect(action.who, 'each player');
      expect(action.expands, ['Actions']);
    });

    test('reads how a sequence is taken and when it applies', () {
      final card = PlayCard.tryParse(_fullCard())!;
      final actions = card.sequences.last;

      expect(card.sequences.first.order, StepOrder.inOrder);
      expect(card.sequences.first.appliesTo, isNull);
      expect(actions.order, StepOrder.choose);
      expect(actions.choose, 'up to 1');
      expect(actions.appliesTo, 'chapters 3 and 4');
      expect(actions.steps.first.optional, isTrue);
    });

    test('shows at the top only sequences no step opens into', () {
      final card = PlayCard.tryParse(_fullCard())!;

      expect(card.topSequences.map((s) => s.name), ['Round']);
      expect(card.sequenceNamed('actions')!.name, 'Actions');
      expect(card.sequenceNamed('Combat'), isNull);
    });

    test('shows every sequence when they all open into each other', () {
      final json = _fullCard();
      final sequences = json['sequences'] as List;
      (sequences.last as Map)['steps'] = [
        _step(
          'Back',
          extra: {
            'expands': ['Round'],
          },
        ),
      ];

      final card = PlayCard.tryParse(json)!;

      expect(card.topSequences.length, 2);
    });

    test('reads an unknown order as in order', () {
      final json = _fullCard();
      ((json['sequences'] as List).first as Map)['order'] = 'sideways';

      expect(PlayCard.tryParse(json)!.sequences.first.order, StepOrder.inOrder);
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
          'sequences': [
            {'name': 'Empty', 'steps': <Object>[]},
          ],
          'rules': [
            {'name': 'No text', 'text': ''},
          ],
        }),
        isNull,
      );
    });

    test('drops malformed parts and keeps the rest', () {
      final json = _fullCard()
        ..['setup'] = [
          {'text': ' ', 'page': 2},
          'not a line',
          {'text': 'Shuffle the deck.', 'page': 3},
        ]
        ..['symbols'] = [
          {'name': '', 'text': 'Nameless'},
          {'name': 'Bridge', 'text': 'Joins two areas.'},
        ]
        ..['sequences'] = [
          {
            'name': '',
            'steps': [_step('Lost')],
          },
          {
            'name': 'Kept',
            'steps': [_step(''), _step('Do it')],
          },
        ];

      final card = PlayCard.tryParse(json)!;

      expect(card.setup.single.text, 'Shuffle the deck.');
      expect(card.symbols.single.name, 'Bridge');
      expect(card.sequences.single.name, 'Kept');
      expect(card.sequences.single.steps.single.text, 'Do it');
    });

    for (final page in [null, 0, -1, '3', 2.5]) {
      test('keeps a line whose page is $page, without a page', () {
        final json = _fullCard()
          ..['scoring'] = [
            {'text': 'One point per castle.', 'page': page},
          ];

        final line = PlayCard.tryParse(json)!.scoring.single;

        expect(line.text, 'One point per castle.');
        expect(line.page, isNull);
      });
    }

    test('reads a card with only symbols', () {
      final card = PlayCard.tryParse({
        'symbols': [
          {'name': 'Crown', 'text': 'One more Power token.'},
        ],
      })!;

      expect(card.symbols.single.name, 'Crown');
      expect(card.sequences, isEmpty);
    });

    test('treats wrongly typed lists as empty', () {
      final card = PlayCard.tryParse({
        'goal': 'Win.',
        'setup': 'shuffle',
        'sequences': {'name': 'x'},
        'rules': 'none',
      })!;

      expect(card.setup, isEmpty);
      expect(card.sequences, isEmpty);
      expect(card.rules, isEmpty);
    });
  });
}
