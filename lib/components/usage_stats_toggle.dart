import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../analytics/analytics_consent.dart';
import 'app_default_padding.dart';
import 'app_switch.dart';
import '../platform/router.dart' as r;

/// Settings-drawer row for "Share anonymous usage stats". Takes effect at
/// once: the analytics gate reads the consent on every event.
///
/// Renders nothing when no [AnalyticsConsent] is provided (e.g. widget tests
/// of the drawer that don't set analytics up).
class UsageStatsToggle extends StatelessWidget {
  static const String label = 'Share Anonymous Usage Stats';
  static const String infoTooltip = 'What we collect';

  final int index;

  /// Offer a link to the privacy page. Off on the privacy page itself.
  final bool showInfoButton;

  const UsageStatsToggle({
    super.key,
    this.index = 0,
    this.showInfoButton = true,
  });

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
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showInfoButton)
                IconButton(
                  icon: const Icon(Icons.info_outline, size: 18),
                  tooltip: infoTooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => context.push(r.Router.privacyRoute),
                ),
              AppSwitch(value: consent.enabled, onChanged: consent.setEnabled),
            ],
          ),
        ],
      ),
    );
  }
}
