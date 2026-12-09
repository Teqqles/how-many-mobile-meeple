@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/game_expansion_card.dart';
import 'package:how_many_mobile_meeple/model/game.dart';

Game _expansion() => Game(
  id: 20,
  name: 'Cthulhu Wars: Azathoth',
  maxPlayers: 4,
  minPlayers: 2,
  maxPlaytime: 30,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  isExpansion: true,
);

void main() {
  group('shortExpansionName', () {
    test('drops the base game name and its separator', () {
      expect(
        shortExpansionName('Cthulhu Wars: Azathoth', 'Cthulhu Wars'),
        'Azathoth',
      );
      expect(shortExpansionName('7 Wonders – Armada', '7 Wonders'), 'Armada');
    });

    test('keeps a name that does not lead with the base name', () {
      expect(
        shortExpansionName('Tides of Cthulhu', 'Cthulhu Wars'),
        'Tides of Cthulhu',
      );
      expect(
        shortExpansionName('Cthulhu Wars', 'Cthulhu Wars'),
        'Cthulhu Wars',
      );
      expect(shortExpansionName('Azathoth', null), 'Azathoth');
    });

    test('treats regex characters in the base name literally', () {
      expect(shortExpansionName('Hey (That): Fish', 'Hey (That)'), 'Fish');
    });
  });

  group('GameExpansionCard', () {
    Widget wrap(Widget card) => MaterialApp(
      home: Scaffold(body: Center(child: card)),
    );

    testWidgets('shows a tick only when owned', (tester) async {
      await tester.pumpWidget(
        wrap(GameExpansionCard(expansion: _expansion(), label: 'Azathoth')),
      );
      expect(find.text('Azathoth'), findsOneWidget);
      expect(find.byKey(const ValueKey('expansion-owned-badge')), findsNothing);

      await tester.pumpWidget(
        wrap(
          GameExpansionCard(
            expansion: _expansion(),
            label: 'Azathoth',
            owned: true,
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('expansion-owned-badge')),
        findsOneWidget,
      );
    });

    testWidgets('calls onTap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        wrap(
          GameExpansionCard(
            expansion: _expansion(),
            label: 'Azathoth',
            onTap: () => taps++,
          ),
        ),
      );

      await tester.tap(find.text('Azathoth'));
      expect(taps, 1);
    });
  });
}
