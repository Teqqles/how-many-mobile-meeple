import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:how_many_mobile_meeple/app_common.dart';

import 'placement.dart';
import 'play_log_entry.dart';

/// Longest comment sent, as the whole play travels in the link.
const int _maxComments = 500;

/// Whether this is a device BG Stats runs on: a phone or tablet, in the
/// browser too. Elsewhere a link to it leads nowhere useful.
bool get canPostToBgStats => switch (defaultTargetPlatform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// A link that opens BG Stats with [entry] ready to import, or a page about
/// the app where it isn't installed. The format is described at
/// https://www.bgstatsapp.com/support/push-plays-to-bg-stats-from-other-apps-or-websites/
///
/// BG Stats knows a play by its id, so sending one again updates it, and
/// remembers which of its players and games ours were matched to.
///
/// Leave comments out with [withComments] when the link is for someone else.
Uri bgStatsLink(PlayLogEntry entry, {bool withComments = true}) {
  // Not Uri's queryParameters, which write a space as "+": not every parser
  // turns that back into a space.
  final data = Uri.encodeComponent(
    jsonEncode(_playData(entry, withComments: withComments)),
  );
  return Uri.parse('https://app.bgstatsapp.com/createPlay.html?data=$data');
}

/// A link that opens BG Stats on a new play, with the game and [location]
/// already chosen when given. Described on the same page as [bgStatsLink].
Uri bgStatsAddPlayLink({int? gameId, String? location}) {
  final known = [
    if (gameId != null) 'gameId=$gameId',
    if (location != null) 'location=${Uri.encodeComponent(location)}',
  ];
  return Uri.parse(
    'https://app.bgstatsapp.com/addPlay.html'
    '${known.isEmpty ? '' : '?'}${known.join('&')}',
  );
}

Map<String, dynamic> _playData(
  PlayLogEntry entry, {
  required bool withComments,
}) => {
  'sourceName': AppCommon.appTitle,
  'sourcePlayId': entry.id,
  'playDate': _utcDateTime(entry.playedAt),
  'durationMin': ?entry.minutes,
  'location': ?entry.location,
  if (withComments) 'comments': ?_shortened(entry.comments),
  'game': {
    'name': entry.name,
    'sourceGameId': '${entry.gameId}',
    'bggId': entry.gameId,
    'highestWins': !(_lowestWins(entry) ?? false),
    'noPoints': false,
  },
  'players': [
    for (final player in entry.players)
      {
        'name': player.name,
        'sourcePlayerId': _playerId(player),
        // Not recorded here, but the app rejects a play without it.
        'startPlayer': false,
        'winner': player.won,
        'score': ?player.score,
      },
  ],
};

/// What BG Stats remembers a player by: their BGG username, else only a name.
/// Marked as one, so that it is never taken for someone else's name.
String _playerId(PlayerResult player) => switch (player.username) {
  final username? => 'bgg:${username.toLowerCase()}',
  null => player.name.toLowerCase(),
};

bool? _lowestWins(PlayLogEntry entry) => lowestScoreWins([
  for (final player in entry.players)
    (isSelf: false, won: player.won, score: player.score),
]);

/// [date] in UTC as `yyyy-MM-dd HH:mm:ss`.
String _utcDateTime(DateTime date) =>
    date.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' ');

String? _shortened(String? comments) {
  if (comments == null || comments.runes.length <= _maxComments) {
    return comments;
  }
  return '${String.fromCharCodes(comments.runes.take(_maxComments - 1))}…';
}
