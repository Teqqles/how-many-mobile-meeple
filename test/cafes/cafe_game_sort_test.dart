@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_game_sort.dart';
import 'package:how_many_mobile_meeple/model/game.dart';

Game _game(
  String name, {
  int players = 4,
  int minutes = 60,
  double weight = 2,
  double rating = 7,
}) => Game(
  id: name.hashCode,
  name: name,
  minPlayers: 1,
  maxPlayers: players,
  maxPlaytime: minutes,
  imageUrl: '',
  averageRating: rating,
  averageWeight: weight,
);

String _names(CafeGameSort sort, List<Game> games) =>
    sort.apply(games).map((game) => game.name).join(' ');

void main() {
  const up = true;
  const down = false;

  CafeGameSort by(CafeGameField field, bool ascending) =>
      CafeGameSort(field, ascending: ascending);

  test('sorts by each figure, either way', () {
    final games = [
      _game('b', players: 2, minutes: 90, weight: 3, rating: 6),
      _game('A', players: 6, minutes: 30, weight: 1, rating: 8),
    ];
    expect(_names(by(CafeGameField.name, up), games), 'A b');
    expect(_names(by(CafeGameField.name, down), games), 'b A');
    expect(_names(by(CafeGameField.players, up), games), 'b A');
    expect(_names(by(CafeGameField.maxPlaytime, up), games), 'A b');
    expect(_names(by(CafeGameField.weight, down), games), 'b A');
    expect(_names(CafeGameSort.bestRated, games), 'A b');
  });

  test('puts games without the figure last, either way', () {
    final games = [_game('none', minutes: 0), _game('some', minutes: 45)];
    expect(_names(by(CafeGameField.maxPlaytime, up), games), 'some none');
    expect(_names(by(CafeGameField.maxPlaytime, down), games), 'some none');
  });

  test('ties go to the best rated, then by name', () {
    final games = [_game('c'), _game('b', rating: 8), _game('a')];
    expect(_names(by(CafeGameField.players, up), games), 'b a c');
  });

  test('picking a field again turns it round', () {
    final time = CafeGameSort.bestRated.picking(CafeGameField.maxPlaytime);
    expect((time.field, time.ascending), (CafeGameField.maxPlaytime, true));
    expect(time.picking(CafeGameField.maxPlaytime).ascending, isFalse);
    expect(time.picking(CafeGameField.rating).ascending, isFalse);
  });
}
