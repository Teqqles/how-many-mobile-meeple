import 'package:flutter/material.dart';

import '../components/qr_code_image.dart';
import '../components/share_link.dart';
import '../platform/router.dart' as r;
import 'bg_stats.dart';
import 'bg_stats_logging.dart';
import 'play_log_entry.dart';
import 'shared_play.dart';

/// Shows a play as a QR code friends scan to add it to their own plays: here,
/// or in BG Stats for a user who logs plays there.
class SharePlayDialog extends StatelessWidget {
  final PlayLogEntry entry;

  const SharePlayDialog({super.key, required this.entry});

  static Future<void> show(BuildContext context, PlayLogEntry entry) =>
      showDialog(
        context: context,
        builder: (_) => SharePlayDialog(entry: entry),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Neither carries comments, which are the user's own notes.
    final toBgStats = BgStatsLogging.instance.enabled;
    final link = toBgStats
        ? bgStatsLink(entry, withComments: false).toString()
        : r.Router.sharedPlayLink(sharedPlayData(entry));
    final code = QrCodeImage.tryFrom(
      link,
      semanticsLabel: 'QR code for this play of ${entry.name}',
    );
    // Leaves room for the buttons on a short screen, but stays big enough to
    // scan.
    final codeWidth = (MediaQuery.sizeOf(context).height * 0.5).clamp(
      256.0,
      448.0,
    );
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Share play', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(entry.name, style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              if (code != null) ...[
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: codeWidth),
                    child: code,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  toBgStats
                      ? 'Friends scan this with their phone camera to add the '
                            'play to their BG Stats.'
                      : 'Friends scan this with their phone camera to add the '
                            'play to their own history, here or in BG Stats.',
                ),
              ] else
                const Text(
                  'This play has too many players for a QR code. Share the '
                  'link instead.',
                ),
              const SizedBox(height: 4),
              Text(
                'Shares the players, with any BGG usernames, scores, date and '
                'place, but not your comments.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 8,
                overflowSpacing: 8,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
                  ),
                  FilledButton.icon(
                    onPressed: () => shareLink(
                      context,
                      url: link,
                      title: 'Our play of ${entry.name}',
                    ),
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('Share link'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
