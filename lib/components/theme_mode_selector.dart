import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../meeple_theme.dart';
import '../model/model.dart';
import '../model/settings.dart';

/// Rebuilds [builder] only when the stored theme mode changes.
///
/// The app root needs the theme mode, but AppModel notifies on every filter,
/// sort and plays update. A plain Consumer at the root rebuilt the whole
/// MaterialApp on each of those; this listens to the one value it uses.
class ThemeModeSelector extends StatelessWidget {
  final Widget Function(BuildContext context, ThemeMode mode) builder;

  const ThemeModeSelector({super.key, required this.builder});

  @override
  Widget build(BuildContext context) {
    return Selector<AppModel, ThemeMode>(
      selector: (_, model) => themeModeFromString(
        model.settings.setting(Settings.themeMode.name).getString(),
      ),
      builder: (context, mode, _) => builder(context, mode),
    );
  }
}
