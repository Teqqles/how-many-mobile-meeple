import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bg_stats.dart';
import 'link_opener.dart';
import 'locator_stub.dart' if (dart.library.js_interop) 'locator_web.dart';
import 'places.dart';

/// The user's choice to log plays in BG Stats instead of here.
///
/// Everything needed to open BG Stats is known before the tap that asks for
/// it: a link opened any later is blocked by browsers as a pop-up.
class BgStatsLogging extends ChangeNotifier {
  static const String storageKey = 'log_plays_in_bg_stats';

  /// How long the place found is taken to still be where the user is.
  static const Duration _placeLasts = Duration(minutes: 10);

  static BgStatsLogging instance = BgStatsLogging();

  final LinkOpener _openLink;
  final Locator? _locator;
  final Future<bool> Function() _mayLocate;
  final DateTime Function() _now;

  BgStatsLogging({
    LinkOpener openLink = openOutsideApp,
    Locator? locator,
    Future<bool> Function() mayLocate = isLocationAllowed,
    DateTime Function() now = DateTime.now,
  }) : _openLink = openLink,
       _locator = locator ?? deviceLocator,
       _mayLocate = mayLocate,
       _now = now;

  bool _chosen = false;
  String? _place;
  DateTime? _placeCheckedAt;

  /// Whether plays are logged in BG Stats; never where it doesn't run.
  bool get enabled => _chosen && canPostToBgStats;

  /// Reads the saved choice, then keeps track of which named place the user
  /// is at whenever the app comes to the front.
  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    _chosen = prefs.getBool(storageKey) ?? false;
    notifyListeners();
    AppLifecycleListener(onResume: () => unawaited(findPlace()));
    await findPlace();
  }

  Future<void> setEnabled(bool enabled) async {
    _chosen = enabled;
    notifyListeners();
    unawaited(findPlace());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(storageKey, enabled);
  }

  /// Works out which named place the user is at, if they already let the app
  /// see their location: this never asks.
  @visibleForTesting
  Future<void> findPlace() async {
    final locate = _locator;
    if (!enabled || locate == null) return;
    final now = _now();
    final checkedAt = _placeCheckedAt;
    if (checkedAt != null && now.difference(checkedAt) < _placeLasts) return;
    _placeCheckedAt = now;
    _place = null;
    try {
      if (await _mayLocate()) _place = await Places.nearest(await locate());
    } catch (_) {
      // Only a convenience: BG Stats lets them pick the location.
    }
  }

  /// Opens BG Stats on a new play, of [gameId] when it is known.
  void logPlay({int? gameId}) =>
      _openLink(bgStatsAddPlayLink(gameId: gameId, location: _place));
}
