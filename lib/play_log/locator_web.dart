import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'places.dart';

/// The browser's location, which asks the user's permission the first time.
Locator? get deviceLocator => _browserPosition;

Future<Position> _browserPosition() {
  final found = Completer<Position>();
  web.window.navigator.geolocation.getCurrentPosition(
    (web.GeolocationPosition position) {
      found.complete((
        latitude: position.coords.latitude,
        longitude: position.coords.longitude,
        accuracy: position.coords.accuracy,
      ));
    }.toJS,
    (web.GeolocationPositionError error) {
      found.completeError(Exception('No location: ${error.message}'));
    }.toJS,
    web.PositionOptions(
      enableHighAccuracy: true,
      timeout: 15000,
      maximumAge: 60000,
    ),
  );
  return found.future;
}

/// Whether the user has already let the app see where they are, so that
/// [deviceLocator] won't ask. False where the browser won't say.
Future<bool> isLocationAllowed() async {
  final query = {'name': 'geolocation'}.jsify()! as JSObject;
  final status = await web.window.navigator.permissions.query(query).toDart;
  return status.state == 'granted';
}
