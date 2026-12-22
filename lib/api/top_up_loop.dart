import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/util/retry_scheduler.dart';

/// Comes back for the rest of a partly loaded fetch: soon at first and less
/// often as it goes (see [PartialLoads.topUpDelay]), giving up once it has
/// waited [PartialLoads.giveUpAfter] in all. One per request being loaded;
/// owners must [cancel] on dispose.
class TopUpLoop {
  final PartialLoads _loads;
  final _scheduler = RetryScheduler();
  int _attempt = 0;
  Duration _waited = Duration.zero;

  TopUpLoop({PartialLoads? loads}) : _loads = loads ?? PartialLoads.instance;

  /// Starts over, for a new request: drops any pending top-up.
  void restart() {
    _scheduler.cancel();
    _attempt = 0;
    _waited = Duration.zero;
  }

  /// After a fetch that came back [complete] or not - [empty] when it has
  /// nothing to show - schedules [topUp], or calls [onGiveUp] instead once
  /// it has waited long enough. Nothing to do for a complete one.
  void after({
    required bool complete,
    required bool empty,
    required void Function() topUp,
    required void Function() onGiveUp,
  }) {
    if (complete) return;
    if (_waited >= PartialLoads.giveUpAfter) {
      onGiveUp();
      return;
    }
    final delay = _loads.topUpDelay(_attempt, empty: empty);
    _attempt++;
    _waited += delay;
    _scheduler.schedule(delay, topUp);
  }

  void cancel() => _scheduler.cancel();
}
