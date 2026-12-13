@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/player_usernames.dart';

Map<String, String> _from(
  List<(String name, String username)> onBgg, {
  List<PlayerResult> logged = const [],
  String? primaryPlayer,
}) => usernamesByName(
  primaryPlayer: primaryPlayer,
  bggPlays: [
    for (final (index, (name, username)) in onBgg.indexed)
      BggPlay(
        playId: index,
        players: [BggPlayer(name: name, username: username)],
      ),
  ],
  logged: [
    PlayLogEntry(
      id: 'a',
      gameId: 1,
      name: 'Azul',
      playedAt: DateTime(2026),
      players: logged,
    ),
  ],
);

void main() {
  test('finds a username by name or by itself, in any case', () {
    expect(_from([('Ann Lee', 'AnnL'), ('ANN LEE', 'annl')]), {
      'ann lee': 'AnnL',
      'annl': 'AnnL',
    });
  });

  test('leaves out names without a username', () {
    expect(_from([('Ann', '')], logged: [PlayerResult(name: 'Bob')]), isEmpty);
  });

  test('leaves out a name two people share, but not their usernames', () {
    expect(_from([('Dave', 'dave1'), ('Dave', 'dave2')]), {
      'dave1': 'dave1',
      'dave2': 'dave2',
    });
  });

  test("leaves out a name that is someone else's username", () {
    expect(_from([('Ann', 'annie'), ('Beth', 'ann')]), {
      'annie': 'annie',
      'beth': 'ann',
    });
  });

  test('learns from shared plays and the primary player', () {
    expect(
      _from(
        [],
        logged: [PlayerResult(name: 'Cat', username: 'cat9')],
        primaryPlayer: 'me',
      ),
      {'cat': 'cat9', 'cat9': 'cat9', 'me': 'me'},
    );
  });
}
