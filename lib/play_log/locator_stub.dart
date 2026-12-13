import 'places.dart';

/// Only the web app can ask where it is so far.
Locator? get deviceLocator => null;

/// Whether the user has already let the app see where they are.
Future<bool> isLocationAllowed() async => false;
