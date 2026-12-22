import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// How far a partly loaded source has got: games loaded so far, out of
/// [total] when the API knows it.
typedef LoadProgress = ({int loaded, int? total});

/// Sources the API served only part of while it gathers the rest from BGG
/// (marked by `Bgg-Complete: false`), for the "more on the way" strip.
///
/// Partial results are opt-in per request (see [acceptHeader]): only callers
/// that come back for the rest should take them.
class PartialLoads extends ChangeNotifier {
  static final instance = PartialLoads();

  static const acceptHeader = 'Bgg-Accept-Partial';
  static const defaultRetryAfter = Duration(seconds: 30);

  /// An entry nobody has come back for (its page closed, the player
  /// switched) stops counting after this.
  static const forgetAfter = Duration(minutes: 2);

  final DateTime Function() _now;
  final Map<String, ({LoadProgress progress, Duration retryAfter, DateTime at})>
  _loading = {};

  PartialLoads({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static bool isPartial(http.Response response) =>
      response.headers['bgg-complete'] == 'false';

  /// Notes [response] for [key]: partial ones are tracked, anything else ends
  /// the tracking.
  void record(String key, http.Response response) {
    if (isPartial(response)) {
      _loading[key] = (
        progress: _progressOf(response),
        retryAfter: _retryAfterOf(response),
        at: _now(),
      );
      notifyListeners();
    } else if (_loading.remove(key) != null) {
      notifyListeners();
    }
  }

  /// Summed over every source still loading; null when none is.
  LoadProgress? get progress {
    final live = _live.toList();
    if (live.isEmpty) return null;
    final totals = live.map((e) => e.progress.total);
    return (
      loaded: live.fold(0, (sum, e) => sum + e.progress.loaded),
      total: totals.contains(null)
          ? null
          : totals.fold<int>(0, (sum, total) => sum + total!),
    );
  }

  /// When to ask again for the rest: as soon as any loading source suggests.
  Duration get retryAfter => _live
      .map((e) => e.retryAfter)
      .fold(defaultRetryAfter, (soonest, d) => d < soonest ? d : soonest);

  Iterable<({LoadProgress progress, Duration retryAfter, DateTime at})>
  get _live {
    final cutoff = _now().subtract(forgetAfter);
    return _loading.values.where((e) => e.at.isAfter(cutoff));
  }

  static LoadProgress _progressOf(http.Response response) {
    final parts = response.headers['bgg-progress']?.split('/');
    return (
      loaded: int.tryParse(parts?.first ?? '') ?? 0,
      total: parts?.length == 2 ? int.tryParse(parts![1]) : null,
    );
  }

  static Duration _retryAfterOf(http.Response response) {
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    return seconds != null && seconds > 0
        ? Duration(seconds: seconds)
        : defaultRetryAfter;
  }

  @visibleForTesting
  void reset() => _loading.clear();
}
