@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/track_plays_toggle.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AppModel> pump(WidgetTester tester) async {
    final model = AppModel();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: const MaterialApp(home: Scaffold(body: TrackPlaysToggle())),
      ),
    );
    return model;
  }

  testWidgets('is on by default', (tester) async {
    await pump(tester);

    expect(find.text(TrackPlaysToggle.label), findsOneWidget);
    final toggle = tester.widget<Switch>(
      find.descendant(
        of: find.byKey(const ValueKey('track-plays')),
        matching: find.byType(Switch),
      ),
    );
    expect(toggle.value, isTrue);
  });

  testWidgets('turns play tracking off at once', (tester) async {
    final model = await pump(tester);

    await tester.tap(find.byKey(const ValueKey('track-plays')));
    await tester.pumpAndSettle();

    expect(model.trackPlays, isFalse);
  });
}
