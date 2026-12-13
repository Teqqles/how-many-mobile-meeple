@Tags(['unit'])
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/model/games.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_api_client.dart';
import '../helpers/sync_mock_client.dart';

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

  group('AppModel plays integration', () {
    test('getPlayCount returns 0 when plays not loaded', () {
      final model = AppModel();
      expect(model.getPlayCount(123), 0);
    });

    test('isUnplayed returns true when plays not loaded', () {
      final model = AppModel();
      expect(model.isUnplayed(123), isTrue);
    });

    test(
      "a switch of player mid-load keeps only the new player's plays",
      () async {
        final firstPlays = Completer<http.Response>();
        HttpRetryClient.setTestClient(
          MockClient((request) {
            if (request.url.path == '/plays/first') return firstPlays.future;
            if (request.url.path == '/plays/second') {
              return Future.value(
                http.Response(
                  jsonEncode({
                    'plays': [
                      {'game_id': 2, 'game_name': 'Catan', 'total_plays': 3},
                    ],
                    'meta': {'complete': true},
                  }),
                  200,
                ),
              );
            }
            return Future.value(http.Response('[]', 200));
          }),
        );

        final model = AppModel();
        model.primaryPlayer = 'first';
        final firstLoad = model.loadPlays();
        model.primaryPlayer = 'second';
        await model.loadPlays();
        firstPlays.complete(
          http.Response(
            jsonEncode({
              'plays': [
                {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
              ],
              'meta': {'complete': true},
            }),
            200,
          ),
        );
        await firstLoad;

        expect(model.getPlayCount(2), 3);
        expect(model.getPlayCount(1), 0);
        expect(model.playsLoaded, isTrue);
      },
    );

    test("swapping collections drops the last player's plays", () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );
      final model = AppModel();
      await model.addItem(Item('first'));
      await model.loadPlays();
      expect(model.getPlayCount(1), 5);

      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 2, 'game_name': 'Catan', 'total_plays': 3},
          ],
        ),
      );
      await model.deleteItem(Item('first'));
      await model.addItem(Item('second'));

      expect(model.primaryPlayer, 'second');
      expect(model.getPlayCount(1), 0, reason: 'cleared at once');
      await pumpEventQueue();
      expect(model.playsLoaded, isTrue, reason: 'loading began on the swap');
      expect(model.getPlayCount(2), 3);
      expect(model.getPlayCount(1), 0);
    });

    test('loadPlays fetches and stores play data', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
            {'game_id': 2, 'game_name': 'Catan', 'total_plays': 0},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.getPlayCount(1), 5);
      expect(model.getPlayCount(2), 0);
    });

    test(
      'loadPlays keeps owned expansions apart from the collection',
      () async {
        http.BaseRequest? collectionRequest;
        HttpRetryClient.setTestClient(
          mockApiClient(
            collection: [
              {'id': 68448, 'name': '7 Wonders', 'expansion': false},
              {
                'id': 111661,
                'name': '7 Wonders: Cities',
                'expansion': true,
                'expands': [68448],
              },
              {
                'id': 92539,
                'name': '7 Wonders: Leaders',
                'expansion': true,
                'expands': [68448],
              },
              {'id': 822, 'name': 'Carcassonne'},
            ],
            onRequest: (request) {
              if (request.url.path.startsWith('/collection/')) {
                collectionRequest = request;
              }
            },
          ),
        );

        final model = AppModel();
        await model.addItem(Item('testuser'));
        await model.loadPlays();

        expect(model.collectionGameIds, {68448, 822});
        expect(model.ownedExpansionIds, {111661, 92539});
        expect(model.ownedExpansionsFor(68448).map((e) => e.name), [
          '7 Wonders: Cities',
          '7 Wonders: Leaders',
        ]);
        expect(model.ownedExpansionsFor(822), isEmpty);
        expect(
          collectionRequest!.headers[Settings.filterIncludesExpansions.header],
          'true',
        );
        expect(
          collectionRequest!.headers[Settings.fieldsToReturnFromApi.header]!
              .split(','),
          containsAll(['expansion', 'expands']),
        );
      },
    );

    group('expansion seats top-up', () {
      Map<String, dynamic> json(
        int id,
        String name,
        int min,
        int max, {
        bool expansion = false,
        List<int> expands = const [],
      }) => {
        'id': id,
        'name': name,
        'minplayers': min,
        'maxplayers': max,
        'maxplaytime': 60,
        'image': '',
        'stats': {'average': 7.0, 'averageweight': 2.0},
        'expansion': expansion,
        'expands': expands,
      };

      /// A model for testuser with a 6-player filter and a fresh cache holding
      /// only Party, serving Catan (2-4) and its owned 5-6 extension.
      Future<AppModel> modelWithCachedParty() async {
        HttpRetryClient.setTestClient(
          SyncMockClient((request) {
            if (request.url.path.startsWith('/plays/')) {
              return http.Response(
                '{"plays": [], "meta": {"complete": true}}',
                200,
              );
            }
            if (!request.url.path.startsWith('/collection/')) {
              return http.Response('Not found', 404);
            }
            final ownCollection =
                request.headers[Settings.filterIncludesExpansions.header] ==
                'true';
            return http.Response(
              jsonEncode([
                json(1, 'Party', 4, 8),
                json(2, 'Catan', 2, 4),
                if (ownCollection)
                  json(20, 'Catan: 5-6', 5, 6, expansion: true, expands: [2]),
              ]),
              200,
            );
          }),
        );
        final model = AppModel();
        await model.addItem(Item('testuser'));
        model.settings.updateSetting(
          model.settings.setting(Settings.filterNumberOfPlayers.name).clone()
            ..value = 6
            ..enabled = true,
        );
        model.replaceCache(
          Games.fromJson([json(1, 'Party', 4, 8)]),
          model.buildRequest(),
        );
        return model;
      }

      test('adds games owned expansions seat to the cached pool', () async {
        final model = await modelWithCachedParty();
        final cache = model.bggCache;

        await model.loadPlays();
        await pumpEventQueue();

        expect(identical(model.bggCache, cache), isTrue);
        expect(
          model.bggCache.games.games.map((g) => g.name),
          unorderedEquals(['Party', 'Catan']),
        );
        expect(model.bggCache.isStale(), isFalse);
      });

      test('leaves the pool alone without a player filter', () async {
        final model = await modelWithCachedParty();
        model.settings.updateSetting(
          model.settings.setting(Settings.filterNumberOfPlayers.name).clone()
            ..enabled = false,
        );
        model.replaceCache(
          Games.fromJson([json(1, 'Party', 4, 8)]),
          model.buildRequest(),
        );

        await model.loadPlays();
        await pumpEventQueue();

        expect(model.bggCache.games.games.map((g) => g.name), ['Party']);
      });
    });

    test('getPlayCount returns correct count after loading', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 42, 'game_name': 'Azul', 'total_plays': 7},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.getPlayCount(42), 7);
    });

    test('getPlayCount returns 0 for games not in plays data', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.getPlayCount(999), 0);
    });

    test('isUnplayed returns true for games with 0 plays', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
            {'game_id': 2, 'game_name': 'Catan', 'total_plays': 0},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.isUnplayed(2), isTrue);
    });

    test('isUnplayed returns true for games not in plays data', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.isUnplayed(999), isTrue);
    });

    test('isUnplayed returns false for games with plays', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.isUnplayed(1), isFalse);
    });

    test('loadPlays does nothing when no primary player set', () async {
      int callCount = 0;
      HttpRetryClient.setTestClient(
        mockApiClient(onRequest: (_) => callCount++),
      );

      final model = AppModel();
      await model.addItem(Item('trending', itemType: ItemType.hotList));
      await model.loadPlays();

      expect(callCount, 0);
    });

    test('loadPlays uses primary player username', () async {
      final capturedPaths = <String>[];
      HttpRetryClient.setTestClient(
        mockApiClient(onRequest: (r) => capturedPaths.add(r.url.path)),
      );

      final model = AppModel();
      await model.addItem(Item('teqqles'));
      await model.loadPlays();

      expect(capturedPaths, contains('/plays/teqqles'));
      expect(capturedPaths, contains('/collection/teqqles'));
    });

    test('isInCollection returns true for games in collection', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          collection: [
            {
              'id': 1,
              'name': 'Wingspan',
              'minplayers': 1,
              'maxplayers': 5,
              'maxplaytime': 70,
              'image': null,
              'thumbnail': null,
              'stats': {'average': 8.0, 'averageweight': 2.5},
            },
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.isInCollection(1), isTrue);
      expect(model.isInCollection(999), isFalse);
    });

    test('uses the part of a collection loaded so far', () async {
      final asked = <String, String>{};
      HttpRetryClient.setTestClient(
        SyncMockClient((request) {
          if (!request.url.path.contains('/collection/')) {
            return http.Response(
              '{"plays": [], "meta": {"complete": true}}',
              200,
            );
          }
          asked.addAll(request.headers);
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'Wingspan',
                'minplayers': 1,
                'maxplayers': 5,
                'maxplaytime': 70,
                'stats': {'average': 8.0, 'averageweight': 2.5},
              },
            ]),
            200,
            headers: {'bgg-complete': 'false', 'bgg-progress': '1/2'},
          );
        }),
      );

      final model = AppModel();
      model.primaryPlayer = 'testuser';
      await model.loadPlays();

      expect(model.playsLoaded, isTrue);
      expect(model.isInCollection(1), isTrue);
      expect(asked[PartialLoads.acceptHeader], 'true');
      model.dispose();
    });

    test('playsLoaded is false initially', () {
      final model = AppModel();
      expect(model.playsLoaded, isFalse);
    });

    test('playsLoaded is true after successful load', () async {
      HttpRetryClient.setTestClient(mockApiClient());

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.playsLoaded, isTrue);
    });

    test('notifies listeners when plays load completes', () async {
      HttpRetryClient.setTestClient(mockApiClient());

      final model = AppModel();
      await model.addItem(Item('testuser'));

      int notifyCount = 0;
      model.addListener(() => notifyCount++);

      await model.loadPlays();

      expect(notifyCount, greaterThan(0));
    });

    test(
      'loadStoredData triggers loadPlays when primary player exists',
      () async {
        final capturedPaths = <String>[];
        HttpRetryClient.setTestClient(
          mockApiClient(onRequest: (r) => capturedPaths.add(r.url.path)),
        );

        SharedPreferences.setMockInitialValues({
          'primary_player': 'storeduser',
          'bgg-item-0':
              '{"name":"storeduser","item_type":{"name":"collection"}}',
        });

        final model = AppModel();
        await model.loadStoredData();
        await Future.delayed(Duration.zero);

        expect(capturedPaths, contains('/plays/storeduser'));
        expect(capturedPaths, contains('/collection/storeduser'));
      },
    );

    test('primaryPlayer setter triggers loadPlays', () async {
      final capturedPaths = <String>[];
      HttpRetryClient.setTestClient(
        mockApiClient(onRequest: (r) => capturedPaths.add(r.url.path)),
      );

      final model = AppModel();
      await model.addItem(Item('user1'));
      await model.addItem(Item('user2'));
      capturedPaths.clear();

      model.primaryPlayer = 'user2';
      await Future.delayed(Duration.zero);

      expect(capturedPaths, contains('/plays/user2'));
      expect(capturedPaths, contains('/collection/user2'));
    });

    test(
      'local plays count toward getPlayCount without a BGG player',
      () async {
        final playLog = await PlayLogService.instance();
        final model = AppModel();
        model.attachPlayLog(playLog);

        playLog.logPlay(
          PlayLogEntry(
            id: 'a',
            gameId: 55,
            name: 'Azul',
            playedAt: DateTime(2026, 1, 1),
          ),
        );

        expect(model.getPlayCount(55), 1);
        expect(model.isUnplayed(55), isFalse);
      },
    );

    test('attachPlayLog is a no-op after dispose', () async {
      final playLog = await PlayLogService.instance();
      final model = AppModel();
      model.dispose();

      // Must not throw "used after being disposed".
      model.attachPlayLog(playLog);
    });

    test('disposed model ignores later play-log changes', () async {
      final playLog = await PlayLogService.instance();
      final model = AppModel();
      model.attachPlayLog(playLog);
      model.dispose();

      // The still-live play log notifying must not touch the disposed model.
      playLog.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Azul',
          playedAt: DateTime(2026, 1, 1),
        ),
      );
    });

    test('local plays are added on top of BGG plays', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final playLog = await PlayLogService.instance();
      final model = AppModel();
      model.attachPlayLog(playLog);
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      playLog.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Wingspan',
          playedAt: DateTime(2026, 1, 1),
        ),
      );

      expect(model.getPlayCount(1), 6);
    });

    test('attachPlayLog change notifies listeners', () async {
      final playLog = await PlayLogService.instance();
      final model = AppModel();
      model.attachPlayLog(playLog);

      int notifyCount = 0;
      model.addListener(() => notifyCount++);

      playLog.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime(2026, 1, 1),
        ),
      );

      expect(notifyCount, greaterThan(0));
    });

    test('bggPlays flattens individual plays across games', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 1,
              'game_name': 'Wingspan',
              'total_plays': 2,
              'plays': [
                {'play_id': 10, 'date': '2026-01-01', 'players': []},
                {'play_id': 11, 'date': '2026-02-01', 'players': []},
              ],
            },
            {
              'game_id': 2,
              'game_name': 'Catan',
              'total_plays': 1,
              'plays': [
                {'play_id': 20, 'date': '2026-03-01', 'players': []},
              ],
            },
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.bggPlays.length, 3);
      expect(
        model.bggPlays.map((r) => r.play.playId),
        containsAll([10, 11, 20]),
      );
      expect(
        model.bggPlays.firstWhere((r) => r.play.playId == 20).gameName,
        'Catan',
      );
    });

    test(
      'primaryPlayerName resolves the real name from a matching play',
      () async {
        HttpRetryClient.setTestClient(
          mockApiClient(
            plays: [
              {
                'game_id': 1,
                'game_name': 'Wingspan',
                'total_plays': 1,
                'plays': [
                  {
                    'play_id': 10,
                    'date': '2026-01-01',
                    'players': [
                      {
                        'username': 'Teqqles',
                        'name': 'David Long',
                        'win': false,
                      },
                      {'username': '', 'name': 'Thomas', 'win': true},
                    ],
                  },
                ],
              },
            ],
          ),
        );

        final model = AppModel();
        await model.addItem(Item('Teqqles'));
        await model.loadPlays();

        expect(model.primaryPlayerName, 'David Long');
      },
    );

    test('primaryPlayerName matches the username case-insensitively', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 1,
              'game_name': 'Wingspan',
              'total_plays': 1,
              'plays': [
                {
                  'play_id': 10,
                  'date': '2026-01-01',
                  'players': [
                    {'username': 'Teqqles', 'name': 'David Long', 'win': false},
                  ],
                },
              ],
            },
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('teqqles'));
      await model.loadPlays();

      expect(model.primaryPlayerName, 'David Long');
    });

    test(
      'primaryPlayerName falls back to the username with no matching play',
      () async {
        HttpRetryClient.setTestClient(
          mockApiClient(
            plays: [
              {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
            ],
          ),
        );

        final model = AppModel();
        await model.addItem(Item('teqqles'));
        await model.loadPlays();

        expect(model.primaryPlayerName, 'teqqles');
      },
    );

    test('primaryPlayerName is null when no primary player is set', () {
      final model = AppModel();
      expect(model.primaryPlayerName, isNull);
    });

    test('allPlays merges BGG plays with plays logged here', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 1,
              'game_name': 'Wingspan',
              'total_plays': 1,
              'plays': [
                {'play_id': 10, 'date': '2026-01-01', 'players': []},
              ],
            },
          ],
          collection: [
            {'id': 1, 'name': 'Wingspan', 'thumbnail': 'wing.jpg'},
          ],
        ),
      );
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();
      final playLog = await PlayLogService.instance();
      playLog.logPlay(
        PlayLogEntry(
          id: 'local',
          gameId: 2,
          name: 'Catan',
          playedAt: DateTime(2026, 2, 3),
        ),
      );
      model.attachPlayLog(playLog);

      expect(
        model.allPlays.map((p) => (p.gameId, p.name, p.thumbnail, p.date)),
        unorderedEquals([
          (1, 'Wingspan', 'wing.jpg', DateTime(2026, 1, 1)),
          (2, 'Catan', null, DateTime(2026, 2, 3)),
        ]),
      );
    });

    test('a logged play that is also on BGG counts once', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 1,
              'game_name': 'Catan',
              'total_plays': 2,
              'plays': [
                {'play_id': 10, 'date': '2026-05-01', 'players': []},
                {'play_id': 11, 'date': '2026-04-01', 'players': []},
              ],
            },
          ],
        ),
      );
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime(2026, 5, 1, 20),
          minutes: 45,
        ),
      );
      final model = AppModel()..attachPlayLog(service);
      expect(model.getPlayCount(1), 1);
      model.primaryPlayer = 'testuser';
      await model.loadPlays();

      expect(model.getPlayCount(1), 2);
      expect(model.allPlays.map((play) => play.minutes), [0, 45]);
      expect(model.bggPlays, hasLength(2), reason: 'export stays complete');

      service.remove('a');
      expect(model.getPlayCount(1), 2, reason: 'still on BGG');
      expect(model.allPlays, hasLength(2));
    });

    test('allPlays carries the length of a logged play', () async {
      final playLog = await PlayLogService.instance();
      final model = AppModel()..attachPlayLog(playLog);
      playLog.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 2,
          name: 'Catan',
          playedAt: DateTime(2026),
          minutes: 90,
        ),
      );

      expect(model.allPlays.single.minutes, 90);
    });

    test('regularPlayerNames ranks BGG and logged plays together, with the '
        'primary player last', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 1,
              'game_name': 'Wingspan',
              'total_plays': 1,
              'plays': [
                {
                  'play_id': 10,
                  'date': '2026-01-01',
                  'players': [
                    {'name': 'Tess', 'username': 'testuser'},
                    {'name': 'Simon', 'username': ''},
                    {'name': 'Steve', 'username': ''},
                  ],
                },
              ],
            },
          ],
        ),
      );
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();
      final playLog = await PlayLogService.instance();
      model.attachPlayLog(playLog);
      expect(model.regularPlayerNames, ['Simon', 'Steve', 'Tess']);

      playLog.logPlay(
        PlayLogEntry(
          id: 'local',
          gameId: 2,
          name: 'Catan',
          playedAt: DateTime(2026, 2, 3),
          players: [
            PlayerResult(name: 'Tess'),
            PlayerResult(name: 'steve'),
          ],
        ),
      );

      expect(model.regularPlayerNames.first.toLowerCase(), 'steve');
      expect(model.regularPlayerNames, hasLength(3));
      expect(model.regularPlayerNames.last, 'Tess');
    });

    test('bggPlays is empty for aggregated-only data', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.bggPlays, isEmpty);
    });

    group('thumbnails for played games outside the collection', () {
      final plays = [
        {
          'game_id': 1,
          'game_name': 'Wingspan',
          'total_plays': 1,
          'plays': [
            {'play_id': 10, 'date': '2026-01-01', 'players': []},
          ],
        },
        {
          'game_id': 2,
          'game_name': 'Catan',
          'total_plays': 1,
          'plays': [
            {'play_id': 20, 'date': '2026-02-01', 'players': []},
          ],
        },
      ];
      final collection = [
        {'id': 1, 'name': 'Wingspan', 'thumbnail': 'owned.jpg'},
      ];

      /// A model with [plays] and [collection] loaded, whose lookups find
      /// `looked-up-<id>.jpg` and record the ids they were asked for.
      Future<(AppModel, List<int>)> loadedModel() async {
        HttpRetryClient.setTestClient(
          mockApiClient(plays: plays, collection: collection),
        );
        final lookedUp = <int>[];
        final model = AppModel(
          lookUpThumbnail: (gameId) async {
            lookedUp.add(gameId);
            return 'looked-up-$gameId.jpg';
          },
        );
        await model.addItem(Item('testuser'));
        await model.loadPlays();
        await pumpEventQueue();
        return (model, lookedUp);
      }

      test('looks nothing up until a thumbnail is asked for', () async {
        final (model, lookedUp) = await loadedModel();

        expect(lookedUp, isEmpty);
        expect(model.thumbnailFor(2), isNull);
      });

      test('thumbnailFor falls back to a looked-up thumbnail', () async {
        final (model, lookedUp) = await loadedModel();
        model.thumbnailLookups.request(2);
        await pumpEventQueue();

        expect(lookedUp, [2]);
        expect(model.thumbnailFor(1), 'owned.jpg');
        expect(model.thumbnailFor(2), 'looked-up-2.jpg');
      });
    });

    test('primaryPlayer setter resets plays state', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {'game_id': 1, 'game_name': 'Wingspan', 'total_plays': 5},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('user1'));
      await model.addItem(Item('user2'));
      await model.loadPlays();
      expect(model.playsLoaded, isTrue);
      expect(model.getPlayCount(1), 5);

      HttpRetryClient.setTestClient(mockApiClient());
      model.primaryPlayer = 'user2';

      expect(model.playsLoaded, isFalse);
      expect(model.getPlayCount(1), 0);

      await model.loadPlays();
    });
  });
}
