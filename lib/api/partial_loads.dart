import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// How far a partly loaded source has got: games loaded so far, out of
/// [total] when the API knows it.
typedef LoadProgress = ({int loaded, int? total});

/// Sources the API served only part of while it gathers the rest from BGG
/// (marked by `Bgg-Complete: false`), or none of yet (a 202 its caller
/// didn't wait on), for the "more on the way" strip.
///
/// Partial results are opt-in per request (see [acceptHeader]): only callers
/// that come back for the rest should take them.
class PartialLoads extends ChangeNotifier {
  static final instance = PartialLoads();

  static const acceptHeader = 'Bgg-Accept-Partial';
  static const defaultRetryAfter = Duration(seconds: 30);

  /// The first top-up's wait, doubling for each after (see [topUpDelay]).
  static const firstTopUp = Duration(seconds: 5);

  /// How long a page keeps coming back for a source before giving up, as
  /// HttpRetryClient does waiting on one: the biggest take over ten minutes.
  static const giveUpAfter = Duration(minutes: 20);

  /// An entry nobody has come back for (its page closed, the player
  /// switched) stops counting after this.
  static const forgetAfter = Duration(minutes: 2);

  final DateTime Function() _now;
  final Map<String, _Loading> _loading = {};

  PartialLoads({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static bool isPartial(http.Response response) =>
      response.headers['bgg-complete'] == 'false';

  /// The API has nothing of the source yet and is gathering it (a 202).
  static bool isPending(http.Response response) => response.statusCode == 202;

  /// Notes [response] for [key]: partial and pending ones are tracked,
  /// anything else ends the tracking.
  void record(String key, http.Response response) {
    final pending = isPending(response);
    if (pending || isPartial(response)) {
      _loading[key] = (
        progress: _progressOf(response),
        retryAfter: _retryAfterOf(response),
        pending: pending,
        at: _now(),
      );
      notifyListeners();
    } else if (_loading.remove(key) != null) {
      notifyListeners();
    }
  }

  /// Summed over every source still loading; null when none is.
  LoadProgress? get progress => _summed(_live);

  /// [progress] of the sources with these [keys] alone.
  LoadProgress? progressOf(Set<String> keys) => _summed([
    for (final MapEntry(:key, :value) in _loading.entries)
      if (keys.contains(key) && _isLive(value)) value,
  ]);

  static LoadProgress? _summed(Iterable<_Loading> loading) {
    final live = loading.toList();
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

  /// How long to wait before top-up [attempt] (0 for the first): soon at
  /// first, while the page has least and the API is caching fastest, then
  /// doubling up to [retryAfter], so a big source isn't fetched again and
  /// again in full. With nothing to show yet ([empty]), or a source the API
  /// has nothing of yet, it stays soon: its first part is worth catching.
  Duration topUpDelay(int attempt, {bool empty = false}) {
    final ceiling = retryAfter;
    final soon = empty || _live.any((e) => e.pending);
    final wait = soon ? firstTopUp : firstTopUp * (1 << attempt.clamp(0, 8));
    return wait < ceiling ? wait : ceiling;
  }

  Iterable<_Loading> get _live => _loading.values.where(_isLive);

  bool _isLive(_Loading loading) =>
      loading.at.isAfter(_now().subtract(forgetAfter));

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

typedef _Loading = ({
  LoadProgress progress,
  Duration retryAfter,
  bool pending,
  DateTime at,
});
