import 'dart:convert';

import 'package:how_many_mobile_meeple/model/play_data.dart';

import 'play_log_entry.dart';

/// More than any real play has; a link with more isn't one of ours.
const int _maxPlayers = 100;

/// A play loaded from BGG as one to share, or null when it has no date.
PlayLogEntry? playFromBgg(BggPlayRecord record) {
  final BggPlayRecord(:gameId, :gameName, :play) = record;
  final date = play.date;
  if (date == null) return null;
  return PlayLogEntry(
    id: bggPlayEntryId(play.playId),
    gameId: gameId,
    name: gameName,
    // BGG gives only a day. Noon stays on that day for friends in most other
    // time zones, where midnight would not.
    playedAt: DateTime(date.year, date.month, date.day, 12),
    players: [
      for (final player in play.players)
        PlayerResult(
          name: player.name.isEmpty ? 'Anonymous player' : player.name,
          username: player.username.isEmpty ? null : player.username,
          won: player.win,
          score: player.score,
        ),
    ],
    minutes: play.length > 0 ? play.length : null,
  );
}

/// The id a BGG play is shared under: always the same, so that it is known
/// when it is opened again.
String bggPlayEntryId(int playId) => 'bgg-$playId';

/// [entry] as text to put in a link, for a friend to read back with
/// [sharedPlayFrom]. Comments are left out, as they are the user's own notes.
/// So is the thumbnail, which the friend's app finds for itself.
String sharedPlayData(PlayLogEntry entry) {
  final json = entry.toJson()
    ..remove('c')
    ..remove('t');
  return base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
}

/// The play in [data], or null if it can't be read: cut short on the way, or
/// not written by [sharedPlayData].
///
/// It keeps its id, so a play opened twice is known to be the same one.
PlayLogEntry? sharedPlayFrom(String? data) {
  if (data == null) return null;
  try {
    final text = utf8.decode(base64Url.decode(base64Url.normalize(data)));
    final entry = PlayLogEntry.fromJson(
      (jsonDecode(text) as Map<String, dynamic>)
        ..remove('c')
        ..remove('t'),
    );
    final usable =
        entry.id.isNotEmpty &&
        entry.gameId > 0 &&
        entry.name.isNotEmpty &&
        entry.players.length <= _maxPlayers;
    return usable ? entry : null;
  } catch (_) {
    // The casts in fromJson throw errors, not exceptions, on the wrong types.
    return null;
  }
}
