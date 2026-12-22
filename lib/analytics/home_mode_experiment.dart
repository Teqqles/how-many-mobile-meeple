import 'dart:async';

import 'package:flutter/foundation.dart';

import '../model/setting.dart';
import '../model/settings.dart';
import '../storage/stored_preferences.dart';
import 'analytics.dart';

/// A/B test of the mode a first-time visitor starts in: the guided flow
/// (control) or the advanced planner (variant `advanced`).
///
/// Only a first visit to the bare home page takes part. A returning visitor
/// already has a mode, and someone following a shared link should land where
/// the link points. The arm is saved as the visitor's mode, so it stays put on
/// later visits and they leave the experiment; the visitor can switch at any
/// time from the settings drawer.
///
/// Without a variant (no analytics, opted out, flags slow or unavailable) the
/// visitor gets the usual guided flow, nothing is saved, and they are not
/// counted.
class HomeModeExperiment {
  static const String flag = 'home-default-mode';
  static const String advancedVariant = 'advanced';

  /// Backstop for the bridge's own flag timeout: startup must never hang on
  /// analytics.
  static const Duration defaultTimeout = Duration(seconds: 1);

  final Analytics analytics;
  final StoredPreferences store;
  final Duration timeout;

  HomeModeExperiment({
    required this.analytics,
    required this.store,
    this.timeout = defaultTimeout,
  });

  /// Enrols the visitor who opened [landing], if eligible, and saves the mode
  /// their arm starts in. Returns the variant applied, or null if none.
  Future<String?> enrol(Uri landing) async {
    if (!_isEligible(landing)) return null;
    final variant = await _fetchVariant();
    if (variant == null) return null;
    await store.saveSetting(
      Setting(
        Settings.preferAdvancedMode.name,
        value: variant == advancedVariant,
        enabled: true,
      ),
    );
    return variant;
  }

  bool _isEligible(Uri landing) =>
      !store.hasSetting(Settings.preferAdvancedMode.name) &&
      _isBareHomePage(landing);

  static bool _isBareHomePage(Uri landing) =>
      (landing.path.isEmpty || landing.path == '/') &&
      landing.query.isEmpty &&
      landing.fragment.isEmpty;

  Future<String?> _fetchVariant() async {
    try {
      // Widen first: an implementation may hand back a Future<String>, whose
      // timeout could not fall back to null.
      return await analytics
          .variant(flag)
          .then<String?>((variant) => variant)
          .timeout(timeout, onTimeout: () => null);
    } catch (error) {
      debugPrint('Experiment $flag: no variant: $error');
      return null;
    }
  }
}
