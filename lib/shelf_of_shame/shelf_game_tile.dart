import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/platform_independent_image.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

/// A game's row on the Shelf of Shame, in any of its views: thumbnail, name
/// and player count, then the view's own [details] beneath. Opens the game's
/// page.
class ShelfGameTile extends StatelessWidget {
  final Game game;

  /// The row's place in its list, for the alternating background.
  final int index;
  final List<Widget> details;
  final Widget? trailing;

  const ShelfGameTile({
    super.key,
    required this.game,
    required this.index,
    this.details = const [],
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: index.isEven ? Colors.transparent : scheme.primary.withAlpha(8),
      child: ListTile(
        leading: ShelfThumbnail(url: game.thumbnail),
        title: Text(game.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${game.minPlayers}-${game.maxPlayers} players',
              style: TextStyle(fontSize: 12, color: scheme.secondary),
            ),
            for (final detail in details) ...[
              const SizedBox(height: 2),
              detail,
            ],
          ],
        ),
        trailing: trailing,
        onTap: () => context.push(
          '${r.Router.gameDetailRoute}/${game.name.replaceAll(' ', '+')}/${game.id}',
        ),
      ),
    );
  }
}

/// A game's small square thumbnail, or a die where it has none.
class ShelfThumbnail extends StatelessWidget {
  final String? url;

  const ShelfThumbnail({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: 44,
        height: 44,
        child: switch (url) {
          final url? => PlatformIndependentImage(
            imageUrl: url,
            fit: BoxFit.cover,
          ),
          null => ColoredBox(
            color: scheme.primaryContainer,
            child: Icon(
              Icons.casino,
              size: 22,
              color: scheme.onPrimaryContainer,
            ),
          ),
        },
      ),
    );
  }
}
