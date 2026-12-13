@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/duplicate_plays.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';

final _evening = DateTime(2026, 5, 1, 23, 40);

PlayLogEntry _logged(
  String id, {
  int gameId = 1,
  DateTime? at,
  Map<String, int?> scores = const {},
}) => PlayLogEntry(
  id: id,
  gameId: gameId,
  name: 'Game',
  playedAt: at ?? _evening,
  players: [
    for (final MapEntry(key: name, value: score) in scores.entries)
      PlayerResult(name: name, score: score),
  ],
);

BggPlayRecord _bgg(
  int id, {
  int gameId = 1,
  String? date = '2026-05-01',
  Map<String, int?> scores = const {},
}) => BggPlayRecord(
  gameId: gameId,
  gameName: 'Game',
  play: BggPlay(
    playId: id,
    date: date == null ? null : DateTime.parse(date),
    players: [
      for (final MapEntry(key: name, value: score) in scores.entries)
        BggPlayer(name: name, score: score),
    ],
  ),
);

void main() {
  test('matches the same game on the same day, whatever the time', () {
    expect(loggedIdsByBggPlay([_logged('a')], [_bgg(9)]), {9: 'a'});
  });

  test('keeps other games, other days and undated plays apart', () {
    expect(
      loggedIdsByBggPlay(
        [_logged('a')],
        [
          _bgg(1, gameId: 2),
          _bgg(2, date: '2026-04-30'),
          _bgg(3, date: '2026-05-02'),
          _bgg(4, date: null),
        ],
      ),
      isEmpty,
    );
  });

  test('matches each play once', () {
    expect(
      loggedIdsByBggPlay([_logged('a'), _logged('b')], [_bgg(9)]),
      hasLength(1),
    );
    expect(
      loggedIdsByBggPlay([_logged('a')], [_bgg(8), _bgg(9)]),
      hasLength(1),
    );
  });

  test('pairs several plays in a day by their scores', () {
    expect(
      loggedIdsByBggPlay(
        [
          _logged('first', scores: {'Ann': 50, 'Bob': 40}),
          _logged('second', scores: {'Ann': 61, 'Bob': 72}),
        ],
        [
          _bgg(8, scores: {'Ann': 61, 'Bob': 72}),
          _bgg(9, scores: {'Ann': 50, 'Bob': 40}),
        ],
      ),
      {8: 'second', 9: 'first'},
    );
  });

  test('plays with no score in common are different plays', () {
    expect(
      loggedIdsByBggPlay(
        [
          _logged('a', scores: {'Ann': 50, 'Bob': 40}),
        ],
        [
          _bgg(9, scores: {'Ann': 61, 'Bob': 72}),
        ],
      ),
      isEmpty,
    );
  });

  test('allows renamed players, a corrected score and missing scores', () {
    final logged = [
      _logged('a', scores: {'Ann': 50, 'Bob': 40}),
    ];
    expect(
      loggedIdsByBggPlay(logged, [
        _bgg(9, scores: {'Ann Smith': 50, 'Robert': 41}),
      ]),
      {9: 'a'},
    );
    expect(
      loggedIdsByBggPlay(logged, [
        _bgg(9, scores: {'Ann': null, 'Bob': null}),
      ]),
      {9: 'a'},
    );
  });

  test('recognises a renamed player by username', () {
    final logged = PlayLogEntry(
      id: 'a',
      gameId: 1,
      name: 'Game',
      playedAt: _evening,
      players: [PlayerResult(name: 'Steve', username: 'SteveW')],
    );
    BggPlayRecord by(int id, String name, String username) => BggPlayRecord(
      gameId: 1,
      gameName: 'Game',
      play: BggPlay(
        playId: id,
        date: DateTime(2026, 5),
        players: [BggPlayer(name: name, username: username)],
      ),
    );
    expect(
      loggedIdsByBggPlay(
        [logged],
        [by(8, 'Ann', ''), by(9, 'Stephen', 'stevew')],
      ),
      {9: 'a'},
    );
  });
}
