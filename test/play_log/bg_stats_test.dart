@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';

PlayLogEntry _entry({
  List<PlayerResult> players = const [],
  int? minutes,
  String? location,
  String? comments,
}) => PlayLogEntry(
  id: 'play-1',
  gameId: 266192,
  name: 'Wingspan',
  playedAt: DateTime.utc(2026, 3, 4, 19, 5, 6, 789),
  players: players,
  minutes: minutes,
  location: location,
  comments: comments,
);

Map<String, dynamic> _dataOf(PlayLogEntry entry) =>
    jsonDecode(bgStatsLink(entry).queryParameters['data']!)
        as Map<String, dynamic>;

void main() {
  test('carries every detail of the play', () {
    final data = _dataOf(
      _entry(
        players: [
          PlayerResult(name: 'Ann', won: true, score: 80),
          PlayerResult(name: 'Bob', score: 71),
        ],
        minutes: 70,
        location: 'Home',
        comments: 'Close!',
      ),
    );

    expect(data, {
      'sourceName': 'How Many Meeple?',
      'sourcePlayId': 'play-1',
      'playDate': '2026-03-04 19:05:06',
      'durationMin': 70,
      'location': 'Home',
      'comments': 'Close!',
      'game': {
        'name': 'Wingspan',
        'sourceGameId': '266192',
        'bggId': 266192,
        'highestWins': true,
        'noPoints': false,
      },
      'players': [
        {
          'name': 'Ann',
          'sourcePlayerId': 'ann',
          'startPlayer': false,
          'winner': true,
          'score': 80,
        },
        {
          'name': 'Bob',
          'sourcePlayerId': 'bob',
          'startPlayer': false,
          'winner': false,
          'score': 71,
        },
      ],
    });
  });

  test('leaves comments out of a link for someone else', () {
    final link = bgStatsLink(_entry(comments: 'Private'), withComments: false);
    expect(link.toString(), isNot(contains('comments')));
    expect(link.toString(), isNot(contains('Private')));
  });

  test('sends the date in UTC', () {
    final local = DateTime(2026, 7, 1, 23, 30);
    final entry = PlayLogEntry(
      id: 'a',
      gameId: 1,
      name: 'Azul',
      playedAt: local,
    );
    expect(DateTime.parse('${_dataOf(entry)['playDate']}Z'), local.toUtc());
  });

  test('leaves out what was not recorded', () {
    final data = _dataOf(_entry(players: [PlayerResult(name: 'Ann')]));

    expect(data.keys, isNot(contains('durationMin')));
    expect(data.keys, isNot(contains('location')));
    expect(data.keys, isNot(contains('comments')));
    expect((data['players'] as List).single, isNot(contains('score')));
  });

  test('says low scores win when the winner had the lowest', () {
    final data = _dataOf(
      _entry(
        players: [
          PlayerResult(name: 'Ann', won: true, score: 3),
          PlayerResult(name: 'Bob', score: 12),
          PlayerResult(name: 'Cat'),
        ],
      ),
    );
    expect((data['game'] as Map)['highestWins'], isFalse);
  });

  test('survives awkward characters, with spaces written as %20', () {
    const comments = 'A & B + 50% #1 "wow" = é 🏆';
    final entry = _entry(comments: comments);

    expect(_dataOf(entry)['comments'], comments);
    expect(bgStatsLink(entry).toString(), contains('%20'));
    expect(bgStatsLink(entry).toString(), isNot(contains('+')));
    expect(bgStatsLink(entry).hasFragment, isFalse);
  });

  test('shortens a very long comment without splitting an emoji', () {
    final sent = _dataOf(_entry(comments: '🏆' * 600))['comments'] as String;
    expect(sent, '${'🏆' * 499}…');
  });

  test('knows a player by BGG username, however their name is written', () {
    final data = _dataOf(
      _entry(
        players: [
          PlayerResult(name: 'Steve', username: 'SteveW'),
          PlayerResult(name: 'stevew'),
        ],
      ),
    );
    expect(
      [for (final player in data['players'] as List) player['sourcePlayerId']],
      ['bgg:stevew', 'stevew'],
    );
  });
}
