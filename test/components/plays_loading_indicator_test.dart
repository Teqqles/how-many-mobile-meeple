@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/more_plays_notice.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, AppModel model) => tester.pumpWidget(
    ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: const MaterialApp(home: Scaffold(body: PlaysLoadingIndicator())),
    ),
  );

  testWidgets('says more plays are coming while they are partial', (
    tester,
  ) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: const {},
        collectionGameIds: const {},
        complete: false,
      );
    await show(tester, model);

    expect(find.text(MorePlaysNotice.message), findsOneWidget);
  });

  testWidgets('says nothing once every play is in', (tester) async {
    final model = AppModel()
      ..setPlaysForTest(playsData: const {}, collectionGameIds: const {});
    await show(tester, model);

    expect(find.text(MorePlaysNotice.message), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('drops the notice when the rest of the plays land', (
    tester,
  ) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: const {},
        collectionGameIds: const {},
        complete: false,
      );
    await show(tester, model);

    model.setPlaysForTest(playsData: const {}, collectionGameIds: const {});
    await tester.pump();

    expect(find.text(MorePlaysNotice.message), findsNothing);
  });
}
