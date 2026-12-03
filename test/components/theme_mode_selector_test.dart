@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/theme_mode_selector.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  late int builds;
  late ThemeMode? lastMode;

  Widget wrap(AppModel model) {
    return ChangeNotifierProvider<AppModel>.value(
      value: model,
      child: ThemeModeSelector(
        builder: (context, mode) {
          builds++;
          lastMode = mode;
          return const SizedBox.shrink();
        },
      ),
    );
  }

  setUp(() {
    builds = 0;
    lastMode = null;
  });

  void setThemeMode(AppModel model, String value) {
    final setting = model.settings.setting(Settings.themeMode.name);
    setting.value = value;
    setting.enabled = true;
    model.settings.updateSetting(setting);
  }

  group('ThemeModeSelector', () {
    testWidgets('builds with the stored theme mode', (tester) async {
      final model = AppModel();
      setThemeMode(model, 'dark');

      await tester.pumpWidget(wrap(model));

      expect(builds, 1);
      expect(lastMode, ThemeMode.dark);
    });

    testWidgets('does not rebuild on unrelated model notifications', (
      tester,
    ) async {
      final model = AppModel();
      await tester.pumpWidget(wrap(model));
      expect(builds, 1);

      model.refreshState();
      await tester.pump();
      model.refreshState();
      await tester.pump();

      expect(builds, 1);
    });

    testWidgets('rebuilds when the theme mode changes', (tester) async {
      final model = AppModel();
      setThemeMode(model, 'light');
      await tester.pumpWidget(wrap(model));
      expect(lastMode, ThemeMode.light);

      setThemeMode(model, 'dark');
      model.refreshState();
      await tester.pump();

      expect(builds, 2);
      expect(lastMode, ThemeMode.dark);
    });
  });
}
