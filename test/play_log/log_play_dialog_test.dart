@Tags(['widget'])
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats.dart';
import 'package:how_many_mobile_meeple/play_log/log_play_dialog.dart';
import 'package:how_many_mobile_meeple/play_log/places.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _game = (id: 42, name: 'Wingspan', thumbnail: null);

Future<PlayLogEntry?> _openDialog(
  WidgetTester tester, {
  List<String> suggested = const [],
}) async {
  PlayLogEntry? result;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await LogPlayDialog.show(
                context,
                game: _game,
                suggestedPlayers: () => suggested,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  group('LogPlayDialog', () {
    testWidgets('shows the game name and defaults date to today', (
      tester,
    ) async {
      await _openDialog(tester);
      expect(find.text('Log a play'), findsOneWidget);
      expect(find.text('Wingspan'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('points to BG Stats for advanced logging', (tester) async {
      await _openDialog(tester);
      expect(
        find.text(
          'Need advanced play logging features? Take a look at BG Stats',
        ),
        findsOneWidget,
      );
    });

    testWidgets('saving with no players returns an entry with empty players', (
      tester,
    ) async {
      await _openDialog(tester);
      await tester.tap(find.text('Save play'));
      await tester.pumpAndSettle();

      // Dialog closed after save.
      expect(find.text('Log a play'), findsNothing);
    });

    testWidgets('pre-fills the primary player as a participant', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => LogPlayDialog.show(
                  context,
                  game: _game,
                  primaryPlayer: 'David',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('David'), findsOneWidget);
    });

    testWidgets('does not pre-fill self when editing', (tester) async {
      final existing = PlayLogEntry(
        id: 'a',
        gameId: 42,
        name: 'Wingspan',
        playedAt: DateTime(2026, 1, 1),
        players: [PlayerResult(name: 'Bob')],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => LogPlayDialog.show(
                  context,
                  existing: existing,
                  primaryPlayer: 'David',
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('David'), findsNothing);
    });

    group('Post to BG Stats', () {
      Future<(PlayLogEntry?, List<Uri>)> post(
        WidgetTester tester, {
        PlayLogEntry? existing,
      }) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 1400);
        addTearDown(tester.view.reset);
        PlayLogEntry? saved;
        final opened = <Uri>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => saved = await LogPlayDialog.show(
                    context,
                    game: existing == null ? _game : null,
                    existing: existing,
                    primaryPlayer: 'David',
                    openLink: opened.add,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('post-to-bg-stats')));
        await tester.pumpAndSettle();
        return (saved, opened);
      }

      testWidgets('saves a new play and opens it in BG Stats', (tester) async {
        final (saved, opened) = await post(tester);

        expect(saved!.players.single.name, 'David');
        expect(opened, [bgStatsLink(saved)]);
        expect(find.text('Log a play'), findsNothing);
      });

      testWidgets('is only offered on phones and tablets', (tester) async {
        await _openDialog(tester);
        final onMobile = {
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform);

        expect(
          find.byKey(const ValueKey('post-to-bg-stats')),
          onMobile ? findsOneWidget : findsNothing,
        );
        expect(find.textContaining('Take a look at BG Stats'), findsOne);
      }, variant: TargetPlatformVariant.all());

      testWidgets('keeps the id of a play logged before', (tester) async {
        final (saved, opened) = await post(
          tester,
          existing: PlayLogEntry(
            id: 'kept',
            gameId: 42,
            name: 'Wingspan',
            playedAt: DateTime(2026),
          ),
        );

        expect(saved!.id, 'kept');
        expect(opened, [bgStatsLink(saved)]);
      });
    });

    group('More details', () {
      /// Opens the dialog and returns a getter for what it was saved as.
      Future<PlayLogEntry? Function()> open(
        WidgetTester tester, {
        PlayLogEntry? existing,
        List<String> locations = const [],
        Locator? locator,
        ValueNotifier<int?>? usual,
      }) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(800, 1400);
        addTearDown(tester.view.reset);
        PlayLogEntry? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async => result = await LogPlayDialog.show(
                    context,
                    game: existing == null ? _game : null,
                    existing: existing,
                    locations: locations,
                    locator: locator,
                    usualMinutes: () => usual?.value,
                    changes: usual,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        return () => result;
      }

      Finder field(String label) => find.widgetWithText(TextField, label);

      Future<void> save(WidgetTester tester) async {
        await tester.tap(find.text('Save play'));
        await tester.pumpAndSettle();
      }

      testWidgets('stays closed for a new play, saving nothing extra', (
        tester,
      ) async {
        final saved = await open(tester, locations: ['Home']);
        expect(find.text('More details'), findsOneWidget);
        expect(field('Location'), findsNothing);

        await save(tester);
        expect(saved()!.minutes, isNull);
        expect(saved()!.location, isNull, reason: 'never filled in silently');
        expect(saved()!.comments, isNull);
      });

      testWidgets('records duration, location and comments', (tester) async {
        final saved = await open(tester);
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Duration (minutes)'), '75');
        await tester.enterText(field('Location'), ' Home ');
        await tester.enterText(field('Comments'), 'So close!');
        // Closing the section keeps what was typed.
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await save(tester);

        expect(saved()!.minutes, 75);
        expect(saved()!.location, 'Home');
        expect(saved()!.comments, 'So close!');
      });

      testWidgets('treats a zero duration and blank text as not recorded', (
        tester,
      ) async {
        final saved = await open(tester);
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Duration (minutes)'), '0');
        await tester.enterText(field('Location'), '  ');
        await save(tester);

        expect(saved()!.minutes, isNull);
        expect(saved()!.location, isNull);
      });

      testWidgets(
        'fills in the minimum playtime when it loads, in plain sight',
        (tester) async {
          final usual = ValueNotifier<int?>(null);
          addTearDown(usual.dispose);
          final saved = await open(tester, usual: usual);
          usual.value = 70;
          await tester.pump();
          expect(find.text('1h, 10m'), findsOneWidget);

          await save(tester);
          expect(saved()!.minutes, 70);
        },
      );

      testWidgets('keeps a duration the user typed or cleared', (tester) async {
        final usual = ValueNotifier<int?>(30);
        addTearDown(usual.dispose);
        final saved = await open(tester, usual: usual);
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Duration (minutes)'), '');
        usual.value = 70;
        await tester.pump();
        await save(tester);

        expect(saved()!.minutes, isNull);
      });

      testWidgets('does not fill in a duration when editing', (tester) async {
        final usual = ValueNotifier<int?>(30);
        addTearDown(usual.dispose);
        final saved = await open(
          tester,
          usual: usual,
          existing: PlayLogEntry(
            id: 'a',
            gameId: 42,
            name: 'Wingspan',
            playedAt: DateTime(2026),
          ),
        );
        await save(tester);
        expect(saved()!.minutes, isNull);
      });

      testWidgets('offers an earlier location with one tap', (tester) async {
        final saved = await open(tester, locations: ['Club']);
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ActionChip, 'Club'));
        await tester.pump();
        expect(find.byType(ActionChip), findsNothing);
        await save(tester);

        expect(saved()!.location, 'Club');
      });

      testWidgets('narrows earlier locations as the user types', (
        tester,
      ) async {
        await open(tester, locations: ['Club', 'Home', 'Hotel']);
        await tester.tap(find.text('More details'));
        await tester.pumpAndSettle();
        await tester.enterText(field('Location'), 'ho');
        await tester.pump();

        expect(find.widgetWithText(ActionChip, 'Home'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Hotel'), findsOneWidget);
        expect(find.widgetWithText(ActionChip, 'Club'), findsNothing);
      });

      group('Use my location', () {
        setUp(() => SharedPreferences.setMockInitialValues({}));
        const spot = (latitude: 53.8, longitude: -1.55, accuracy: 20.0);

        Future<void> locate(WidgetTester tester) async {
          await tester.tap(find.text('More details'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Use my location'));
          await tester.pumpAndSettle();
        }

        testWidgets('asks for a name once, then picks it', (tester) async {
          final first = await open(tester, locator: () async => spot);
          await locate(tester);
          expect(find.textContaining('New place'), findsOneWidget);
          await tester.enterText(field('Location'), 'Home');
          await save(tester);
          expect(first()!.location, 'Home');

          await tester.pumpWidget(const SizedBox());
          final second = await open(tester, locator: () async => spot);
          await locate(tester);
          await save(tester);
          expect(second()!.location, 'Home');
        });

        testWidgets('explains when there is no location', (tester) async {
          await open(tester, locator: () async => throw Exception('denied'));
          await locate(tester);
          expect(find.textContaining("Couldn't find"), findsOneWidget);
          expect(find.byTooltip('Use my location'), findsOneWidget);
        });

        testWidgets('is hidden where the device cannot say', (tester) async {
          await open(tester);
          await tester.tap(find.text('More details'));
          await tester.pumpAndSettle();
          expect(find.byTooltip('Use my location'), findsNothing);
        });
      });

      testWidgets(
        'opens when editing a play that has details, and clears them',
        (tester) async {
          final saved = await open(
            tester,
            existing: PlayLogEntry(
              id: 'a',
              gameId: 42,
              name: 'Wingspan',
              playedAt: DateTime(2026),
              minutes: 60,
              location: 'Home',
              comments: 'Fun',
            ),
          );
          expect(find.text('60'), findsOneWidget);
          await tester.enterText(field('Location'), '');
          await save(tester);

          expect(saved()!.minutes, 60);
          expect(saved()!.location, isNull);
          expect(saved()!.comments, 'Fun');
        },
      );
    });

    testWidgets('winner is toggled with a checkbox', (tester) async {
      PlayLogEntry? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await LogPlayDialog.show(
                    context,
                    game: _game,
                    primaryPlayer: 'David',
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(Checkbox), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save play'));
      await tester.pumpAndSettle();

      expect(result!.players.single.won, isTrue);
    });

    testWidgets('adds a player via the text field', (tester) async {
      await _openDialog(tester);
      await tester.enterText(find.byType(TextField).first, 'Alice');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Alice'), findsOneWidget);
    });

    testWidgets('suggests frequent players as chips', (tester) async {
      await _openDialog(tester, suggested: ['Charlie']);
      expect(find.text('You often play with'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Charlie'), findsOneWidget);
    });

    testWidgets('edit mode pre-fills players and shows edit title', (
      tester,
    ) async {
      final existing = PlayLogEntry(
        id: 'a',
        gameId: 42,
        name: 'Wingspan',
        playedAt: DateTime(2026, 1, 1),
        players: [PlayerResult(name: 'Alice', won: true, score: 78)],
      );

      PlayLogEntry? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await LogPlayDialog.show(
                    context,
                    existing: existing,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Edit play'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('78'), findsOneWidget);

      await tester.tap(find.text('Save play'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.id, 'a', reason: 'edit reuses the existing id');
      expect(result!.players.single.name, 'Alice');
    });

    testWidgets('clearing a score on edit removes it', (tester) async {
      final existing = PlayLogEntry(
        id: 'a',
        gameId: 42,
        name: 'Wingspan',
        playedAt: DateTime(2026, 1, 1),
        players: [PlayerResult(name: 'Alice', score: 78)],
      );

      PlayLogEntry? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await LogPlayDialog.show(
                    context,
                    existing: existing,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextFormField, '78'), '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save play'));
      await tester.pumpAndSettle();

      expect(
        result!.players.single.score,
        isNull,
        reason: 'emptying the score field must clear it, not keep 78',
      );
    });

    testWidgets('typing narrows the suggestions to matching names', (
      tester,
    ) async {
      await _openDialog(tester, suggested: ['Steve', 'Simon', 'Bob']);
      await tester.enterText(find.byType(TextField).first, 'S');
      await tester.pump();

      expect(find.widgetWithText(ActionChip, 'Steve'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Simon'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Bob'), findsNothing);
      expect(find.text('You often play with'), findsNothing);
    });

    testWidgets('tapping a match adds the full name and clears the field', (
      tester,
    ) async {
      await _openDialog(tester, suggested: ['Steve', 'Simon', 'Bob']);
      await tester.enterText(find.byType(TextField).first, 'S');
      await tester.pump();
      await tester.tap(find.widgetWithText(ActionChip, 'Steve'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Remove player'), findsOneWidget);
      expect(find.text('Steve'), findsOneWidget);
      expect(find.text('S'), findsNothing);
      expect(
        find.widgetWithText(ActionChip, 'Bob'),
        findsOneWidget,
        reason: 'every remaining regular is offered again',
      );
    });

    testWidgets('a new name that starts like a known one is kept as typed', (
      tester,
    ) async {
      await _openDialog(tester, suggested: ['Samantha']);
      await tester.enterText(find.byType(TextField).first, 'Sam');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Sam'), findsOneWidget);
      expect(find.widgetWithText(ActionChip, 'Samantha'), findsOneWidget);
    });

    testWidgets('typing a known name in full uses its usual spelling', (
      tester,
    ) async {
      await _openDialog(tester, suggested: ['Steve']);
      await tester.enterText(find.byType(TextField).first, 'steve');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('Steve'), findsOneWidget);
      expect(find.text('steve'), findsNothing);
    });

    testWidgets('shows a handful of suggestions, finding the rest by typing', (
      tester,
    ) async {
      await _openDialog(
        tester,
        suggested: [for (var i = 0; i < 500; i++) 'Player$i'],
      );
      expect(find.byType(ActionChip), findsNWidgets(8));

      await tester.enterText(find.byType(TextField).first, 'Player499');
      await tester.pump();
      expect(find.widgetWithText(ActionChip, 'Player499'), findsOneWidget);
    });

    testWidgets('matches stay above the keyboard on a phone', (tester) async {
      const screen = Size(390, 844);
      const keyboard = 336.0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = screen;
      addTearDown(tester.view.reset);

      await _openDialog(tester, suggested: ['Steve', 'Simon', 'Bob']);
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      await tester.enterText(find.byType(TextField).first, 'S');
      await tester.pumpAndSettle();

      final chip = tester.getRect(find.widgetWithText(ActionChip, 'Simon'));
      expect(chip.bottom, lessThanOrEqualTo(screen.height - keyboard));
      expect(chip.top, greaterThanOrEqualTo(0));
    });

    testWidgets('picks up names that load while it is open', (tester) async {
      final names = ValueNotifier<List<String>>(const []);
      addTearDown(names.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => LogPlayDialog.show(
                  context,
                  game: _game,
                  suggestedPlayers: () => names.value,
                  changes: names,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'S');
      await tester.pump();
      expect(find.byType(ActionChip), findsNothing);

      names.value = ['Steve'];
      await tester.pump();

      expect(find.widgetWithText(ActionChip, 'Steve'), findsOneWidget);
      expect(find.text('S'), findsOneWidget, reason: 'keeps what was typed');
    });

    testWidgets('tapping a suggestion adds that player', (tester) async {
      await _openDialog(tester, suggested: ['Charlie']);
      await tester.tap(find.widgetWithText(ActionChip, 'Charlie'));
      await tester.pumpAndSettle();

      // Once added the suggestion chip disappears and the player row shows.
      expect(find.widgetWithText(ActionChip, 'Charlie'), findsNothing);
      expect(find.text('Charlie'), findsOneWidget);
    });
  });
}
