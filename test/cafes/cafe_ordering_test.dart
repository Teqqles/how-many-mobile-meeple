@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_ordering.dart';

Cafe _cafe(String name, String town, [double lat = 0, double lng = 0]) => Cafe(
  id: 'x',
  name: name,
  town: town,
  lat: lat,
  lng: lng,
  sources: const [],
);

void main() {
  test('sorts by town then name, ignoring case and accents', () {
    final sorted = byTown([
      _cafe('b', 'york'),
      _cafe('Zed', 'Łódź'),
      _cafe('A', 'York'),
      _cafe('Meeple', 'Leeds'),
    ]);
    expect([for (final c in sorted) c.name], ['Meeple', 'Zed', 'A', 'b']);
  });

  test('puts the nearest first, with how far it is', () {
    final sorted = byDistance(
      [
        _cafe('In York', 'York', 53.9600, -1.0873),
        _cafe('In Leeds', 'Leeds', 53.7997, -1.5492),
      ],
      (latitude: 53.8008, longitude: -1.5491, accuracy: 20),
    );
    expect([for (final d in sorted) d.cafe.name], ['In Leeds', 'In York']);
    expect(sorted.first.metres, closeTo(122, 5));
    expect(sorted.last.metres, closeTo(35100, 500));
  });

  test('finds part of a name or town, ignoring case and accents', () {
    final cafe = _cafe('Café Meeple', 'Wrocław');
    for (final query in [
      'cafe',
      'MEEP',
      'wroclaw',
      'Café',
      '',
      '  ',
      ' cafe ',
    ]) {
      expect(matchesCafe(cafe, query), isTrue, reason: '"$query"');
    }
    expect(matchesCafe(cafe, 'leeds'), isFalse);
  });

  test('labels distances', () {
    expect(distanceLabel(40), '0.0 km');
    expect(distanceLabel(420), '0.4 km');
    expect(distanceLabel(9960), '10 km');
    expect(distanceLabel(12345), '12 km');
  });
}
