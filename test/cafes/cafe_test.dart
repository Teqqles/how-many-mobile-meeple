@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

Map<String, Object?> _record([Map<String, Object?> changes = const {}]) => {
  'id': 'dice-and-dough-leeds',
  'name': 'Dice & Dough',
  'town': 'Leeds',
  'lat': 53.7997,
  'lng': -1.5492,
  'sources': [
    {'type': 'geeklist', 'id': '312345'},
    {'type': 'collection', 'id': 'DiceAndDough'},
  ],
  ...changes,
};

String _list(List<Object?> records) => jsonEncode({'cafes': records});

void main() {
  test('reads a cafe and its sources', () {
    final cafe = parseCafes(_list([_record()])).single;

    expect(cafe.id, 'dice-and-dough-leeds');
    expect(cafe.name, 'Dice & Dough');
    expect(cafe.town, 'Leeds');
    expect((cafe.lat, cafe.lng), (53.7997, -1.5492));
    expect(cafe.sources, [
      Item('312345', itemType: ItemType.geekList),
      Item('DiceAndDough', itemType: ItemType.collection),
    ]);
  });

  test('reads the website, where there is one', () {
    final cafes = parseCafes(
      _list([
        _record({'website': 'https://dice.example/'}),
        _record({'id': 'other'}),
      ]),
    );
    expect(cafes.first.website, Uri.parse('https://dice.example/'));
    expect(cafes.last.website, isNull);
  });

  test('a username of digits stays a collection', () {
    final cafe = parseCafes(
      _list([
        _record({
          'sources': [
            {'type': 'collection', 'id': '1234'},
          ],
        }),
      ]),
    ).single;
    expect(cafe.sources.single.itemType, ItemType.collection);
  });

  test('refuses two cafes with one id', () {
    expect(
      () => parseCafes(_list([_record(), _record()])),
      throwsFormatException,
    );
  });

  test('refuses a file that is not a cafe list', () {
    expect(() => parseCafes('[]'), throwsFormatException);
    expect(() => parseCafes('<!DOCTYPE html>'), throwsFormatException);
  });

  for (final (problem, changes) in <(String, Map<String, Object?>)>[
    ('no latitude', {'lat': null}),
    ('no longitude', {'lng': null}),
    ('a latitude off the map', {'lat': 153.8}),
    ('no name', {'name': ''}),
    ('a website without its scheme', {'website': 'www.dice.example'}),
    ('a website that would run a script', {'website': 'javascript:alert(1)'}),
    ('no sources', {'sources': <Object>[]}),
    ('an id that is not a slug', {'id': 'Dice & Dough'}),
    (
      'an unknown kind of source',
      {
        'sources': [
          {'type': 'hot', 'id': 'trending'},
        ],
      },
    ),
    (
      'a geeklist that is not a number',
      {
        'sources': [
          {'type': 'geeklist', 'id': 'library'},
        ],
      },
    ),
  ]) {
    test('refuses $problem', () {
      expect(
        () => parseCafes(_list([_record(changes)])),
        throwsFormatException,
      );
    });
  }
}
