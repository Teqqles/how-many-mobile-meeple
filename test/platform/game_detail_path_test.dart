@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/platform/router.dart';

Game _game({required bool expansion}) => Game(
  id: 111661,
  name: '7 Wonders: Cities',
  maxPlayers: 8,
  minPlayers: 2,
  maxPlaytime: 40,
  imageUrl: '',
  averageRating: 7,
  averageWeight: 2,
  isExpansion: expansion,
);

void main() {
  test('an expansion links to the expansion route', () {
    expect(
      Router.gameDetailPath(_game(expansion: true)),
      '/expansion/7+Wonders:+Cities/111661',
    );
  });

  test('a base game links to the game route', () {
    expect(
      Router.gameDetailPath(_game(expansion: false)),
      '/game/7+Wonders:+Cities/111661',
    );
  });
}
