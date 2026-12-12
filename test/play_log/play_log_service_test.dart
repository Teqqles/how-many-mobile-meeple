@Tags(['unit'])
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PlayLogService.resetForTesting();
    SharedPreferences.setMockInitialValues({});
  });

  PlayLogEntry entry(
    String id,
    int gameId,
    DateTime playedAt, {
    String name = 'Game',
    List<PlayerResult> players = const [],
  }) => PlayLogEntry(
    id: id,
    gameId: gameId,
    name: name,
    playedAt: playedAt,
    players: players,
  );

  group('PlayLogService', () {
    test('starts empty', () async {
      final service = await PlayLogService.instance();
      expect(service.entries, isEmpty);
    });

    test('logPlay adds an entry', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      expect(service.entries.length, 1);
    });

    test('allows the same game to be logged multiple times', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      service.logPlay(entry('b', 1, DateTime(2026, 2, 1)));
      expect(service.entries.length, 2);
      expect(service.playCount(1), 2);
    });

    test('entries are ordered newest first', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('old', 1, DateTime(2026, 1, 1)));
      service.logPlay(entry('new', 2, DateTime(2026, 6, 1)));
      expect(service.entries.first.id, 'new');
      expect(service.entries.last.id, 'old');
    });

    test('remove deletes an entry by id', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      service.logPlay(entry('b', 2, DateTime(2026, 2, 1)));
      service.remove('a');
      expect(service.entries.length, 1);
      expect(service.entries.first.id, 'b');
    });

    test('lastPlayed returns most recent play for a game', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      service.logPlay(entry('b', 1, DateTime(2026, 3, 1)));
      expect(service.lastPlayed(1), DateTime(2026, 3, 1));
    });

    test('lastPlayed returns null for a game never played', () async {
      final service = await PlayLogService.instance();
      expect(service.lastPlayed(99), isNull);
    });

    test('playCount returns zero for unknown game', () async {
      final service = await PlayLogService.instance();
      expect(service.playCount(99), 0);
    });

    test('locations lists each place once, most recent first', () async {
      final service = await PlayLogService.instance();
      expect(service.locations, isEmpty);

      PlayLogEntry at(String id, DateTime date, String? location) =>
          PlayLogEntry(
            id: id,
            gameId: 1,
            name: 'Catan',
            playedAt: date,
            location: location,
          );
      service
        ..logPlay(at('a', DateTime(2026, 2), 'Club'))
        ..logPlay(at('b', DateTime(2026, 1), 'Home'))
        ..logPlay(at('c', DateTime(2026, 3), null))
        ..logPlay(at('d', DateTime(2025), 'club'));

      expect(service.locations, ['Club', 'Home']);
    });

    test('update replaces an entry by id', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1), name: 'Catan'));
      service.update(
        entry(
          'a',
          1,
          DateTime(2026, 1, 1),
          name: 'Catan',
          players: [PlayerResult(name: 'Alice', won: true)],
        ),
      );
      expect(service.entries.length, 1);
      expect(service.entries.first.players.single.name, 'Alice');
    });

    test('update re-sorts when the date changes', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      service.logPlay(entry('b', 2, DateTime(2026, 2, 1)));
      // Move 'a' to be the most recent.
      service.update(entry('a', 1, DateTime(2026, 3, 1)));
      expect(service.entries.first.id, 'a');
    });

    test('update is a no-op for an unknown id', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      service.update(entry('missing', 9, DateTime(2026, 1, 1)));
      expect(service.entries.length, 1);
      expect(service.entries.first.id, 'a');
    });

    test('notifies listeners on update', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      var notified = false;
      service.addListener(() => notified = true);
      service.update(entry('a', 1, DateTime(2026, 2, 1)));
      expect(notified, isTrue);
    });

    test('notifies listeners on logPlay', () async {
      final service = await PlayLogService.instance();
      var notified = false;
      service.addListener(() => notified = true);
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      expect(notified, isTrue);
    });

    test('notifies listeners on remove', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      var notified = false;
      service.addListener(() => notified = true);
      service.remove('a');
      expect(notified, isTrue);
    });
  });

  group('persistence', () {
    test('saves entries to SharedPreferences', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1), name: 'Catan'));

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('play_log');
      expect(raw, isNotNull);
      expect(raw, contains('Catan'));
    });

    test('loads persisted entries on init', () async {
      final saved = entry('a', 1, DateTime(2026, 1, 1), name: 'Catan');
      SharedPreferences.setMockInitialValues({'play_log': '[${_json(saved)}]'});

      final service = await PlayLogService.instance();
      expect(service.entries.length, 1);
      expect(service.entries.first.name, 'Catan');
    });
  });

  group('export and import', () {
    final exportedAt = DateTime(2026, 12, 11, 9, 30);

    Future<String> exportOf(List<PlayLogEntry> plays) async {
      final service = await PlayLogService.instance();
      plays.forEach(service.logPlay);
      final json = service.exportJson(now: exportedAt);
      PlayLogService.resetForTesting();
      SharedPreferences.setMockInitialValues({});
      return json;
    }

    test('export wraps plays in a versioned envelope', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1), name: 'Catan'));

      final doc = jsonDecode(service.exportJson(now: exportedAt)) as Map;
      expect(doc['app'], 'howmanymeeple');
      expect(doc['type'], 'play_log');
      expect(doc['version'], 1);
      expect(doc['exported'], exportedAt.millisecondsSinceEpoch);
      expect(doc['plays'], [
        {
          'i': 'a',
          'g': 1,
          'n': 'Catan',
          'd': DateTime(2026, 1, 1).millisecondsSinceEpoch,
        },
      ]);
    });

    final bggPlay = BggPlayRecord(
      gameId: 55,
      gameName: 'Gloomhaven',
      play: BggPlay(
        playId: 900,
        date: DateTime(2026, 5, 1),
        length: 120,
        players: [
          BggPlayer(name: 'Ann', username: 'ann', score: 42, win: true),
          BggPlayer(name: 'Bob'),
        ],
      ),
    );

    test('export lists BGG plays apart, in the API shape', () async {
      final service = await PlayLogService.instance();

      final doc = jsonDecode(
        service.exportJson(now: exportedAt, bggPlays: [bggPlay]),
      ) as Map;
      expect(doc['plays'], isEmpty);
      expect(doc['bgg_plays'], [
        {
          'game_id': 55,
          'game_name': 'Gloomhaven',
          'play_id': 900,
          'date': '2026-05-01',
          'length': 120,
          'players': [
            {'name': 'Ann', 'username': 'ann', 'score': 42, 'win': true},
            {'name': 'Bob', 'win': false},
          ],
        },
      ]);
    });

    test('import skips the BGG plays, which load from BGG', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      final json = service.exportJson(bggPlays: [bggPlay]);
      PlayLogService.resetForTesting();
      SharedPreferences.setMockInitialValues({});

      final fresh = await PlayLogService.instance();
      expect(fresh.importJson(json), 1);
      expect(fresh.entries.single.id, 'a');
    });

    test('round trips plays into an empty log', () async {
      final json = await exportOf([
        entry(
          'a',
          1,
          DateTime(2026, 1, 1),
          name: 'Catan',
          players: [PlayerResult(name: 'Ann', won: true, score: 10)],
        ),
        entry('b', 2, DateTime(2026, 2, 1), name: 'Azul'),
      ]);

      final service = await PlayLogService.instance();
      expect(service.importJson(json), 2);
      expect(service.entries.map((e) => e.id), ['b', 'a']);
      final catan = service.entries.last;
      expect(catan.name, 'Catan');
      expect(catan.playedAt, DateTime(2026, 1, 1));
      expect(catan.players.single.name, 'Ann');
      expect(catan.players.single.won, isTrue);
      expect(catan.players.single.score, 10);
    });

    test('re-importing the same file adds nothing', () async {
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));
      final json = service.exportJson();

      expect(service.importJson(json), 0);
      expect(service.entries.length, 1);
    });

    test('merges by id, keeping new plays and updating known ones', () async {
      final json = await exportOf([
        entry('a', 1, DateTime(2026, 1, 1), name: 'Renamed'),
        entry('c', 3, DateTime(2026, 3, 1)),
      ]);
      final service = await PlayLogService.instance();
      service.logPlay(entry('a', 1, DateTime(2026, 1, 1), name: 'Original'));
      service.logPlay(entry('b', 2, DateTime(2026, 2, 1)));

      expect(service.importJson(json), 1);
      expect(service.entries.map((e) => e.id), ['c', 'b', 'a']);
      expect(service.entries.last.name, 'Renamed');
    });

    test('accepts a bare list of entries', () async {
      final service = await PlayLogService.instance();
      final json = jsonEncode([entry('a', 1, DateTime(2026, 1, 1)).toJson()]);

      expect(service.importJson(json), 1);
      expect(service.entries.single.id, 'a');
    });

    test('updates play counts and last played', () async {
      final json = await exportOf([
        entry('a', 7, DateTime(2026, 1, 1)),
        entry('b', 7, DateTime(2026, 4, 1)),
      ]);
      final service = await PlayLogService.instance();

      service.importJson(json);
      expect(service.playCount(7), 2);
      expect(service.lastPlayed(7), DateTime(2026, 4, 1));
    });

    test('persists imported plays and notifies listeners', () async {
      final json = await exportOf([
        entry('a', 1, DateTime(2026, 1, 1), name: 'Catan'),
      ]);
      final service = await PlayLogService.instance();
      var notified = false;
      service.addListener(() => notified = true);

      service.importJson(json);
      await Future<void>.delayed(Duration.zero);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('play_log'), contains('Catan'));
      expect(notified, isTrue);
    });

    for (final (label, json) in [
      ('invalid JSON', 'not json {'),
      ('a JSON object of another type', '{"type":"favourites","plays":[]}'),
      ('a newer format version', '{"type":"play_log","version":2,"plays":[]}'),
      ('a scalar', '42'),
      ('an entry missing fields', '[{"i":"a"}]'),
      ('a list of non-objects', '[1, 2]'),
    ]) {
      test('rejects $label with a FormatException', () async {
        final service = await PlayLogService.instance();
        service.logPlay(entry('a', 1, DateTime(2026, 1, 1)));

        expect(() => service.importJson(json), throwsFormatException);
        expect(service.entries.length, 1);
      });
    }
  });
}

String _json(PlayLogEntry e) {
  final t = e.playedAt.millisecondsSinceEpoch;
  return '{"i":"${e.id}","g":${e.gameId},"n":"${e.name}","d":$t}';
}
