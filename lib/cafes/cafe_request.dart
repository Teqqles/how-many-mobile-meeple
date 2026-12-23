import '../model/game_request.dart';
import '../model/items.dart';
import '../model/settings.dart';
import 'cafe.dart';

/// Asks for [cafe]'s games: all of them, or those that seat [players] or fit in
/// [maxMinutes] where given. Built from the default settings, never the user's
/// own sources or filters.
GameRequest cafeRequest(Cafe cafe, {int? players, int? maxMinutes}) {
  final settings = Settings.defaultSettings();
  if (players != null) {
    settings.setting(Settings.filterNumberOfPlayers.name)
      ..value = players
      ..enabled = true;
  }
  if (maxMinutes != null) {
    settings.setting(Settings.filterMaximumTimeToPlay.name)
      ..value = maxMinutes
      ..enabled = true;
  }
  return GameRequest.from(settings, Items(cafe.sources));
}
