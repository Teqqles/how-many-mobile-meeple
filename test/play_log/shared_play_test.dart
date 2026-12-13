@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/shared_play.dart';

String _encoded(Object json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');

void main() {
  final entry = PlayLogEntry(
    id: 'play-1',
    gameId: 266192,
    name: 'Wingspan é 🏆',
    thumbnail: 'https://example.com/a.jpg',
    playedAt: DateTime(2026, 3, 4, 19, 5),
    players: [
      PlayerResult(name: 'Ann', won: true, score: 80),
      PlayerResult(name: 'Zoë', username: 'zoe_1'),
    ],
    minutes: 70,
    location: 'Home',
    comments: 'Private',
  );

  test('reads back everything but comments and thumbnail', () {
    final read = sharedPlayFrom(sharedPlayData(entry))!;
    expect(
      read.toJson(),
      entry.toJson()
        ..remove('c')
        ..remove('t'),
    );
  });

  test('needs no escaping in a link', () {
    expect(sharedPlayData(entry), matches(RegExp(r'^[A-Za-z0-9_-]+$')));
  });

  test('drops comments and thumbnails a link was made to carry', () {
    final read = sharedPlayFrom(_encoded(entry.toJson()))!;
    expect((read.comments, read.thumbnail), (null, null));
  });

  test('refuses what it cannot read', () {
    const play = {'i': 'a', 'g': 1, 'n': 'Azul', 'd': 0};
    expect(sharedPlayFrom(_encoded(play)), isNotNull);

    final data = sharedPlayData(entry);
    for (final bad in [
      null,
      '',
      'not a play!',
      data.substring(0, data.length ~/ 2),
      _encoded([1, 2]),
      _encoded({...play, 'i': ''}),
      _encoded({...play, 'g': 0}),
      _encoded({...play, 'g': 'x'}),
      _encoded({...play, 'n': ''}),
      _encoded({...play, 'd': 9e18.toInt()}),
      _encoded({
        ...play,
        'p': [
          for (var i = 0; i < 101; i++) {'n': 'P$i'},
        ],
      }),
    ]) {
      expect(sharedPlayFrom(bad), isNull, reason: '$bad');
    }
  });

  group('a BGG play', () {
    BggPlayRecord record({
      DateTime? date,
      int length = 0,
      List<BggPlayer> players = const [],
    }) => BggPlayRecord(
      gameId: 7,
      gameName: 'Catan',
      play: BggPlay(playId: 900, date: date, length: length, players: players),
    );

    test('is shared with its day, duration and players', () {
      final entry = playFromBgg(
        record(
          date: DateTime(2026, 5),
          length: 90,
          players: [
            BggPlayer(name: 'Ann Lee', username: 'annl', score: 10, win: true),
            BggPlayer(name: 'Bob'),
            BggPlayer(name: ''),
          ],
        ),
      )!;

      expect((entry.id, entry.gameId, entry.name), ('bgg-900', 7, 'Catan'));
      expect(entry.playedAt, DateTime(2026, 5, 1, 12));
      expect(entry.minutes, 90);
      expect(
        [for (final p in entry.players) (p.name, p.username, p.score, p.won)],
        [
          ('Ann Lee', 'annl', 10, true),
          ('Bob', null, null, false),
          ('Anonymous player', null, null, false),
        ],
      );
      expect(sharedPlayFrom(sharedPlayData(entry))!.toJson(), entry.toJson());
    });

    test('has no duration when BGG has none', () {
      expect(playFromBgg(record(date: DateTime(2026)))!.minutes, isNull);
    });

    test('is not shared without a date', () {
      expect(playFromBgg(record()), isNull);
    });
  });
}
