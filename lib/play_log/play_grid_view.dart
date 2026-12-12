import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/lazy_game_thumbnail.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

import 'play_date_format.dart';
import 'play_grid.dart';

/// Play History as a wall of thumbnails: a header for each year, then each
/// month, over a grid with one tile per game played that month, its play
/// count on the corner, and a gold, silver or bronze cup for a top-three
/// finish. Undated plays come last. [header], such as the
/// neglected-game nudge, sits above it all.
class PlayGridView extends StatelessWidget {
  static const double maxTileExtent = 104;

  final PlayGrid grid;
  final Widget? header;

  const PlayGridView({super.key, required this.grid, this.header});

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      key: const ValueKey('play-grid'),
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        for (final year in grid.years) ...[
          _yearHeader(context, '${year.year}'),
          for (final month in year.months) ...[
            _monthHeader(context, PlayDateFormat.monthName(month.month)),
            _tiles(month.tiles, '${year.year}-${month.month}'),
          ],
        ],
        if (grid.undated.isNotEmpty) ...[
          _yearHeader(context, 'Undated'),
          _tiles(grid.undated, 'undated'),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
      ],
    );
  }

  /// A bold year heading over a heavy rule in the primary colour.
  Widget _yearHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    return _header(
      title,
      style: theme.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.bold,
        color: theme.colorScheme.primary,
      ),
      top: 20,
      rule: Divider(
        thickness: 2,
        color: theme.colorScheme.primary.withAlpha(120),
      ),
    );
  }

  /// A quieter month heading over a hairline rule.
  Widget _monthHeader(BuildContext context, String title) {
    final theme = Theme.of(context);
    return _header(
      title,
      style: theme.textTheme.titleSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      top: 12,
      rule: Divider(thickness: 1, color: theme.dividerColor),
    );
  }

  /// A heading with its [rule] running to the edge.
  Widget _header(
    String title, {
    required TextStyle? style,
    required double top,
    required Widget rule,
  }) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, top, 12, 8),
        child: Row(
          children: [
            Text(title, style: style),
            const SizedBox(width: 12),
            Expanded(child: rule),
          ],
        ),
      ),
    );
  }

  Widget _tiles(List<PlayGridTile> tiles, String section) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: maxTileExtent,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _PlayTile(
            key: ValueKey('play-grid-tile-$section-${tiles[index].gameId}'),
            tile: tiles[index],
          ),
          childCount: tiles.length,
        ),
      ),
    );
  }
}

enum _Cup {
  gold(Color(0xFFFFD54F), 'Best finish: 1st'),
  silver(Color(0xFFE0E0E0), 'Best finish: 2nd'),
  bronze(Color(0xFFE08E45), 'Best finish: 3rd');

  final Color colour;
  final String label;
  const _Cup(this.colour, this.label);
}

/// A game's thumbnail with its play count for the month on the corner, and
/// the cup for the user's best finish that month.
/// Hovering or long-pressing names the game and its play dates; tapping
/// opens the game.
class _PlayTile extends StatelessWidget {
  final PlayGridTile tile;

  const _PlayTile({super.key, required this.tile});

  String get _tooltip {
    final dates = tile.dates.isEmpty
        ? 'Date unknown'
        : tile.dates.map(PlayDateFormat.absolute).join('\n');
    final finish = _cup == null ? '' : '\n${_cup!.label}';
    return '${tile.name}\n$dates$finish';
  }

  /// The cup for the month's best finish; null outside the top three.
  _Cup? get _cup => switch (tile.bestPlace) {
    1 => _Cup.gold,
    2 => _Cup.silver,
    3 => _Cup.bronze,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: _tooltip,
      child: Semantics(
        button: true,
        label:
            '${tile.name}, ${tile.plays} ${tile.plays == 1 ? 'play' : 'plays'}'
            '${_cup == null ? '' : ', ${_cup!.label}'}',
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => context.push(
            r.Router.gameDetailPathFor(name: tile.name, id: tile.gameId),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              children: [
                LazyGameThumbnail(
                  gameId: tile.gameId,
                  thumbnail: tile.thumbnail,
                  size: constraints.maxWidth,
                ),
                if (_cup case final cup?)
                  Positioned(
                    left: 4,
                    top: 4,
                    child: Container(
                      key: ValueKey('play-grid-cup-${cup.name}-${tile.gameId}'),
                      padding: const EdgeInsets.all(3),
                      // Dark in both themes, so each metal stands out on any
                      // box art.
                      decoration: BoxDecoration(
                        color: Colors.black87,
                        shape: BoxShape.circle,
                        border: Border.all(color: cup.colour, width: 1.5),
                      ),
                      child: Icon(
                        Icons.emoji_events,
                        size: 16,
                        color: cup.colour,
                      ),
                    ),
                  ),
                Positioned(
                  right: 4,
                  bottom: 4,
                  child: Container(
                    key: ValueKey('play-grid-count-${tile.gameId}'),
                    constraints: const BoxConstraints(minWidth: 24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: scheme.onPrimary, width: 1.5),
                    ),
                    child: Text(
                      '${tile.plays}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
