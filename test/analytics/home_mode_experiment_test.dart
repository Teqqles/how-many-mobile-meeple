@Tags(['unit'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/home_mode_experiment.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/storage/stored_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';

void main() {
  final home = Uri.parse('https://howmanymeeple.com/');
  late FakeAnalytics analytics;
  late StoredPreferences store;

  Future<void> givenStore([Map<String, Object> values = const {}]) async {
    SharedPreferences.setMockInitialValues(values);
    store = StoredPreferences(await SharedPreferences.getInstance());
  }

  HomeModeExperiment experiment({Duration? timeout}) => HomeModeExperiment(
    analytics: analytics,
    store: store,
    timeout: timeout ?? HomeModeExperiment.defaultTimeout,
  );

  Future<bool?> storedAdvancedMode() async {
    final name = Settings.preferAdvancedMode.name;
    if (!store.hasSetting(name)) return null;
    final settings = await store.loadSettings(Settings.defaultSettings());
    return settings.setting(name).getBool();
  }

  setUp(() async {
    analytics = FakeAnalytics();
    await givenStore();
  });

  group('a first-time visitor landing on the home page', () {
    test('in the advanced arm starts in advanced mode', () async {
      analytics.onVariant = (_) async => HomeModeExperiment.advancedVariant;

      final variant = await experiment().enrol(home);

      expect(variant, 'advanced');
      expect(analytics.variantRequests, [HomeModeExperiment.flag]);
      expect(await storedAdvancedMode(), isTrue);
    });

    test('in the control arm keeps the guided flow, remembered', () async {
      analytics.onVariant = (_) async => 'control';

      expect(await experiment().enrol(home), 'control');
      expect(await storedAdvancedMode(), isFalse);
    });

    test(
      'with no variant (opted out, blocked, no flag) is not enrolled',
      () async {
        expect(await experiment().enrol(home), isNull);
        expect(await storedAdvancedMode(), isNull);
      },
    );

    test('whose flag request fails is not enrolled', () async {
      analytics.onVariant = (_) => Future.error(StateError('offline'));

      expect(await experiment().enrol(home), isNull);
      expect(await storedAdvancedMode(), isNull);
    });

    test('is not held up past the timeout by a stalled request', () async {
      final never = Completer<String?>();
      analytics.onVariant = (_) => never.future;

      final variant = await experiment(
        timeout: const Duration(milliseconds: 10),
      ).enrol(home);

      expect(variant, isNull);
      expect(await storedAdvancedMode(), isNull);
    });
  });

  test('a returning visitor is never asked, so keeps their mode', () async {
    await givenStore({
      Settings.preferAdvancedMode.name:
          '{"name":"preferAdvancedMode","value":false,"enabled":true}',
    });
    analytics.onVariant = (_) async => HomeModeExperiment.advancedVariant;

    expect(await experiment().enrol(home), isNull);
    expect(analytics.variantRequests, isEmpty);
    expect(await storedAdvancedMode(), isFalse);
  });

  for (final landing in [
    'https://howmanymeeple.com/list/teqqles',
    'https://howmanymeeple.com/gameNight',
    'https://howmanymeeple.com/game/Azul/230802',
    'https://howmanymeeple.com/?players=4',
    'https://howmanymeeple.com/#/list',
  ]) {
    test('a visitor arriving by link ($landing) is not enrolled', () async {
      analytics.onVariant = (_) async => HomeModeExperiment.advancedVariant;

      expect(await experiment().enrol(Uri.parse(landing)), isNull);
      expect(analytics.variantRequests, isEmpty);
      expect(await storedAdvancedMode(), isNull);
    });
  }
}
