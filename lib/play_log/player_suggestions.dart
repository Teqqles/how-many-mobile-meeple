import 'package:how_many_mobile_meeple/model/game_play.dart';

/// How far back plays count as recent.
const int _recentMonths = 6;

/// Everyone across [plays]' opponents: those played with most in the six
/// months to [now] first, then those played with most ever, then by name. Spellings that differ only by case or outer spaces are one person,
/// listed under the spelling used most.
///
/// O(n) over the names recorded, plus a sort of the distinct people.
List<String> regularPlayers(Iterable<GamePlay> plays, {required DateTime now}) {
  final recentFrom = DateTime(now.year, now.month - _recentMonths, now.day);
  final spellings = <String, Map<String, int>>{};
  final recentPlays = <String, int>{};
  for (final play in plays) {
    final recent = play.date != null && !play.date!.isBefore(recentFrom);
    // Once per play, however often the play lists them.
    for (final name in {for (final name in play.opponents) name.trim()}) {
      if (name.isEmpty) continue;
      if (recent) {
        recentPlays.update(
          name.toLowerCase(),
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
      (spellings[name.toLowerCase()] ??= {}).update(
        name,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
  }

  final people = [
    for (final MapEntry(key: key, value: counts) in spellings.entries)
      (
        key: key,
        name: counts.entries.reduce((a, b) => b.value > a.value ? b : a).key,
        recent: recentPlays[key] ?? 0,
        plays: counts.values.fold(0, (sum, count) => sum + count),
      ),
  ];
  people.sort((a, b) {
    final byRecent = b.recent.compareTo(a.recent);
    if (byRecent != 0) return byRecent;
    final byPlays = b.plays.compareTo(a.plays);
    return byPlays != 0 ? byPlays : a.key.compareTo(b.key);
  });
  return [for (final person in people) person.name];
}

/// The [names] with a part starting with [query], ignoring case and keeping
/// their order: "s" finds both "Steve" and "Anna Smith". A blank [query]
/// matches every name.
List<String> matchNames(List<String> names, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return names;
  return [
    for (final name in names)
      if (' ${name.toLowerCase()}'.contains(' $needle')) name,
  ];
}
