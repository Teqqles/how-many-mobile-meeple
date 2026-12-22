import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';

/// Explains a long wait on BGG while one lasts: on a first load, that big
/// histories take a while and it's fine to come back later; on a return
/// visit, that the load is still under way. Nothing otherwise.
class BggLoadingNotice extends StatelessWidget {
  /// Text colour; defaults to the theme's.
  final Color? color;

  /// For tests; defaults to the app-wide tracker.
  final BggLoadProgress? progress;

  /// The current time, for how long ago a load began; defaults to now.
  final DateTime Function()? now;

  const BggLoadingNotice({super.key, this.color, this.progress, this.now});

  @override
  Widget build(BuildContext context) {
    final tracker = progress ?? BggLoadProgress.instance;
    return ListenableBuilder(
      listenable: tracker,
      builder: (context, _) {
        final wait = tracker.wait;
        if (wait == null) return const SizedBox.shrink();
        return Padding(
          key: const ValueKey('bgg-loading-notice'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            _message(wait),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
          ),
        );
      },
    );
  }

  String _message(BggWait wait) => switch (wait.kind) {
    BggWaitKind.firstLoad =>
      'BoardGameGeek is gathering this for the first time. Big collections '
          'and play histories can take up to 20 minutes - you can leave and '
          'come back later; it keeps loading.',
    BggWaitKind.stillLoading =>
      'Still loading from BoardGameGeek, started ${_ago(wait.since)}. '
          'Check back in a little while.',
  };

  String _ago(DateTime since) {
    final minutes = (now ?? DateTime.now)().difference(since).inMinutes;
    return switch (minutes) {
      < 1 => 'moments ago',
      1 => 'a minute ago',
      _ => '$minutes minutes ago',
    };
  }
}
