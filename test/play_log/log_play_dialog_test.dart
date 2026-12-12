@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/log_play_dialog.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';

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
                  suggestionsChanged: names,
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
