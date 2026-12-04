import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's "Share anonymous usage stats" choice. On by default.
///
/// Stored on its own rather than in Settings, which a shared link rebuilds
/// from defaults plus the URL: an opt-out kept there would be silently
/// switched back on by opening any shared link. Load it before the app starts
/// so the first screen view already respects it.
class AnalyticsConsent extends ChangeNotifier {
  static const String prefsKey = 'share_usage_stats';

  final SharedPreferences _prefs;
  bool _enabled;

  AnalyticsConsent._(this._prefs, this._enabled);

  static Future<AnalyticsConsent> load() async {
    final prefs = await SharedPreferences.getInstance();
    return AnalyticsConsent._(prefs, prefs.getBool(prefsKey) ?? true);
  }

  bool get enabled => _enabled;

  Future<void> setEnabled(bool enabled) async {
    if (enabled == _enabled) return;
    _enabled = enabled;
    notifyListeners();
    await _prefs.setBool(prefsKey, enabled);
  }
}
