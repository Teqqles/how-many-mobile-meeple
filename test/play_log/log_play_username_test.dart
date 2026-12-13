@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/log_play_dialog.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';

void main() {
  testWidgets('editing a score keeps the username', (tester) async {
    PlayLogEntry? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await LogPlayDialog.show(
                context,
                existing: PlayLogEntry(
                  id: 'a',
                  gameId: 1,
                  name: 'Azul',
                  playedAt: DateTime(2026),
                  players: [PlayerResult(name: 'Ann', username: 'annl')],
                ),
              ),
              child: const Text('Edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Score').first, '42');
    await tester.ensureVisible(find.text('Save play'));
    await tester.tap(find.text('Save play'));
    await tester.pumpAndSettle();

    final player = saved!.players.single;
    expect((player.score, player.username), (42, 'annl'));
  });
}
