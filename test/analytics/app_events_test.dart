import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';

import '../helpers/fake_analytics.dart';

void main() {
  late FakeAnalytics analytics;

  setUp(() => analytics = FakeAnalytics());

  // Records compare maps by identity, so compare as lists, which match deeply.
  List<List<Object>> sent() => [
    for (final (name, properties) in analytics.events) [name, properties],
  ];

  List<Object> only() {
    expect(analytics.events, hasLength(1));
    return sent().single;
  }

  test('modeSwitched sends the snake_case mode', () {
    analytics.modeSwitched(AppMode.gameNight);
    expect(only(), [
      'mode_switched',
      {'to': 'game_night'},
    ]);
  });

  test('every mode has a distinct snake_case wire name', () {
    final names = AppMode.values.map((m) => m.wireName).toSet();
    expect(names, {'guided', 'advanced', 'one_game', 'game_night', 'cafes'});
  });

  test('guidedStepViewed sends the step name', () {
    analytics.guidedStepViewed(GuidedStep.players);
    expect(only(), [
      'guided_step_viewed',
      {'step': 'players'},
    ]);
  });

  test('GuidedStep.at maps flow indices and rejects out of range', () {
    expect(GuidedStep.at(0), GuidedStep.source);
    expect(GuidedStep.at(4), GuidedStep.done);
    expect(GuidedStep.at(-1), isNull);
    expect(GuidedStep.at(5), isNull);
  });

  test('sourceAdded sends the source type only', () {
    analytics.sourceAdded('geeklist');
    expect(only(), [
      'source_added',
      {'type': 'geeklist'},
    ]);
  });

  test('randomRolled and quickPickOpened send the entry point', () {
    analytics.randomRolled(EntryPoint.quickPick);
    analytics.quickPickOpened(EntryPoint.drawer);
    expect(sent(), [
      [
        'random_rolled',
        {'from': 'quick_pick'},
      ],
      [
        'quick_pick_opened',
        {'from': 'drawer'},
      ],
    ]);
  });

  test('sortChanged sends field and direction', () {
    analytics.sortChanged('maxPlaytime', ascending: false);
    expect(only(), [
      'sort_changed',
      {'field': 'maxPlaytime', 'direction': 'desc'},
    ]);
  });

  test('share events send how the link left the app', () {
    analytics.searchShared(ShareVia.shareSheet);
    analytics.gameShared(ShareVia.copyLink);
    analytics.gameNightShared(ShareVia.clipboard);
    expect(sent(), [
      [
        'search_shared',
        {'via': 'share_sheet'},
      ],
      [
        'game_shared',
        {'via': 'copy_link'},
      ],
      [
        'game_night_shared',
        {'via': 'clipboard'},
      ],
    ]);
  });

  test('game night events', () {
    analytics.gameNightRegenerated();
    analytics.gameNightSlotPinned('main', pinned: true);
    analytics.gameNightSlotPinned('filler', pinned: false);
    expect(sent(), [
      ['game_night_regenerated', <String, Object>{}],
      [
        'game_night_slot_pinned',
        {'slot': 'main', 'pinned': true},
      ],
      [
        'game_night_slot_pinned',
        {'slot': 'filler', 'pinned': false},
      ],
    ]);
  });

  test('list toggles send the new state and where it happened', () {
    analytics.favouriteToggled(on: true, from: GameSurface.detail);
    analytics.ignoreToggled(on: false, from: GameSurface.list);
    expect(sent(), [
      [
        'favourite_toggled',
        {'on': true, 'from': 'detail'},
      ],
      [
        'ignore_toggled',
        {'on': false, 'from': 'list'},
      ],
    ]);
  });

  test('playLogged sends no properties', () {
    analytics.playLogged();
    expect(only(), ['play_logged', <String, Object>{}]);
  });

  test('cafe events never say which cafe', () {
    analytics.cafeOpened(CafeEntry.remembered);
    analytics.cafeLocationUsed();
    expect(sent(), [
      [
        'cafe_opened',
        {'via': 'remembered'},
      ],
      ['cafe_location_used', <String, Object>{}],
    ]);
  });

  test('a cafe opened with no known entry came by a link', () {
    for (final entry in CafeEntry.values) {
      expect(CafeEntry.fromWireName(entry.wireName), entry);
    }
    expect(CafeEntry.fromWireName(null), CafeEntry.link);
    expect(CafeEntry.fromWireName('other'), CafeEntry.link);
  });
}
