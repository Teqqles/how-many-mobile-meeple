import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

import 'package:provider/provider.dart';

import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_consent.dart';
import 'package:how_many_mobile_meeple/analytics/analytics_factory.dart';
import 'package:how_many_mobile_meeple/analytics/home_mode_experiment.dart';
import 'package:how_many_mobile_meeple/analytics/screen_tracker.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/components/theme_mode_selector.dart';
import 'package:how_many_mobile_meeple/app_config.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_service.dart';
import 'package:how_many_mobile_meeple/pwa/pwa_update_service.dart';
import 'package:how_many_mobile_meeple/storage/storage_factory.dart';

import 'meeple_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Clean paths (`/gameNight/teqqles`) instead of hash URLs (`/#/gameNight/...`)
  // so shared links are readable and crawlable. Requires the SPA host to serve
  // index.html for unknown paths (see DEPLOYMENT.md).
  usePathUrlStrategy();

  await AppConfig.initialize();

  PwaUpdateService.start();
  unawaited(BgStatsLogging.instance.start());

  final consent = await AnalyticsConsent.load();
  final analytics = createAnalytics(
    bridge: createPostHogBridge(),
    projectKey: AppConfig.posthogKey,
    isEnabled: () => consent.enabled,
  );
  ScreenTracker(r.Router.router, analytics).start();

  // Before the app reads its stored settings, so an enrolled first-time
  // visitor's starting mode is already in place. Waits only on a first visit
  // to the bare home page, and at most a moment.
  await HomeModeExperiment(
    analytics: analytics,
    store: await StorageFactory.getStoredPreferences(),
  ).enrol(Uri.base);

  runApp(MyApp(analytics: analytics, consent: consent));
}

class MyApp extends StatelessWidget {
  final Analytics analytics;
  final AnalyticsConsent consent;

  const MyApp({super.key, required this.analytics, required this.consent});

  // One random index picks both the light swatch and its companion dark
  // palette, so the accent stays coherent if the user flips light/dark.
  static final int _themeIndex = Random().nextInt(
    MeepleTheme.lightSwatches.length,
  );

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<Analytics>.value(value: analytics),
        ChangeNotifierProvider<AnalyticsConsent>.value(value: consent),
        ChangeNotifierProvider(
          create: (_) {
            final model = AppModel();
            PlayLogService.instance().then(model.attachPlayLog);
            return model;
          },
        ),
      ],
      child: ThemeModeSelector(
        builder: (context, mode) {
          return MaterialApp.router(
            title: 'How Many Meeple?',
            theme: MeepleTheme.light(MeepleTheme.lightSwatches[_themeIndex]),
            darkTheme: MeepleTheme.dark(MeepleTheme.darkPalettes[_themeIndex]),
            themeMode: mode,
            routerConfig: r.Router.router,
          );
        },
      ),
    );
  }
}
