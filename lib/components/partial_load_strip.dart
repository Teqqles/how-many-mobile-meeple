import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';

/// A slim "more on the way" strip while BGG is still gathering part of what's
/// shown (see [PartialLoads]), with how far it has got when that's known.
/// Takes no room otherwise.
class PartialLoadStrip extends StatelessWidget {
  final PartialLoads? loads;

  const PartialLoadStrip({super.key, this.loads});

  static String messageFor(LoadProgress progress) => switch (progress) {
    (loaded: final loaded, total: final int total) =>
      'Still loading from BoardGameGeek: ${_count(loaded)} of '
          '${_count(total)} games so far',
    _ => 'Still loading from BoardGameGeek: more games on the way',
  };

  /// 8172 as 8,172.
  static String _count(int n) => n.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  @override
  Widget build(BuildContext context) {
    final source = loads ?? PartialLoads.instance;
    return ListenableBuilder(
      listenable: source,
      builder: (context, _) {
        final progress = source.progress;
        if (progress == null) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final total = progress.total;
        return Material(
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.cloud_download_outlined,
                      size: 18,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        messageFor(progress),
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: total != null && total > 0
                      ? progress.loaded / total
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
