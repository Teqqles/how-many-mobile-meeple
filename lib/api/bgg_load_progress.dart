import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether a wait on BGG began on this visit or an earlier one.
enum BggWaitKind { firstLoad, stillLoading }

/// A wait on the API gathering something from BGG, as [BggLoadProgress]
/// reports it.
typedef BggWait = ({BggWaitKind kind, DateTime since});

/// Requests the API answered "still loading" (202): it is gathering them from
/// BGG in the background, which for a big history takes many minutes.
///
/// When each load began is kept across visits, so someone who leaves and comes
/// back mid-load is told it is still under way rather than starting over.
class BggLoadProgress extends ChangeNotifier {
  static final BggLoadProgress instance = BggLoadProgress();

  static const _prefsKey = 'bgg_loads_in_progress';

  /// A remembered load older than this is taken as over: clients stop
  /// waiting well before (see HttpRetryClient).
  static const forgetAfter = Duration(minutes: 30);

  final DateTime Function() _now;
  late final DateTime _visitStart = _now();

  /// When each load began, this visit or an earlier one; persisted.
  final Map<String, DateTime> _started = {};

  /// Loads being waited on now, on this visit.
  final Set<String> _active = {};

  Future<void>? _restored;

  BggLoadProgress({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// The wait to tell someone about, or null when nothing is loading.
  /// Any load begun on an earlier visit makes it "still loading".
  BggWait? get wait {
    if (_active.isEmpty) return null;
    final since = _active
        .map((key) => _started[key]!)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    return (
      kind: since.isBefore(_visitStart)
          ? BggWaitKind.stillLoading
          : BggWaitKind.firstLoad,
      since: since,
    );
  }

  /// The API answered "still loading" for [key].
  Future<void> waiting(String key) async {
    await _restore();
    if (!_active.add(key)) return;
    _started.putIfAbsent(key, _now);
    notifyListeners();
    await _save();
  }

  /// [key] has loaded (or failed for good): nothing left to wait for.
  Future<void> done(String key) async {
    await _restore();
    final wasActive = _active.remove(key);
    if (_started.remove(key) == null && !wasActive) return;
    notifyListeners();
    await _save();
  }

  /// This visit stopped waiting on [key], though the API carries on loading
  /// it: a later visit picks the wait up as "still loading".
  void gaveUp(String key) {
    if (_active.remove(key)) notifyListeners();
  }

  Future<void> _restore() => _restored ??= _read();

  // Best effort, like the notice it feeds: without storage, a return visit
  // just reads as a first load.
  Future<void> _read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_prefsKey);
      if (stored == null) return;
      final cutoff = _now().subtract(forgetAfter);
      for (final MapEntry(:key, :value)
          in (jsonDecode(stored) as Map<String, dynamic>).entries) {
        final since = DateTime.tryParse(value as String);
        if (since != null && since.isAfter(cutoff)) {
          _started.putIfAbsent(key, () => since);
        }
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          for (final MapEntry(:key, :value) in _started.entries)
            key: value.toIso8601String(),
        }),
      );
    } catch (_) {}
  }
}
