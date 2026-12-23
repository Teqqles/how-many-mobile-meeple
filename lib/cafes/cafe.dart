import 'dart:convert';

import '../model/item.dart';

/// A board game cafe whose library is on BoardGameGeek.
class Cafe {
  /// The last part of the cafe's link. Never changes, even if the cafe is
  /// renamed: printed QR codes carry it.
  final String id;
  final String name;
  final String town;
  final double lat;
  final double lng;

  /// The cafe's own site, where it has one.
  final Uri? website;

  /// The collections and geeklists that together list the cafe's games. BGG
  /// limits a geeklist's size, so a big library is often split over several.
  final List<Item> sources;

  const Cafe({
    required this.id,
    required this.name,
    required this.town,
    required this.lat,
    required this.lng,
    this.website,
    required this.sources,
  });

  /// The cafe on a map, by name so its opening hours and directions show.
  Uri get mapLink => Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '$name, $town',
  });
}

final _slug = RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$');

/// Reads the cafe list in `web/cafes.json`. Throws a [FormatException] naming
/// the first record that isn't right.
List<Cafe> parseCafes(String json) {
  final decoded = jsonDecode(json);
  if (decoded case {'cafes': final List<dynamic> records}) {
    final cafes = [for (final record in records) _parseCafe(record)];
    final seen = <String>{};
    for (final cafe in cafes) {
      if (!seen.add(cafe.id)) {
        throw FormatException('Two cafes have the id ${cafe.id}');
      }
    }
    return cafes;
  }
  throw const FormatException('Expected an object with a list of cafes');
}

Cafe _parseCafe(Object? record) {
  if (record
      case {
        'id': final String id,
        'name': final String name,
        'town': final String town,
        'lat': final num lat,
        'lng': final num lng,
        'sources': final List<dynamic> sources,
      }
      when _slug.hasMatch(id) &&
          name.isNotEmpty &&
          town.isNotEmpty &&
          lat.abs() <= 90 &&
          lng.abs() <= 180 &&
          sources.isNotEmpty) {
    return Cafe(
      id: id,
      name: name,
      town: town,
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      website: _parseWebsite((record as Map)['website'], id),
      sources: [for (final source in sources) _parseSource(source, id)],
    );
  }
  throw FormatException('Not a valid cafe: $record');
}

Uri? _parseWebsite(Object? website, String cafeId) {
  if (website == null) return null;
  final link = website is String ? Uri.tryParse(website) : null;
  if (link != null &&
      (link.isScheme('https') || link.isScheme('http')) &&
      link.host.isNotEmpty) {
    return link;
  }
  throw FormatException('Not a valid website for $cafeId: $website');
}

Item _parseSource(Object? source, String cafeId) => switch (source) {
  {'type': 'collection', 'id': final String name} when name.isNotEmpty => Item(
    name,
    itemType: ItemType.collection,
  ),
  {'type': 'geeklist', 'id': final String id} when int.tryParse(id) != null =>
    Item(id, itemType: ItemType.geekList),
  _ => throw FormatException('Not a valid source for $cafeId: $source'),
};
