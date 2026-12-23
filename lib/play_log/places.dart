import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// Where the device is, with how far out that may be, in metres.
typedef Position = ({double latitude, double longitude, double accuracy});

/// Finds where the device is, asking permission if need be. Throws when it
/// can't, or isn't allowed to.
typedef Locator = Future<Position> Function();

/// The spots the user has named, kept on this device only: never exported,
/// shared or sent anywhere.
class Places {
  static const String storageKey = 'play_places';

  /// How near counts as the same place: the fix's own accuracy, within these.
  static const double _minRadius = 150;
  static const double _maxRadius = 500;
  static const double _earthRadius = 6371000;

  /// The named place nearest [position], or null when none is close by.
  static Future<String?> nearest(Position position) async {
    final radius = position.accuracy.clamp(_minRadius, _maxRadius);
    String? closest;
    var closestDistance = double.infinity;
    for (final MapEntry(key: name, value: spot) in (await _load()).entries) {
      final distance = metresBetween(position, spot);
      if (distance <= radius && distance < closestDistance) {
        closest = name;
        closestDistance = distance;
      }
    }
    return closest;
  }

  /// Remembers [position] as [name], in place of where [name] was before.
  static Future<void> remember(String name, Position position) async {
    final places = await _load();
    places.removeWhere((known, _) => known.toLowerCase() == name.toLowerCase());
    places[name] = (position.latitude, position.longitude);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode({
        for (final MapEntry(key: name, value: (lat, lng)) in places.entries)
          name: [lat, lng],
      }),
    );
  }

  static Future<Map<String, (double, double)>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(storageKey);
    if (saved == null) return {};
    return {
      for (final MapEntry(key: name, :value)
          in (jsonDecode(saved) as Map<String, dynamic>).entries)
        if (value case [final num lat, final num lng])
          name: (lat.toDouble(), lng.toDouble()),
    };
  }

  /// Great-circle distance (haversine) from [a] to [b], a latitude and
  /// longitude.
  static double metresBetween(Position a, (double, double) b) {
    double radians(double degrees) => degrees * pi / 180;
    final (latitude, longitude) = b;
    final dLat = radians(latitude - a.latitude);
    final dLng = radians(longitude - a.longitude);
    final h =
        pow(sin(dLat / 2), 2) +
        cos(radians(a.latitude)) *
            cos(radians(latitude)) *
            pow(sin(dLng / 2), 2);
    return 2 * _earthRadius * asin(min(1, sqrt(h)));
  }
}
