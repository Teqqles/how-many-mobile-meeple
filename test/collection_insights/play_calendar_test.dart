@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/collection_insights/play_calendar.dart';
import 'package:how_many_mobile_meeple/components/insights_charts.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

GamePlay _play(String name, DateTime? date) =>
    GamePlay(gameId: name.hashCode, name: name, thumbnail: null, date: date);

final _now = DateTime(2026, 6, 15, 20);

final _plays = [
  _play('Catan', DateTime(2026, 6, 12)), // a Friday
  _play('Azul', DateTime(2026, 6, 12)),
  _play('Catan', DateTime(2026, 6, 13)),
  _play('Root', DateTime(2026, 6, 14)),
  _play('Brass', DateTime(2024, 3, 1)),
  _play('Undated', null),
];

Future<void> _show(WidgetTester tester) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<AppModel>(
      create: (_) => AppModel(lookUpThumbnail: (_) async => null),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PlayCalendar(plays: _plays, now: _now),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _tileValue(WidgetTester tester, String label) => tester
    .widget<StatTile>(
      find.byWidgetPredicate((w) => w is StatTile && w.label.startsWith(label)),
    )
    .value;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('sums up the last 12 months by default', (tester) async {
    await _show(tester);

    expect(_tileValue(tester, 'Days Played'), '3');
    expect(_tileValue(tester, 'Longest Streak'), '3');
    expect(_tileValue(tester, 'Current Streak'), '3');
    expect(_tileValue(tester, 'Busiest Day'), '2');
    expect(find.text('You\'re a Friday gamer'), findsOneWidget);
    expect(find.textContaining('1 play has no date'), findsOneWidget);
  });

  testWidgets('switches to a chosen year', (tester) async {
    await _show(tester);

    await tester.tap(find.byKey(const ValueKey('play-calendar-range-2024')));
    await tester.pumpAndSettle();

    expect(_tileValue(tester, 'Days Played'), '1');
    expect(find.byKey(const ValueKey('play-calendar-day-2024-3-1')), findsOne);
    expect(
      find.byKey(const ValueKey('play-calendar-day-2026-6-12')),
      findsNothing,
    );
  });

  testWidgets('tapping a day lists its plays', (tester) async {
    await _show(tester);

    await tester.tap(find.byKey(const ValueKey('play-calendar-day-2026-6-12')));
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('play-calendar-day'));
    expect(sheet, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Catan')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Azul')),
      findsOneWidget,
    );
  });

  testWidgets('names the plays and day of each square', (tester) async {
    await _show(tester);

    expect(find.byTooltip('2 plays, 12 Jun 2026'), findsOneWidget);
    expect(find.byTooltip('No plays, 11 Jun 2026'), findsOneWidget);
  });

  group('shades', () {
    for (final (name, theme) in [
      ('light', ThemeData.light()),
      ('dark', ThemeData.dark()),
    ]) {
      test('move further from the background with each play ($name)', () {
        final background =
            theme.cardTheme.color ?? theme.colorScheme.surfaceContainerLow;
        double distance(Color c) =>
            (c.r - background.r).abs() +
            (c.g - background.g).abs() +
            (c.b - background.b).abs();

        final distances = [
          for (var plays = 0; plays <= 5; plays++)
            distance(PlayCalendar.shade(theme, plays)),
        ];
        for (var i = 1; i < 5; i++) {
          expect(distances[i], greaterThan(distances[i - 1]));
        }
        expect(distances[5], distances[4]);
      });
    }
  });
}
