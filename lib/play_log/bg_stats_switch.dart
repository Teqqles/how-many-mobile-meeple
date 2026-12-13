import 'package:flutter/material.dart';

import '../components/app_switch.dart';
import 'bg_stats_logging.dart';

/// Settings switch between logging plays here and in BG Stats. [index] is its
/// row in the drawer, which shades every other one.
class BgStatsSwitch extends StatelessWidget {
  final int index;

  const BgStatsSwitch({super.key, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final logging = BgStatsLogging.instance;
    final theme = Theme.of(context);
    return Material(
      color: index.isEven ? theme.highlightColor : theme.colorScheme.surface,
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 16),
        leading: Image.asset(
          'lib/images/bg_stats_icon.png',
          width: 24,
          height: 24,
          errorBuilder: (_, _, _) => const Icon(Icons.open_in_new),
        ),
        title: const Text(
          'Log plays in BG Stats',
          style: TextStyle(fontSize: 13),
        ),
        subtitle: const Text('New plays are saved there, not here'),
        trailing: ListenableBuilder(
          listenable: logging,
          builder: (context, _) => AppSwitch(
            key: const ValueKey('log-in-bg-stats'),
            value: logging.enabled,
            onChanged: logging.setEnabled,
          ),
        ),
      ),
    );
  }
}
