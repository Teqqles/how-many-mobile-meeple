@Tags(['unit'])
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/places.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = (latitude: 53.8, longitude: -1.55, accuracy: 20.0);
const _elsewhere = (latitude: 51.5, longitude: -0.12, accuracy: 20.0);
const _addPlay = 'https://app.bgstatsapp.com/addPlay.html';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> opened;
  late Position position;
  late DateTime now;
  late int located;

  BgStatsLogging logging({bool allowed = true}) => BgStatsLogging(
    openLink: (link) => opened.add('$link'),
    locator: () async {
      located++;
      return position;
    },
    mayLocate: () async => allowed,
    now: () => now,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    position = _home;
    now = DateTime(2026, 1, 1, 19);
    located = 0;
    await Places.remember('Home & Away', _home);
  });

  test('is off until chosen, then stays chosen', () async {
    final first = logging();
    await first.start();
    expect(first.enabled, isFalse);
    expect(located, 0, reason: 'nobody needs the location yet');
    await first.setEnabled(true);
    expect(first.enabled, isTrue);

    final second = logging();
    await second.start();
    expect(second.enabled, isTrue);
  });

  test('is off on a computer, whatever was chosen', () async {
    final service = logging();
    await service.setEnabled(true);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(service.enabled, isFalse);
  });

  test('opens a new play with the game and place it knows', () async {
    SharedPreferences.setMockInitialValues({BgStatsLogging.storageKey: true});
    await Places.remember('Home & Away', _home);
    final service = logging();
    await service.start();
    service
      ..logPlay(gameId: 36218)
      ..logPlay();

    expect(opened, [
      '$_addPlay?gameId=36218&location=Home%20%26%20Away',
      '$_addPlay?location=Home%20%26%20Away',
    ]);
  });

  test('never asks for the location', () async {
    final service = logging(allowed: false);
    await service.setEnabled(true);
    await service.findPlace();
    service
      ..logPlay(gameId: 36218)
      ..logPlay();

    expect(located, 0);
    expect(opened, ['$_addPlay?gameId=36218', _addPlay]);
  });

  test('looks again once the place found may be out of date', () async {
    SharedPreferences.setMockInitialValues({BgStatsLogging.storageKey: true});
    await Places.remember('Home', _home);
    final service = logging();
    await service.start();
    position = _elsewhere;

    now = now.add(const Duration(minutes: 5));
    await service.findPlace();
    service.logPlay();
    now = now.add(const Duration(minutes: 5));
    await service.findPlace();
    service.logPlay();

    expect(opened, ['$_addPlay?location=Home', _addPlay]);
    expect(located, 2);
  });
}
