import '../model/game_request.dart';
import '../model/items.dart';
import '../model/settings.dart';
import 'cafe.dart';

/// Asks for [cafe]'s games that seat [players] and, given [maxMinutes], fit in
/// that long. Built from the default settings, never the user's own sources or
/// filters.
GameRequest cafeRequest(Cafe cafe, {required int players, int? maxMinutes}) {
  final settings = Settings.defaultSettings();
  settings.setting(Settings.filterNumberOfPlayers.name)
    ..value = players
    ..enabled = true;
  if (maxMinutes != null) {
    settings.setting(Settings.filterMaximumTimeToPlay.name)
      ..value = maxMinutes
      ..enabled = true;
  }
  return GameRequest.from(settings, Items(cafe.sources));
}
