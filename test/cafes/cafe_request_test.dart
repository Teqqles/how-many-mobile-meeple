@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

final _cafe = Cafe(
  id: 'x',
  name: 'X',
  town: 'Y',
  lat: 0,
  lng: 0,
  sources: [
    Item('111', itemType: ItemType.geekList),
    Item('someone', itemType: ItemType.collection),
  ],
);

void main() {
  test("asks for the cafe's sources, players and time", () {
    final request = cafeRequest(_cafe, players: 5, maxMinutes: 60);

    expect(request.items.itemList, _cafe.sources);
    expect(request.headers['Bgg-Filter-Player-Count'], '5');
    expect(request.headers['Bgg-Filter-Max-Duration'], '60');
    expect(request.headers['Bgg-Field-Whitelist'], contains('thumbnail'));
  });

  test('asks for everything when nothing is given', () {
    final headers = cafeRequest(_cafe).headers.keys;

    expect(headers, isNot(contains('Bgg-Filter-Player-Count')));
    expect(headers, isNot(contains('Bgg-Filter-Max-Duration')));
  });

  test('any length sends no time, and nothing else is filtered', () {
    final headers = cafeRequest(_cafe, players: 2).headers.keys;

    expect(headers, isNot(contains('Bgg-Filter-Max-Duration')));
    expect(headers, isNot(contains('Bgg-Filter-Min-Duration')));
    expect(headers, isNot(contains('Bgg-Filter-Min-Rating')));
    expect(headers, isNot(contains('Bgg-Filter-Complexity')));
    expect(headers, isNot(contains('Bgg-Filter-Mechanic')));
  });
}
