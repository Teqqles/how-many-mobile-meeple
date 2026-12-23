import 'analytics.dart';

/// The planner mode a person switches to.
enum AppMode {
  guided('guided'),
  advanced('advanced'),
  oneGame('one_game'),
  gameNight('game_night'),
  cafes('cafes');

  final String wireName;
  const AppMode(this.wireName);
}

/// The guided flow's steps, in order.
enum GuidedStep {
  source,
  players,
  time,
  style,
  done;

  /// The step at flow index [index], or null when out of range.
  static GuidedStep? at(int index) =>
      index >= 0 && index < values.length ? values[index] : null;
}

/// Which control started a feature, so layouts can be compared.
enum EntryPoint {
  /// The floating buttons at the bottom of the advanced planner.
  fab('fab'),

  /// The left-hand feature drawer.
  drawer('drawer'),

  /// The guided flow's buttons.
  guided('guided'),

  /// The Quick Pick sheet's "Pick a Game".
  quickPick('quick_pick');

  final String wireName;
  const EntryPoint(this.wireName);
}

/// How a link left the app.
enum ShareVia {
  /// The platform share sheet opened.
  shareSheet('share_sheet'),

  /// No share sheet; the link was shown in a copy-link dialog.
  copyLink('copy_link'),

  /// No share sheet; the link went straight to the clipboard.
  clipboard('clipboard');

  final String wireName;
  const ShareVia(this.wireName);
}

/// How a cafe's page was reached.
enum CafeEntry {
  /// A link, or a QR code at the cafe.
  link('link'),
  picker('picker'),

  /// The home page's way back to the last cafe opened.
  remembered('remembered');

  final String wireName;
  const CafeEntry(this.wireName);

  /// The entry [wireName] names; anything else came by a [link].
  static CafeEntry fromWireName(Object? wireName) =>
      values.where((entry) => entry.wireName == wireName).firstOrNull ?? link;
}

/// Where a game's favourite and ignore buttons were pressed.
enum GameSurface { detail, list }

/// The feature events the app sends, named in one place so the code and the
/// dashboards that query it agree on spelling. Properties carry choices
/// (mode, slot, sort field), never user content: see [Analytics].
///
/// Opening a page is not here: the screen view already records it.
extension AppEvents on Analytics {
  void modeSwitched(AppMode to) => track('mode_switched', {'to': to.wireName});

  void guidedStepViewed(GuidedStep step) =>
      track('guided_step_viewed', {'step': step.name});

  /// [type] is the source's kind (`collection`, `geeklist`, `hot`), never the
  /// username or list id.
  void sourceAdded(String type) => track('source_added', {'type': type});

  void randomRolled(EntryPoint from) =>
      track('random_rolled', {'from': from.wireName});

  void quickPickOpened(EntryPoint from) =>
      track('quick_pick_opened', {'from': from.wireName});

  void sortChanged(String field, {required bool ascending}) => track(
    'sort_changed',
    {'field': field, 'direction': ascending ? 'asc' : 'desc'},
  );

  void searchShared(ShareVia via) =>
      track('search_shared', {'via': via.wireName});

  void gameShared(ShareVia via) => track('game_shared', {'via': via.wireName});

  void gameNightShared(ShareVia via) =>
      track('game_night_shared', {'via': via.wireName});

  /// The person asked for a new lineup. Automatic re-plans (a filter change,
  /// lists loading) aren't counted.
  void gameNightRegenerated() => track('game_night_regenerated');

  void gameNightSlotPinned(String slot, {required bool pinned}) =>
      track('game_night_slot_pinned', {'slot': slot, 'pinned': pinned});

  void favouriteToggled({required bool on, required GameSurface from}) =>
      track('favourite_toggled', {'on': on, 'from': from.name});

  void ignoreToggled({required bool on, required GameSurface from}) =>
      track('ignore_toggled', {'on': on, 'from': from.name});

  void playLogged() => track('play_logged');

  /// Never which cafe: that is roughly where the person is.
  void cafeOpened(CafeEntry via) => track('cafe_opened', {'via': via.wireName});

  /// The person asked for the cafes nearest them.
  void cafeLocationUsed() => track('cafe_location_used');
}
