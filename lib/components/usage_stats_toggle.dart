import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../analytics/analytics_consent.dart';
import 'app_default_padding.dart';
import 'app_switch.dart';

/// Settings-drawer row for "Share anonymous usage stats". Takes effect at
/// once: the analytics gate reads the consent on every event.
///
/// Renders nothing when no [AnalyticsConsent] is provided (e.g. widget tests
/// of the drawer that don't set analytics up).
class UsageStatsToggle extends StatelessWidget {
  static const String label = 'Share Anonymous Usage Stats';

  final int index;

  const UsageStatsToggle({super.key, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final AnalyticsConsent consent;
    try {
      consent = Provider.of<AnalyticsConsent>(context);
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    return Container(
      color: index % 2 == 0
          ? Theme.of(context).highlightColor
          : Theme.of(context).colorScheme.surface,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          const Flexible(
            child: AppDefaultPadding(
              child: Text(label, style: TextStyle(fontSize: 13)),
            ),
          ),
          AppSwitch(value: consent.enabled, onChanged: consent.setEnabled),
        ],
      ),
    );
  }
}
