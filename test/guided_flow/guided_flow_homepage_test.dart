@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/guided_flow_homepage.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';
import '../helpers/sync_mock_client.dart';

Widget _buildTestApp(
  AppModel model, {
  Analytics analytics = const NoopAnalytics(),
}) {
  return Provider<Analytics>.value(
    value: analytics,
    child: MaterialApp(
      home: ChangeNotifierProvider.value(
        value: model,
        child: GuidedFlowHomePage(),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('GuidedFlowHomePage advanced mode stability', () {
    testWidgets(
      'stays in advanced mode when model notifies listeners after switching',
      (WidgetTester tester) async {
        final model = AppModel();

        // Pre-set advanced mode before the widget loads so loadStoredData picks
        // it up without triggering async network calls
        final setting = model.settings.setting(
          Settings.preferAdvancedMode.name,
        );
        setting.value = true;
        setting.enabled = true;
        model.settings.updateSetting(setting);
        model.hasLoadedPersistedData = true;

        await tester.pumpWidget(_buildTestApp(model));
        await tester.pump(const Duration(milliseconds: 100));

        // Guided flow step indicator must not be present in advanced mode
        expect(find.text('Step 1 of 5'), findsNothing);

        // Simulate a model notification (e.g. a filter widget updating state)
        model.refreshState();
        await tester.pump(const Duration(milliseconds: 100));

        // Must still be in advanced mode - not flipped back to guided flow
        expect(find.text('Step 1 of 5'), findsNothing);
      },
    );

    testWidgets('shows guided flow by default', (WidgetTester tester) async {
      final model = AppModel();
      model.hasLoadedPersistedData = true;

      await tester.pumpWidget(_buildTestApp(model));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Step 1 of 5'), findsOneWidget);
    });

    testWidgets('switches back to guided flow when preference is cleared', (
      WidgetTester tester,
    ) async {
      final model = AppModel();
      model.hasLoadedPersistedData = true;

      final setting = model.settings.setting(Settings.preferAdvancedMode.name);
      setting.value = true;
      setting.enabled = true;
      model.settings.updateSetting(setting);

      await tester.pumpWidget(_buildTestApp(model));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Step 1 of 5'), findsNothing);

      // Disable advanced mode
      setting.value = false;
      model.settings.updateSetting(setting);
      model.refreshState();
      // Two pumps: one for the Consumer rebuild, one for the postFrameCallback
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Step 1 of 5'), findsOneWidget);
    });
  });

  testWidgets("loads the user's plays after a page that left them out", (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'primary_player': 'teqqles',
      'bgg-item-0': '{"name":"teqqles","item_type":{"name":"collection"}}',
    });
    final asked = <String>[];
    HttpRetryClient.setTestClient(
      SyncMockClient((request) {
        asked.add(request.url.path);
        return http.Response('', 404);
      }),
    );
    addTearDown(HttpRetryClient.resetTestClient);
    final model = AppModel();
    await model.loadStoredData(fetchGames: false);
    expect(model.primaryPlayer, 'teqqles');
    expect(asked, isEmpty);

    await tester.pumpWidget(_buildTestApp(model));
    await tester.pump(const Duration(milliseconds: 100));
    expect(asked, contains(startsWith('/plays/')));
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  group('GuidedFlowHomePage analytics', () {
    late FakeAnalytics analytics;

    setUp(() => analytics = FakeAnalytics());

    List<Object> stepsViewed() => [
      for (final (name, properties) in analytics.events)
        if (name == 'guided_step_viewed') properties['step']!,
    ];

    testWidgets('records each guided step reached, not repeats', (
      tester,
    ) async {
      final model = AppModel()..hasLoadedPersistedData = true;
      model.items.itemList.add(Item('someone'));
      await tester.pumpWidget(_buildTestApp(model, analytics: analytics));
      await tester.pump(const Duration(milliseconds: 100));

      Future<void> tapText(String text) async {
        final target = find.text(text);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pump();
      }

      await tapText('Next');
      await tapText('Back');
      await tapText('Finish');
      // Already on the last step: tapping its label again is no new step.
      await tapText('Done');

      expect(stepsViewed(), ['players', 'source', 'done']);
    });

    testWidgets('Back to Guided Flow records the mode switch', (tester) async {
      final model = AppModel()..hasLoadedPersistedData = true;
      final setting = model.settings.setting(Settings.preferAdvancedMode.name)
        ..value = true
        ..enabled = true;
      model.settings.updateSetting(setting);
      await tester.pumpWidget(_buildTestApp(model, analytics: analytics));
      await tester.pump(const Duration(milliseconds: 100));

      final back = find.text('Back to Guided Flow');
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pump();

      expect(analytics.events.map((e) => e.$1), contains('mode_switched'));
      final switched = analytics.events.firstWhere(
        (e) => e.$1 == 'mode_switched',
      );
      expect(switched.$2, {'to': 'guided'});
    });
  });
}
