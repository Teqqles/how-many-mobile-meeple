@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/components/quick_pick_sheet.dart';
import 'package:how_many_mobile_meeple/model/collection_analytics.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';
import '../helpers/sync_mock_client.dart';

Widget _buildTestApp({
  AppModel? model,
  Analytics analytics = const NoopAnalytics(),
}) {
  final appModel = model ?? AppModel();
  return MultiProvider(
    providers: [
      Provider<Analytics>.value(value: analytics),
      ChangeNotifierProvider<AppModel>.value(value: appModel),
    ],
    child: MaterialApp(
      onGenerateRoute: (settings) => MaterialPageRoute(
        builder: (_) => Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  QuickPickSheet.show(context, from: EntryPoint.fab),
              child: const Text('Open'),
            ),
          ),
        ),
        settings: settings,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => QuickPickSheet.show(context, from: EntryPoint.fab),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
}

/// Gives [model]'s primary player a play last month, so play features show.
void _playedRecently(AppModel model) => model.setPlaysForTest(
  playsData: {
    1: PlayData(
      gameId: 1,
      gameName: 'Catan',
      totalPlays: 1,
      plays: [
        BggPlay(
          playId: 1,
          date: DateTime.now().subtract(const Duration(days: 30)),
        ),
      ],
    ),
  },
  collectionGameIds: {1},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PlaysService.clearCache();
    HttpRetryClient.setDelayFunction((_) async {});
    HttpRetryClient.setTestClient(
      SyncMockClient((_) => http.Response('[]', 200)),
    );
  });

  tearDown(() {
    HttpRetryClient.resetTestClient();
    HttpRetryClient.resetDelayFunction();
    PlaysService.clearCache();
  });

  group('QuickPickSheet', () {
    testWidgets('displays all three chip rows', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Players'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('Weight'), findsOneWidget);
    });

    testWidgets('displays player options', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);
      expect(find.text('3-4'), findsOneWidget);
      expect(find.text('5+'), findsOneWidget);
    });

    testWidgets('displays time options', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('< 30 min'), findsOneWidget);
      expect(find.text('30-60 min'), findsOneWidget);
      expect(find.text('~60 min'), findsOneWidget);
      expect(find.text('90+ min'), findsOneWidget);
    });

    testWidgets('displays weight options', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
      expect(find.text('Heavy'), findsOneWidget);
    });

    testWidgets('displays Go button when source exists', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Go!'), findsOneWidget);
    });

    testWidgets('tapping a chip selects it', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('3-4'));
      await tester.pumpAndSettle();

      final chip = tester.widget<ChoiceChip>(
        find.ancestor(of: find.text('3-4'), matching: find.byType(ChoiceChip)),
      );
      expect(chip.selected, isTrue);
    });

    testWidgets('tapping a selected chip deselects it', (tester) async {
      await tester.pumpWidget(_buildTestApp());
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('3-4'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3-4'));
      await tester.pumpAndSettle();

      final chip = tester.widget<ChoiceChip>(
        find.ancestor(of: find.text('3-4'), matching: find.byType(ChoiceChip)),
      );
      expect(chip.selected, isFalse);
    });

    testWidgets('Go button is disabled when no source is added', (
      tester,
    ) async {
      final model = AppModel();
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Add a source first'), findsOneWidget);
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('opening tracks the entry point; Go tracks a random roll', (
      tester,
    ) async {
      final analytics = FakeAnalytics();
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(
        _buildTestApp(model: model, analytics: analytics),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      expect(analytics.events.map((e) => e.$1), [
        'quick_pick_opened',
        'random_rolled',
      ]);
      expect(analytics.events[0].$2, {'from': 'fab'});
      expect(analytics.events[1].$2, {'from': 'quick_pick'});
    });

    testWidgets('Go button applies player filter to model', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('5+'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      final playerSetting = model.settings.setting(
        Settings.filterNumberOfPlayers.name,
      );
      expect(playerSetting.value, 5);
      expect(playerSetting.enabled, isTrue);
    });

    testWidgets('Go button applies time filter to model', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('30-60 min'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      final maxTimeSetting = model.settings.setting(
        Settings.filterMaximumTimeToPlay.name,
      );
      final minTimeSetting = model.settings.setting(
        Settings.filterMinimumTimeToPlay.name,
      );
      expect(maxTimeSetting.value, 60);
      expect(minTimeSetting.value, 30);
      expect(maxTimeSetting.enabled, isTrue);
      expect(minTimeSetting.enabled, isTrue);
    });

    testWidgets('Go button applies weight filter to model', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Heavy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      final complexitySetting = model.settings.setting(
        Settings.filterComplexity.name,
      );
      expect(complexitySetting.value, 5.0);
      expect(complexitySetting.enabled, isTrue);
    });

    testWidgets('restores last selections from model settings', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));

      final playerSetting = model.settings.setting(
        Settings.filterNumberOfPlayers.name,
      );
      playerSetting.value = 4;
      playerSetting.enabled = true;
      model.settings.updateSetting(playerSetting);

      final maxTimeSetting = model.settings.setting(
        Settings.filterMaximumTimeToPlay.name,
      );
      maxTimeSetting.value = 90;
      maxTimeSetting.enabled = true;
      model.settings.updateSetting(maxTimeSetting);

      final complexitySetting = model.settings.setting(
        Settings.filterComplexity.name,
      );
      complexitySetting.value = 2.0;
      complexitySetting.enabled = true;
      model.settings.updateSetting(complexitySetting);

      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final playerChip = tester.widget<ChoiceChip>(
        find.ancestor(of: find.text('3-4'), matching: find.byType(ChoiceChip)),
      );
      expect(playerChip.selected, isTrue);

      final timeChip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('~60 min'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(timeChip.selected, isTrue);

      final weightChip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('Light'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(weightChip.selected, isTrue);
    });

    testWidgets('Go button without selections does not alter filters', (
      tester,
    ) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      final defaultPlayers = model.settings
          .setting(Settings.filterNumberOfPlayers.name)
          .value;
      final defaultMaxTime = model.settings
          .setting(Settings.filterMaximumTimeToPlay.name)
          .value;
      final defaultComplexity = model.settings
          .setting(Settings.filterComplexity.name)
          .value;

      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      expect(
        model.settings.setting(Settings.filterNumberOfPlayers.name).value,
        defaultPlayers,
      );
      expect(
        model.settings.setting(Settings.filterMaximumTimeToPlay.name).value,
        defaultMaxTime,
      );
      expect(
        model.settings.setting(Settings.filterComplexity.name).value,
        defaultComplexity,
      );
    });

    Future<AppModel> _modelWithMechanics(WidgetTester tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await model.analyticsSeedFuture;
      model.setCollectionAnalyticsForTest(
        CollectionAnalytics.fromJson({
          'top_mechanics': [
            {'name': 'Hand Management', 'count': 43},
            {'name': 'Set Collection', 'count': 39},
          ],
        }),
      );
      return model;
    }

    testWidgets('hides the mechanics row when analytics are absent', (
      tester,
    ) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Mechanics'), findsNothing);
    });

    testWidgets('shows top-mechanic chips when analytics are present', (
      tester,
    ) async {
      final model = await _modelWithMechanics(tester);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Mechanics'), findsOneWidget);
      expect(find.text('Hand Management'), findsOneWidget);
      expect(find.text('Set Collection'), findsOneWidget);
    });

    testWidgets('applies selected mechanics on Go', (tester) async {
      final model = await _modelWithMechanics(tester);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Hand Management'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hand Management'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Go!'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      final setting = model.settings.setting(Settings.filterMechanics.name);
      expect((setting.value as List).cast<String>(), ['Hand Management']);
      expect(setting.enabled, isTrue);
    });

    testWidgets('hides the Unplayed toggle without recent plays', (
      tester,
    ) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Unplayed only'), findsNothing);
    });

    testWidgets('displays Unplayed only toggle', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      _playedRecently(model);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Unplayed only'), findsOneWidget);
      expect(find.byIcon(Icons.shelves), findsOneWidget);
    });

    testWidgets('Unplayed toggle disabled without primary player', (
      tester,
    ) async {
      final model = AppModel();
      await model.addItem(Item('trending', itemType: ItemType.hotList));
      _playedRecently(model);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      final sosSwitch = switches.last;
      expect(sosSwitch.onChanged, isNull);
    });

    testWidgets('Unplayed toggle applies on Go', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      _playedRecently(model);
      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Go!'));
      await tester.pumpAndSettle();

      final setting = model.settings.setting(
        Settings.filterShelfOfShameOnly.name,
      );
      expect(setting.enabled, isTrue);
      expect(setting.getBool(), isTrue);
    });

    testWidgets('restores Unplayed toggle from model', (tester) async {
      final model = AppModel();
      await model.addItem(Item('testuser'));
      _playedRecently(model);
      final setting = model.settings.setting(
        Settings.filterShelfOfShameOnly.name,
      );
      setting.value = true;
      setting.enabled = true;
      model.settings.updateSetting(setting);

      await tester.pumpWidget(_buildTestApp(model: model));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final sw = tester.widget<Switch>(find.byType(Switch));
      expect(sw.value, isTrue);
    });
  });
}
