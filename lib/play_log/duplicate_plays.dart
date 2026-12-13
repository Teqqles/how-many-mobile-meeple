import 'package:how_many_mobile_meeple/model/play_data.dart';

import 'play_log_entry.dart';

/// The plays in [logged] that are also in [bggPlays] - sent on to BGG by
/// another app, or entered in both - as the logged play's id by BGG play id.
///
/// The two share no id, so they are matched on game and day. Each play matches
/// one other at most, so two plays in a day are only both matched when BGG has
/// two as well. Plays whose scores have nothing in common are different ones.
/// Names may differ, as other apps let people rename their players: they and
/// usernames only help choose between several matches.
Map<int, String> loggedIdsByBggPlay(
  Iterable<PlayLogEntry> logged,
  Iterable<BggPlayRecord> bggPlays,
) {
  final loggedOn = <(int, DateTime), List<PlayLogEntry>>{};
  for (final entry in logged) {
    (loggedOn[(entry.gameId, _dayOf(entry.playedAt))] ??= []).add(entry);
  }

  final pairs = [
    for (final BggPlayRecord(:gameId, :play) in bggPlays)
      if (play.date case final date?)
        for (final entry
            in loggedOn[(gameId, _dayOf(date))] ?? const <PlayLogEntry>[])
          if (_likeness(entry, play) case final likeness?)
            (entryId: entry.id, playId: play.playId, likeness: likeness),
  ]..sort((a, b) => b.likeness.compareTo(a.likeness));

  final matches = <int, String>{};
  final matchedEntries = <String>{};
  for (final (:entryId, :playId, likeness: _) in pairs) {
    if (matches.containsKey(playId) || !matchedEntries.add(entryId)) continue;
    matches[playId] = entryId;
  }
  return matches;
}

DateTime _dayOf(DateTime date) => DateTime(date.year, date.month, date.day);

/// How many scores and players the two have in common; null when both have
/// scores and share none, so can't be the same play.
int? _likeness(PlayLogEntry entry, BggPlay play) {
  final scores = [for (final player in entry.players) ?player.score];
  final bggScores = [for (final player in play.players) ?player.score];
  final sharedScores = _shared(scores, bggScores);
  if (scores.isNotEmpty && bggScores.isNotEmpty && sharedScores == 0) {
    return null;
  }
  return sharedScores + _sharedPlayers(entry.players, play.players);
}

/// How many of [logged] are in [onBgg], by username or name.
int _sharedPlayers(List<PlayerResult> logged, List<BggPlayer> onBgg) {
  final unmatched = [...onBgg];
  return logged.where((player) {
    final username = player.username?.toLowerCase();
    final index = unmatched.indexWhere(
      (other) =>
          (username != null && other.username.toLowerCase() == username) ||
          other.name.toLowerCase() == player.name.toLowerCase(),
    );
    if (index < 0) return false;
    unmatched.removeAt(index);
    return true;
  }).length;
}

/// How many of [a] are in [b], each of [b] counting once.
int _shared<T>(List<T> a, List<T> b) {
  final unmatched = [...b];
  return a.where(unmatched.remove).length;
}
