@Tags(['unit'])
library;

import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/play_features.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

GamePlay _play(DateTime? date) =>
    GamePlay(gameId: 1, name: 'Catan', thumbnail: null, date: date);

PlayData _played(DateTime date) => PlayData(
  gameId: 1,
  gameName: 'Catan',
  totalPlays: 1,
  plays: [BggPlay(playId: 1, date: date)],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaysService.clearCache();
    PlayLogService.resetForTesting();
    HttpRetryClient.setDelayFunction((_) => Future.value());
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    PlaysService.clearCache();
    PlayLogService.resetForTesting();
  });

  group('PlayFeatures.hasRecentPlays', () {
    final now = DateTime(2027, 1, 10);

    test('counts a play within the last 12 months', () {
      expect(
        PlayFeatures.hasRecentPlays([_play(DateTime(2026, 1, 11))], now),
        isTrue,
      );
    });

    test('ignores older and undated plays', () {
      expect(
        PlayFeatures.hasRecentPlays([
          _play(DateTime(2026, 1, 9)),
          _play(null),
        ], now),
        isFalse,
      );
    });

    test('has nothing recent without plays', () {
      expect(PlayFeatures.hasRecentPlays(const [], now), isFalse);
    });
  });

  group('AppModel.showPlayFeatures', () {
    final recent = DateTime.now().subtract(const Duration(days: 30));
    final old = DateTime.now().subtract(const Duration(days: 400));

    test('stays hidden until plays have loaded', () {
      expect(AppModel().showPlayFeatures, isFalse);
    });

    test('shows with a play in the last 12 months', () {
      final model = AppModel()
        ..setPlaysForTest(
          playsData: {1: _played(recent)},
          collectionGameIds: {},
        );
      expect(model.showPlayFeatures, isTrue);
    });

    test('hides when nothing was played in the last 12 months', () {
      final model = AppModel()
        ..setPlaysForTest(playsData: {1: _played(old)}, collectionGameIds: {});
      expect(model.showPlayFeatures, isFalse);
    });

    test('hides when play tracking is off', () async {
      final model = AppModel()
        ..setPlaysForTest(
          playsData: {1: _played(recent)},
          collectionGameIds: {},
        );
      await model.setTrackPlays(false);

      expect(model.trackPlays, isFalse);
      expect(model.showPlayFeatures, isFalse);
    });

    test('applies the unplayed-only filter only while shown', () {
      final model = AppModel();
      final setting = model.settings.setting(
        Settings.filterShelfOfShameOnly.name,
      )..value = true;
      setting.enabled = true;
      model.settings.updateSetting(setting);
      expect(model.unplayedOnly, isFalse);

      model.setPlaysForTest(
        playsData: {1: _played(recent)},
        collectionGameIds: {},
      );
      expect(model.unplayedOnly, isTrue);
    });
  });

  group('AppModel plays loading', () {
    http.Response playsResponse() => http.Response(
      jsonEncode({
        'plays': [
          {'game_id': 1, 'game_name': 'Catan', 'total_plays': 2},
        ],
        'meta': {'complete': true},
      }),
      200,
    );

    test('fetches no plays while tracking is off', () async {
      var playsCalls = 0;
      HttpRetryClient.setTestClient(
        SyncMockClient((request) {
          if (request.url.path.startsWith('/plays/')) {
            playsCalls++;
            return playsResponse();
          }
          return http.Response('[]', 200);
        }),
      );
      final model = AppModel();
      await model.setTrackPlays(false);
      model.primaryPlayer = 'alice';
      await model.loadPlays();

      expect(playsCalls, 0);
      expect(model.playsLoaded, isTrue);
      expect(model.getPlayCount(1), 0);

      await model.setTrackPlays(true);
      await model.loadPlays();

      expect(playsCalls, 1);
      expect(model.getPlayCount(1), 2);
    });

    test('tries again after a failed load', () {
      fakeAsync((async) {
        var fail = true;
        HttpRetryClient.setTestClient(
          SyncMockClient((request) {
            if (request.url.path.startsWith('/plays/')) {
              return fail ? http.Response('oops', 500) : playsResponse();
            }
            return http.Response('[]', 200);
          }),
        );
        final model = AppModel()..primaryPlayer = 'alice';
        async.flushMicrotasks();
        expect(model.playsLoaded, isFalse);

        fail = false;
        async.elapse(AppModel.playsRetryAfterFailure);
        async.flushMicrotasks();

        expect(model.playsLoaded, isTrue);
        expect(model.getPlayCount(1), 2);
      });
    });
  });
}
