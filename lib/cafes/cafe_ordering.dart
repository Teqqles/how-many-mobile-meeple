import '../play_log/places.dart';
import 'cafe.dart';

typedef CafeDistance = ({Cafe cafe, double metres});

/// [cafes] by town, then name.
List<Cafe> byTown(List<Cafe> cafes) => [...cafes]
  ..sort((a, b) {
    final town = plainLetters(a.town).compareTo(plainLetters(b.town));
    return town != 0
        ? town
        : plainLetters(a.name).compareTo(plainLetters(b.name));
  });

/// [cafes] nearest [position] first, with how far each is.
List<CafeDistance> byDistance(List<Cafe> cafes, Position position) => [
  for (final cafe in cafes)
    (cafe: cafe, metres: Places.metresBetween(position, (cafe.lat, cafe.lng))),
]..sort((a, b) => a.metres.compareTo(b.metres));

/// Whether [cafe]'s name or town has [query] in it. A blank one matches all.
bool matchesCafe(Cafe cafe, String query) {
  final wanted = plainLetters(query.trim());
  return plainLetters(cafe.name).contains(wanted) ||
      plainLetters(cafe.town).contains(wanted);
}

/// "0.4 km", or "12 km" from 10 km up.
String distanceLabel(double metres) {
  final km = metres / 1000;
  return '${km.toStringAsFixed(km < 9.95 ? 1 : 0)} km';
}

const Map<String, String> _accented = {
  'a': 'àáâãäåāăą',
  'c': 'çćčĉ',
  'd': 'ďđð',
  'e': 'èéêëēęěė',
  'g': 'ğģ',
  'i': 'ìíîïīįı',
  'l': 'łľļĺ',
  'n': 'ñńňņ',
  'o': 'òóôõöøōő',
  'r': 'řŕ',
  's': 'śšşșß',
  't': 'ťţț',
  'u': 'ùúûüūůűų',
  'y': 'ýÿ',
  'z': 'źżž',
};

final Map<String, String> _plain = {
  for (final MapEntry(key: plain, value: accented) in _accented.entries)
    for (final letter in accented.split('')) letter: plain,
  '’': "'",
};

/// [text] in lower case without accents, so "cafe" finds "Café".
String plainLetters(String text) => [
  for (final letter in text.toLowerCase().split('')) _plain[letter] ?? letter,
].join();
