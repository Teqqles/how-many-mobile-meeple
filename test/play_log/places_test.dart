@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/places.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A spot [metresNorth] of a fixed point.
Position _at(double metresNorth, {double accuracy = 20}) => (
  latitude: 53.8 + metresNorth / 111195,
  longitude: -1.55,
  accuracy: accuracy,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('knows nowhere at first', () async {
    expect(await Places.nearest(_at(0)), isNull);
  });

  test('picks the nearest place in range', () async {
    await Places.remember('Home', _at(0));
    await Places.remember('Club', _at(120));

    expect(await Places.nearest(_at(20)), 'Home');
    expect(await Places.nearest(_at(100)), 'Club');
    expect(await Places.nearest(_at(400)), isNull);
  });

  test('looks further when the fix is rough, up to a limit', () async {
    await Places.remember('Home', _at(0));

    expect(await Places.nearest(_at(400, accuracy: 450)), 'Home');
    expect(await Places.nearest(_at(900, accuracy: 5000)), isNull);
  });

  test('moves a place saved again, whatever its case', () async {
    await Places.remember('home', _at(0));
    await Places.remember('Home', _at(5000));

    expect(await Places.nearest(_at(0)), isNull);
    expect(await Places.nearest(_at(5000)), 'Home');
  });
}
