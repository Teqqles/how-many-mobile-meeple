import 'package:flutter/material.dart';

import 'bg_stats.dart';
import 'bg_stats_logging.dart';

/// Menu switch between logging plays here and in BG Stats. Takes no room on
/// devices BG Stats doesn't run on.
class BgStatsSwitch extends StatelessWidget {
  const BgStatsSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    if (!canPostToBgStats) return const SizedBox.shrink();
    final logging = BgStatsLogging.instance;
    return ListenableBuilder(
      listenable: logging,
      builder: (context, _) => SwitchListTile(
        key: const ValueKey('log-in-bg-stats'),
        dense: true,
        secondary: Image.asset(
          'lib/images/bg_stats_icon.png',
          width: 24,
          height: 24,
          errorBuilder: (_, _, _) => const Icon(Icons.open_in_new),
        ),
        title: const Text('Log plays in BG Stats'),
        subtitle: const Text('New plays are saved there, not here'),
        value: logging.enabled,
        onChanged: logging.setEnabled,
      ),
    );
  }
}
