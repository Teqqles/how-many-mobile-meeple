import 'package:flutter/material.dart';

import '../model/model.dart';
import 'app_default_padding.dart';
import 'app_switch.dart';

/// Settings-drawer row for "Track My Plays". Off, the play-based parts of the
/// app (Shelf of Shame, Play History, play insights, Year in Review) go and
/// no plays are fetched. Takes effect at once.
class TrackPlaysToggle extends StatelessWidget {
  static const String label = 'Track My Plays';
  static const String hint =
      'Off hides Shelf of Shame, play history and Year in Review';

  final int index;

  const TrackPlaysToggle({super.key, this.index = 0});

  @override
  Widget build(BuildContext context) {
    final model = AppModel.of(context);
    final theme = Theme.of(context);
    return Container(
      color: index.isEven ? theme.highlightColor : theme.colorScheme.surface,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          const Flexible(
            child: AppDefaultPadding(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 13)),
                  Text(hint, style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ),
          AppSwitch(
            key: const ValueKey('track-plays'),
            value: model.trackPlays,
            onChanged: model.setTrackPlays,
          ),
        ],
      ),
    );
  }
}
