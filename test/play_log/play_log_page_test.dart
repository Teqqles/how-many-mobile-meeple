@Tags(['widget'])
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/components/game_thumbnail.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats.dart';
import 'package:how_many_mobile_meeple/play_log/bgg_play_sheet.dart';
import 'package:how_many_mobile_meeple/play_log/link_opener.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_file.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_page.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/play_log/share_play_dialog.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/mock_api_client.dart';

/// One undated-player BGG play of Gloomhaven (id 55), as the API sends it.
const _gloomhavenPlay = {
  'game_id': 55,
  'game_name': 'Gloomhaven',
  'total_plays': 1,
  'plays': [
    {'play_id': 900, 'date': '2026-05-01', 'players': []},
  ],
};

Widget _buildTestApp(
  AppModel model, {
  PlayLogFiles? files,
  LinkOpener openLink = openOutsideApp,
}) {
  return ChangeNotifierProvider<AppModel>.value(
    value: model,
    child: MaterialApp(
      home: PlayLogPage(files: files, openLink: openLink),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlayLogService.resetForTesting();
    PlaysService.clearCache();
    HttpRetryClient.setDelayFunction((_) => Future.value());
  });

  tearDown(() {
    PlayLogService.resetForTesting();
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    PlaysService.clearCache();
  });

  group('PlayLogPage', () {
    testWidgets('shows empty state when no plays logged', (tester) async {
      await tester.pumpWidget(_buildTestApp(AppModel()));
      await tester.pumpAndSettle();

      expect(find.text('No plays logged yet'), findsOneWidget);
    });

    testWidgets('loads saved data when opened directly', (tester) async {
      final model = AppModel();
      expect(model.hasLoadedPersistedData, isFalse);
      await tester.pumpWidget(_buildTestApp(model));
      await tester.pumpAndSettle();

      expect(model.hasLoadedPersistedData, isTrue);
    });

    testWidgets('logs a play from the empty history', (tester) async {
      await tester.pumpWidget(_buildTestApp(AppModel()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Log a Play'));
      await tester.pumpAndSettle();

      expect(find.text('What did you play?'), findsOneWidget);
    });

    testWidgets('logs a play from beside the view switch, on a small phone', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(AppModel()..attachPlayLog(service)),
        );
        await tester.pumpAndSettle();
        final button = find.byKey(const ValueKey('play-log-log-a-play'));
        final toggle = find.byKey(const ValueKey('play-log-view-toggle'));
        expect(
          tester.getRect(button).right,
          lessThan(tester.getRect(toggle).left),
        );

        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('pick-game-1')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save play'));
        await tester.tap(find.text('Save play'));
        await tester.pumpAndSettle();
      });

      expect(service.entries, hasLength(2));
      expect(find.text('Catan'), findsNWidgets(2));
    });

    testWidgets('posts a logged play to BG Stats, on a small phone', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      final service = await PlayLogService.instance();
      final entry = PlayLogEntry(
        id: 'a',
        gameId: 1,
        name: 'Terraforming Mars: Ares Expedition',
        playedAt: DateTime.now(),
        players: [PlayerResult(name: 'Ann', won: true, score: 80)],
      );
      service.logPlay(entry);
      final opened = <Uri>[];
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(AppModel(), openLink: opened.add),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Post to BG Stats'));
        await tester.pumpAndSettle();
      });

      expect(opened, [bgStatsLink(entry)]);
      expect(find.text('Edit play'), findsNothing);
      expect(service.entries, hasLength(1));
    });

    testWidgets('has no BG Stats button on a computer', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
        ),
      );
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(find.byTooltip('Share play'), findsOneWidget);
      expect(find.byTooltip('Post to BG Stats'), findsNothing);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('shares a play from its row and removes it when editing', (
      tester,
    ) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
        ),
      );
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Share play'));
        await tester.pumpAndSettle();
        expect(find.byType(SharePlayDialog), findsOneWidget);

        await tester.ensureVisible(find.text('Close'));
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Catan'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Remove play'));
        await tester.tap(find.text('Remove play'));
        await tester.pumpAndSettle();
      });

      expect(service.entries, isEmpty);
    });

    testWidgets(
      'lines up BGG plays with plays logged here',
      (tester) async {
        final service = await PlayLogService.instance();
        service.logPlay(
          PlayLogEntry(
            id: 'a',
            gameId: 1,
            name: 'Catan',
            playedAt: DateTime(2026, 5, 2),
            minutes: 90,
          ),
        );
        final model = AppModel()
          ..setPlaysForTest(
            playsData: {
              55: PlayData(
                gameId: 55,
                gameName: 'Gloomhaven',
                totalPlays: 1,
                plays: [
                  BggPlay(playId: 900, date: DateTime(2026, 5), length: 90),
                ],
              ),
            },
            collectionGameIds: const {},
          );
        await mockNetworkImagesFor(() async {
          await tester.pumpWidget(_buildTestApp(model));
          await tester.pumpAndSettle();
        });

        final share = find.byTooltip('Share play');
        expect(share, findsNWidgets(2));
        expect(
          tester.getCenter(share.first).dx,
          tester.getCenter(share.last).dx,
        );
        expect(
          find.textContaining(AppCommon.minutesToTime(90)),
          findsNWidgets(2),
        );
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.windows,
      }),
    );

    testWidgets('opens a BGG play with a link to manage it there', (
      tester,
    ) async {
      final opened = <Uri>[];
      final model = AppModel()
        ..setPlaysForTest(
          playsData: {
            55: PlayData(
              gameId: 55,
              gameName: 'Gloomhaven',
              totalPlays: 1,
              plays: [
                BggPlay(
                  playId: 900,
                  length: 90,
                  players: [
                    BggPlayer(name: 'Ann', score: 12, win: true),
                    BggPlayer(name: ''),
                  ],
                ),
              ],
            ),
          },
          collectionGameIds: const {},
        );
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model, openLink: opened.add));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gloomhaven'));
        await tester.pumpAndSettle();
      });

      final sheet = find.byType(BggPlaySheet);
      for (final text in ['Date unknown', 'Ann', '12', 'Anonymous player']) {
        expect(
          find.descendant(of: sheet, matching: find.text(text)),
          findsOneWidget,
        );
      }
      expect(find.text('Save play'), findsNothing);

      await tester.ensureVisible(find.text('Manage on BoardGameGeek'));
      await tester.tap(find.text('Manage on BoardGameGeek'));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), endsWith('/play/details/900'));
      expect(sheet, findsNothing);
    });

    testWidgets('shares a dated BGG play, but never posts it to BG Stats', (
      tester,
    ) async {
      BggPlay play(int id, DateTime? date) => BggPlay(playId: id, date: date);
      final model = AppModel()
        ..setPlaysForTest(
          playsData: {
            55: PlayData(
              gameId: 55,
              gameName: 'Gloomhaven',
              totalPlays: 2,
              plays: [play(900, DateTime(2026, 5)), play(901, null)],
            ),
          },
          collectionGameIds: const {},
        );
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
        expect(find.text('Gloomhaven'), findsNWidgets(2));
        expect(find.byTooltip('Post to BG Stats'), findsNothing);

        await tester.tap(find.byTooltip('Share play'));
        await tester.pumpAndSettle();
      });

      final shared = tester.widget<SharePlayDialog>(
        find.byType(SharePlayDialog),
      );
      expect(shared.entry.id, 'bgg-900');
    });

    testWidgets('shows duration, location and comments', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
          minutes: 45,
          location: 'Club',
          comments: 'So close!',
        ),
      );
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(
        find.textContaining(RegExp('Today · .*45.* · Club\nSo close!')),
        findsOneWidget,
      );
    });

    testWidgets('lists logged plays newest first', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime(2026, 1, 1),
        ),
      );
      service.logPlay(
        PlayLogEntry(
          id: 'b',
          gameId: 2,
          name: 'Wingspan',
          playedAt: DateTime(2026, 6, 1),
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(find.text('Catan'), findsOneWidget);
      expect(find.text('Wingspan'), findsOneWidget);
    });

    testWidgets('shows nudge when most recent play is 3+ months old', (
      tester,
    ) async {
      final service = await PlayLogService.instance();
      final stale = DateTime.now().subtract(const Duration(days: 200));
      service.logPlay(
        PlayLogEntry(id: 'a', gameId: 1, name: 'Gloomhaven', playedAt: stale),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(find.textContaining("haven't played Gloomhaven"), findsOneWidget);
    });

    testWidgets('no nudge for a recent play', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Azul',
          playedAt: DateTime.now(),
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(find.textContaining("haven't played"), findsNothing);
    });

    testWidgets(
      'nudges a neglected game even when another was played recently',
      (tester) async {
        final service = await PlayLogService.instance();
        service.logPlay(
          PlayLogEntry(
            id: 'stale',
            gameId: 1,
            name: 'Gloomhaven',
            playedAt: DateTime.now().subtract(const Duration(days: 200)),
          ),
        );
        service.logPlay(
          PlayLogEntry(
            id: 'fresh',
            gameId: 2,
            name: 'Azul',
            playedAt: DateTime.now(),
          ),
        );

        await mockNetworkImagesFor(() async {
          await tester.pumpWidget(_buildTestApp(AppModel()));
          await tester.pumpAndSettle();
        });

        // A recent play of Azul must not suppress the Gloomhaven nudge, and the
        // nudge must name the neglected game, not the freshly played one.
        expect(
          find.textContaining("haven't played Gloomhaven"),
          findsOneWidget,
        );
        expect(find.textContaining("haven't played Azul"), findsNothing);
      },
    );

    testWidgets('tapping an entry opens the edit dialog', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      await tester.tap(find.text('Catan'));
      await tester.pumpAndSettle();

      expect(find.text('Edit play'), findsOneWidget);
    });

    testWidgets('editing an entry updates it in place', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      await tester.tap(find.text('Catan'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save play'));
      await tester.pumpAndSettle();

      expect(service.entries.length, 1);
      expect(service.entries.first.players.single.name, 'Alice');
    });

    testWidgets('shows player and winner details', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 1,
          name: 'Catan',
          playedAt: DateTime.now(),
          players: [
            PlayerResult(name: 'Alice', won: true, score: 10),
            PlayerResult(name: 'Bob', score: 8),
          ],
        ),
      );

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(AppModel()));
        await tester.pumpAndSettle();
      });

      expect(find.textContaining('Alice'), findsOneWidget);
      expect(find.textContaining('Bob'), findsOneWidget);
    });

    testWidgets('shows BGG plays loaded from the API', (tester) async {
      await PlayLogService.instance();
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 55,
              'game_name': 'Gloomhaven',
              'total_plays': 1,
              'plays': [
                {
                  'play_id': 900,
                  'date': '2026-05-01',
                  'players': [
                    {
                      'username': 'me',
                      'name': 'David',
                      'score': 50,
                      'win': true,
                    },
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

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
      });

      expect(find.text('Gloomhaven'), findsOneWidget);
      expect(find.textContaining('David'), findsOneWidget);
      expect(
        find.byType(SvgPicture),
        findsOneWidget,
        reason: 'BGG rows carry the BGG logo badge',
      );
      expect(find.byTooltip('Post to BG Stats'), findsNothing);
    });

    test('BGG plays pick up the collection thumbnail', () async {
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [_gloomhavenPlay],
          collection: [
            {'id': 55, 'name': 'Gloomhaven', 'thumbnail': 'http://img/gh.png'},
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      expect(model.thumbnailFor(55), 'http://img/gh.png');
      expect(model.bggPlays.single.thumbnail, 'http://img/gh.png');
    });

    test(
      'BGG play thumbnail is null when the game is not in the collection',
      () async {
        HttpRetryClient.setTestClient(mockApiClient(plays: [_gloomhavenPlay]));

        final model = AppModel();
        await model.addItem(Item('testuser'));
        await model.loadPlays();

        expect(model.bggPlays.single.thumbnail, isNull);
      },
    );

    testWidgets('a row shown without a thumbnail looks it up and shows it', (
      tester,
    ) async {
      await PlayLogService.instance();
      HttpRetryClient.setTestClient(mockApiClient(plays: [_gloomhavenPlay]));
      final lookedUp = <int>[];
      final model = AppModel(
        lookUpThumbnail: (gameId) async {
          lookedUp.add(gameId);
          return 'http://img/$gameId.png';
        },
      );
      await tester.runAsync(() async {
        await model.addItem(Item('testuser'));
        await model.loadPlays();
      });
      expect(lookedUp, isEmpty);

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
      });

      expect(lookedUp, [55]);
      expect(
        tester.widget<GameThumbnail>(find.byType(GameThumbnail)).thumbnail,
        'http://img/55.png',
      );
    });

    testWidgets('BGG plays are not editable on tap', (tester) async {
      await PlayLogService.instance();
      HttpRetryClient.setTestClient(mockApiClient(plays: [_gloomhavenPlay]));

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
      });

      await tester.tap(find.text('Gloomhaven'));
      await tester.pumpAndSettle();

      // Tapping a read-only BGG row must not open the editor.
      expect(find.text('Edit play'), findsNothing);
    });

    testWidgets('merges local and BGG plays chronologically', (tester) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'local1',
          gameId: 1,
          name: 'Local Game',
          playedAt: DateTime(2026, 6, 1),
        ),
      );

      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 2,
              'game_name': 'BGG Game',
              'total_plays': 1,
              'plays': [
                {'play_id': 900, 'date': '2026-05-01', 'players': []},
              ],
            },
          ],
        ),
      );

      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
      });

      expect(find.text('Local Game'), findsOneWidget);
      expect(find.text('BGG Game'), findsOneWidget);
    });

    testWidgets('shows a logged play that is also on BGG once, badged', (
      tester,
    ) async {
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'local1',
          gameId: 2,
          name: 'Catan',
          playedAt: DateTime(2026, 5, 1, 20),
          location: 'Club',
        ),
      );
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 2,
              'game_name': 'Catan',
              'total_plays': 1,
              'plays': [
                {'play_id': 900, 'date': '2026-05-01', 'players': []},
              ],
            },
          ],
        ),
      );
      final model = AppModel()..attachPlayLog(service);
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(_buildTestApp(model));
        await tester.pumpAndSettle();
      });

      expect(find.text('Catan'), findsOneWidget);
      expect(find.textContaining('Club'), findsOneWidget);
      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byTooltip('Share play'), findsOneWidget);
    });
  });

  group('PlayLogPage thumbnail grid', () {
    Future<void> logPlays(List<(int, String, DateTime)> plays) async {
      final service = await PlayLogService.instance();
      var n = 0;
      for (final (id, name, date) in plays) {
        service.logPlay(
          PlayLogEntry(id: 'p${n++}', gameId: id, name: name, playedAt: date),
        );
      }
    }

    Future<void> showPage(WidgetTester tester, AppModel model) =>
        mockNetworkImagesFor(() async {
          await tester.pumpWidget(_buildTestApp(model));
          await tester.pumpAndSettle();
        });

    Future<void> showGrid(WidgetTester tester, AppModel model) async {
      await showPage(tester, model);
      await mockNetworkImagesFor(() async {
        await tester.tap(find.byKey(const ValueKey('play-log-view-grid')));
        await tester.pumpAndSettle();
      });
    }

    String countOn(WidgetTester tester, String tileKey, int gameId) {
      final badge = find.descendant(
        of: find.byKey(ValueKey(tileKey)),
        matching: find.byKey(ValueKey('play-grid-count-$gameId')),
      );
      return tester
          .widget<Text>(find.descendant(of: badge, matching: find.byType(Text)))
          .data!;
    }

    testWidgets('starts in the list view', (tester) async {
      await logPlays([(1, 'Catan', DateTime(2026, 3, 2))]);

      await showPage(tester, AppModel());

      expect(find.byKey(const ValueKey('play-grid')), findsNothing);
      expect(find.text('Catan'), findsOneWidget);
    });

    testWidgets('groups plays under year and month headers', (tester) async {
      await logPlays([
        (1, 'Catan', DateTime(2026, 3, 2)),
        (1, 'Catan', DateTime(2026, 3, 9)),
        (2, 'Azul', DateTime(2026, 3, 4)),
        (2, 'Azul', DateTime(2025, 12, 24)),
      ]);

      await showGrid(tester, AppModel());

      expect(find.byKey(const ValueKey('play-grid')), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('March'), findsOneWidget);
      expect(find.text('2025'), findsOneWidget);
      expect(find.text('December'), findsOneWidget);
      expect(countOn(tester, 'play-grid-tile-2026-3-1', 1), '2');
      expect(countOn(tester, 'play-grid-tile-2026-3-2', 2), '1');
      expect(countOn(tester, 'play-grid-tile-2025-12-2', 2), '1');
    });

    testWidgets('puts a cup on games the user placed in the top three', (
      tester,
    ) async {
      Map<String, Object> bggPlay(int id, List<Map<String, Object>> players) =>
          {
            'game_id': id,
            'game_name': 'Game $id',
            'total_plays': 1,
            'plays': [
              {'play_id': id, 'date': '2026-05-01', 'players': players},
            ],
          };
      Map<String, Object> tess(int score, {bool win = false}) => {
        'name': 'Tess',
        'username': 'testuser',
        'score': '$score',
        'win': win,
      };
      Map<String, Object> guest(int score, {bool win = false}) => {
        'name': 'Guest $score',
        'score': '$score',
        'win': win,
      };
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            bggPlay(1, [tess(9, win: true), guest(5)]),
            bggPlay(2, [guest(9, win: true), tess(7), guest(5)]),
            bggPlay(4, [guest(9, win: true), guest(8), guest(7), tess(5)]),
          ],
        ),
      );
      // Logged here under the real name their BGG plays record.
      final service = await PlayLogService.instance();
      service.logPlay(
        PlayLogEntry(
          id: 'a',
          gameId: 3,
          name: 'Game 3',
          playedAt: DateTime(2026, 5, 2),
          players: [
            PlayerResult(name: 'Ann', won: true, score: 9),
            PlayerResult(name: 'Bob', score: 8),
            PlayerResult(name: 'Tess', score: 7),
          ],
        ),
      );
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();
      await showGrid(tester, model);

      Finder cup(String metal, int id) =>
          find.byKey(ValueKey('play-grid-cup-$metal-$id'));
      expect(cup('gold', 1), findsOneWidget);
      expect(cup('silver', 2), findsOneWidget);
      expect(cup('bronze', 3), findsOneWidget);
      expect(find.byIcon(Icons.emoji_events), findsNWidgets(3));
      expect(
        find.byTooltip('Game 1\n1 May 2026\nBest finish: 1st'),
        findsOneWidget,
      );
    });

    testWidgets('remembers the grid view', (tester) async {
      await logPlays([(1, 'Catan', DateTime(2026, 3, 2))]);
      await showGrid(tester, AppModel());

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('play_log_grid_view'), isTrue);

      await tester.pumpWidget(const SizedBox());
      await showPage(tester, AppModel());
      expect(find.byKey(const ValueKey('play-grid')), findsOneWidget);
    });

    testWidgets('merges local and BGG plays of a game in a month', (
      tester,
    ) async {
      await logPlays([(2, 'Brass', DateTime(2026, 5, 20))]);
      HttpRetryClient.setTestClient(
        mockApiClient(
          plays: [
            {
              'game_id': 2,
              'game_name': 'Brass',
              'total_plays': 2,
              'plays': [
                {'play_id': 900, 'date': '2026-05-01', 'players': []},
                {'play_id': 901, 'players': []},
              ],
            },
          ],
        ),
      );
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.loadPlays();

      await showGrid(tester, model);

      expect(countOn(tester, 'play-grid-tile-2026-5-2', 2), '2');
      expect(find.text('Undated'), findsOneWidget);
      expect(countOn(tester, 'play-grid-tile-undated-2', 2), '1');
    });

    testWidgets('names the game and its play dates on long press', (
      tester,
    ) async {
      await logPlays([(1, 'Catan', DateTime(2026, 3, 2))]);
      await showGrid(tester, AppModel());

      final tooltip = tester.widget<Tooltip>(
        find.descendant(
          of: find.byKey(const ValueKey('play-grid-tile-2026-3-1')),
          matching: find.byType(Tooltip),
        ),
      );
      expect(tooltip.message, 'Catan\n2 Mar 2026');
    });
  });

  group('export and import', () {
    PlayLogEntry catan() => PlayLogEntry(
      id: 'a',
      gameId: 1,
      name: 'Catan',
      playedAt: DateTime(2026, 1, 1),
    );

    Future<void> openMenu(
      WidgetTester tester,
      PlayLogFiles files, {
      AppModel? model,
    }) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _buildTestApp(model ?? AppModel(), files: files),
        );
        await tester.pumpAndSettle();
      });
      await tester.tap(find.byKey(const ValueKey('play-log-file-menu')));
      await tester.pumpAndSettle();
    }

    PopupMenuItem<Object?> menuItem(WidgetTester tester, String key) =>
        tester.widget<PopupMenuItem<Object?>>(find.byKey(ValueKey(key)));

    testWidgets('export saves the local plays as a dated JSON file', (
      tester,
    ) async {
      final service = await PlayLogService.instance();
      service.logPlay(catan());
      String? savedName;
      String? savedContents;
      final files = PlayLogFiles(
        save: (name, contents) async {
          savedName = name;
          savedContents = contents;
        },
      );

      await openMenu(tester, files);
      await tester.tap(find.byKey(const ValueKey('play-log-export')));
      await tester.pumpAndSettle();

      expect(
        savedName,
        matches(RegExp(r'^howmanymeeple-plays-\d{4}-\d{2}-\d{2}\.json$')),
      );
      expect(savedContents, contains('"type":"play_log"'));
      expect(savedContents, contains('"n":"Catan"'));
    });

    testWidgets('export includes BGG plays, even with none logged here', (
      tester,
    ) async {
      await PlayLogService.instance();
      HttpRetryClient.setTestClient(mockApiClient(plays: [_gloomhavenPlay]));
      final model = AppModel();
      await tester.runAsync(() async {
        await model.addItem(Item('testuser'));
        await model.loadPlays();
      });
      String? savedName;
      String? savedContents;
      final files = PlayLogFiles(
        save: (name, contents) async {
          savedName = name;
          savedContents = contents;
        },
      );

      await openMenu(tester, files, model: model);
      expect(menuItem(tester, 'play-log-export').enabled, isTrue);
      await tester.tap(find.byKey(const ValueKey('play-log-export')));
      await tester.pumpAndSettle();

      expect(savedName, startsWith('howmanymeeple-plays-testuser-'));
      final doc = jsonDecode(savedContents!) as Map<String, dynamic>;
      expect(doc['username'], 'testuser');
      expect(doc['plays'], isEmpty);
      expect(doc['bgg_plays'], [
        {
          'game_id': 55,
          'game_name': 'Gloomhaven',
          'play_id': 900,
          'date': '2026-05-01',
          'length': 0,
          'players': [],
        },
      ]);
    });

    testWidgets('export is disabled with no plays', (tester) async {
      await openMenu(tester, PlayLogFiles(save: (_, _) async {}));

      expect(menuItem(tester, 'play-log-export').enabled, isFalse);
    });

    testWidgets('import is hidden without a picker', (tester) async {
      await openMenu(tester, PlayLogFiles(save: (_, _) async {}));

      expect(find.byKey(const ValueKey('play-log-import')), findsNothing);
    });

    testWidgets('import merges the picked file and reports new plays', (
      tester,
    ) async {
      final service = await PlayLogService.instance();
      service.logPlay(catan());
      final file = jsonEncode([
        catan().toJson(),
        PlayLogEntry(
          id: 'b',
          gameId: 2,
          name: 'Wingspan',
          playedAt: DateTime(2026, 2, 1),
        ).toJson(),
      ]);
      final files = PlayLogFiles(save: (_, _) async {}, pick: () async => file);

      await openMenu(tester, files);
      await mockNetworkImagesFor(() async {
        await tester.tap(find.byKey(const ValueKey('play-log-import')));
        await tester.pumpAndSettle();
      });

      expect(find.text('Imported 1 new play'), findsOneWidget);
      expect(find.text('Wingspan'), findsOneWidget);
      expect(service.entries.length, 2);
    });

    testWidgets('import of an invalid file shows an error', (tester) async {
      final files = PlayLogFiles(
        save: (_, _) async {},
        pick: () async => 'not json',
      );

      await openMenu(tester, files);
      await tester.tap(find.byKey(const ValueKey('play-log-import')));
      await tester.pumpAndSettle();

      expect(find.textContaining("Couldn't import"), findsOneWidget);
    });
  });
}
