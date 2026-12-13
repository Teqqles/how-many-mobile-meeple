import 'package:how_many_mobile_meeple/model/play_data.dart';

import 'play_log_entry.dart';

/// BGG usernames by lowercase player name, from plays that give both. A
/// username is its own name too. Names that go with several usernames are left
/// out, as there is no telling which person is meant.
Map<String, String> usernamesByName({
  required Iterable<BggPlay> bggPlays,
  required Iterable<PlayLogEntry> logged,
  String? primaryPlayer,
}) {
  // Keyed by lowercase username, as BGG treats "Ann" and "ann" as one account.
  final found = <String, Map<String, String>>{};
  void add(String name, String username) {
    if (username.isEmpty) return;
    for (final known in {name.toLowerCase(), username.toLowerCase()}) {
      (found[known] ??= {}).putIfAbsent(username.toLowerCase(), () => username);
    }
  }

  if (primaryPlayer != null) add(primaryPlayer, primaryPlayer);
  for (final play in bggPlays) {
    for (final player in play.players) {
      add(player.name, player.username);
    }
  }
  for (final entry in logged) {
    for (final player in entry.players) {
      add(player.name, player.username ?? '');
    }
  }
  return {
    for (final MapEntry(key: name, value: usernames) in found.entries)
      if (usernames.length == 1) name: usernames.values.single,
  };
}
