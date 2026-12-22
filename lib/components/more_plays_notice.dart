import 'package:flutter/material.dart';

/// Says plays shown are only part of the player's history: BGG is still
/// handing over the rest, so counts and stats will grow as they land.
class MorePlaysNotice extends StatelessWidget {
  static const message =
      'More plays still arriving from BoardGameGeek - the numbers will grow '
      'as they land.';

  final Color? color;

  const MorePlaysNotice({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final colour = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      key: const ValueKey('more-plays-notice'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_download_outlined, size: 16, color: colour),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  style: TextStyle(fontSize: 12, color: colour),
                ),
              ),
            ],
          ),
        ),
        const LinearProgressIndicator(minHeight: 2),
      ],
    );
  }
}
