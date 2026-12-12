import 'package:how_many_mobile_meeple/model/game_play.dart';

/// Everyone across [plays]' opponents, most plays together first, then by
/// name. Spellings that differ only by case or outer spaces are one person,
/// listed under the spelling used most.
///
/// O(n) over the names recorded, plus a sort of the distinct people.
List<String> regularPlayers(Iterable<GamePlay> plays) {
  final spellings = <String, Map<String, int>>{};
  for (final play in plays) {
    // Once per play, however often the play lists them.
    for (final name in {for (final name in play.opponents) name.trim()}) {
      if (name.isEmpty) continue;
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
        plays: counts.values.fold(0, (sum, count) => sum + count),
      ),
  ];
  people.sort((a, b) {
    final byPlays = b.plays.compareTo(a.plays);
    return byPlays != 0 ? byPlays : a.key.compareTo(b.key);
  });
  return [for (final person in people) person.name];
}

/// The [names] with a part starting with [query], ignoring case and keeping
/// their order: "s" finds both "Steve" and "Anna Smith". A blank [query]
/// matches every name.
List<String> matchPlayers(List<String> names, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return names;
  return [
    for (final name in names)
      if (' ${name.toLowerCase()}'.contains(' $needle')) name,
  ];
}
