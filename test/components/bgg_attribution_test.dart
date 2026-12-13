@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/meeple_theme.dart';

void main() {
  final plate = find.byKey(const ValueKey('bgg-logo-plate'));

  Future<void> show(WidgetTester tester, ThemeData theme) => tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: const Scaffold(body: SizedBox(height: 60, child: BGGAttribution())),
    ),
  );

  testWidgets('sets the dark-lettered logo on white in dark mode', (
    tester,
  ) async {
    for (final palette in MeepleTheme.darkPalettes) {
      await show(tester, MeepleTheme.dark(palette));
      final box = tester.widget<Container>(plate);
      expect((box.decoration as BoxDecoration).color, Colors.white);
      expect(tester.getSize(plate).height, lessThan(52));
    }
  });

  testWidgets('needs no plate in light mode', (tester) async {
    await show(tester, MeepleTheme.light(MeepleTheme.meepleGreen));
    expect(plate, findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}
