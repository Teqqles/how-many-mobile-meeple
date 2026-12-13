import 'package:flutter/material.dart';

import '../app_common.dart';
import '../model/play_data.dart';
import 'link_opener.dart';
import 'play_date_format.dart';

/// The page for a play on BGG, where its owner can edit or delete it.
Uri bggPlayLink(int playId) =>
    Uri.https('boardgamegeek.com', '/play/details/$playId');

/// Bottom sheet showing a play loaded from BGG, laid out like the one for
/// editing a play logged here. It can only be changed on BGG, so it links
/// there.
class BggPlaySheet extends StatelessWidget {
  final BggPlayRecord record;
  final LinkOpener openLink;

  const BggPlaySheet({
    super.key,
    required this.record,
    this.openLink = openOutsideApp,
  });

  static Future<void> show(
    BuildContext context,
    BggPlayRecord record, {
    LinkOpener openLink = openOutsideApp,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => BggPlaySheet(record: record, openLink: openLink),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final play = record.play;
    final quiet = theme.colorScheme.onSurfaceVariant;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: quiet,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'BoardGameGeek play',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            record.gameName,
            style: theme.textTheme.bodyMedium?.copyWith(color: quiet),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          _buildDetail(
            theme,
            Icons.event,
            'Date',
            play.date == null
                ? 'Date unknown'
                : PlayDateFormat.absolute(play.date!),
          ),
          if (play.length > 0) ...[
            const SizedBox(height: 16),
            _buildDetail(
              theme,
              Icons.schedule,
              'Duration',
              AppCommon.minutesToTime(play.length),
            ),
          ],
          if (play.players.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildDetail(theme, Icons.people, 'Players'),
            const SizedBox(height: 8),
            for (final player in play.players) _buildPlayer(theme, player),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () {
              openLink(bggPlayLink(play.playId));
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.open_in_new),
            label: const Text(
              'Manage on BoardGameGeek',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Plays logged on BoardGameGeek are changed or deleted there. It '
            'can take a day or so for that to show here.',
            style: theme.textTheme.bodySmall?.copyWith(color: quiet),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDetail(
    ThemeData theme,
    IconData icon,
    String label, [
    String? value,
  ]) => Row(
    children: [
      Icon(icon, size: 20, color: theme.colorScheme.primary),
      const SizedBox(width: 8),
      Text(
        label,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      if (value != null) Expanded(child: Text(value, textAlign: TextAlign.end)),
    ],
  );

  Widget _buildPlayer(ThemeData theme, BggPlayer player) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(
          Icons.emoji_events,
          size: 18,
          color: player.win
              ? Colors.amber.shade700
              : theme.colorScheme.onSurfaceVariant,
          semanticLabel: player.win ? 'Winner' : null,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(player.name.isEmpty ? 'Anonymous player' : player.name),
        ),
        if (player.score case final score?)
          Text('$score', style: theme.textTheme.titleMedium),
      ],
    ),
  );
}
