import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/game_expansion_card.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/owned_expansions.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

/// The expansions the primary player owns for the base game [baseId], as a
/// wrap of compact cards that each open the expansion's page. Every card
/// carries the owned tick, matching the game page's expansion list.
/// [baseName] is trimmed off the front of each expansion's name.
class OwnedExpansionsStrip extends StatelessWidget {
  final int baseId;
  final String baseName;
  final List<Game> expansions;
  final WrapAlignment alignment;

  const OwnedExpansionsStrip({
    super.key,
    required this.baseId,
    required this.baseName,
    required this.expansions,
    this.alignment = WrapAlignment.start,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: alignment,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final expansion in expansions)
          GameExpansionCard(
            key: ValueKey('owned-expansion-$baseId-${expansion.id}'),
            expansion: expansion,
            label: shortExpansionName(expansion.name, baseName),
            owned: true,
            onTap: () => context.push(r.Router.gameDetailPath(expansion)),
          ),
      ],
    );
  }
}

/// A titled section under a single game - "Expansions you own · N" over an
/// [OwnedExpansionsStrip] - for pages showing one game, such as the random
/// pick. Renders nothing when [expansions] is empty.
class OwnedExpansionsSection extends StatelessWidget {
  final Game baseGame;
  final List<Game> expansions;

  const OwnedExpansionsSection({
    super.key,
    required this.baseGame,
    required this.expansions,
  });

  @override
  Widget build(BuildContext context) {
    if (expansions.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final stretched = stretchedPlayerRange(baseGame, expansions);
    return Padding(
      key: const ValueKey('owned-expansions'),
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Text(
            'Expansions you own · ${expansions.length}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          if (stretched != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Seats ${playerRangeLabel(stretched, suffix: ' players')} '
                'with them',
                key: const ValueKey('owned-expansions-seats'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 8),
          OwnedExpansionsStrip(
            baseId: baseGame.id,
            baseName: baseGame.name,
            expansions: expansions,
            alignment: WrapAlignment.center,
          ),
        ],
      ),
    );
  }
}

/// A small "N expansions" toggle for a game's row in a list, with a chevron
/// showing whether its [OwnedExpansionsStrip] is [unfolded] beneath.
class ExpansionsFoldToggle extends StatelessWidget {
  final int count;
  final bool unfolded;
  final VoidCallback onTap;

  const ExpansionsFoldToggle({
    super.key,
    required this.count,
    required this.unfolded,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.extension, size: 11, color: color),
            const SizedBox(width: 2),
            Text(
              count == 1 ? '1 expansion' : '$count expansions',
              style: TextStyle(fontSize: 10, color: color),
            ),
            Icon(
              unfolded ? Icons.expand_less : Icons.expand_more,
              size: 14,
              color: color,
            ),
          ],
        ),
      ),
    );
  }
}

/// The tinted band under a list row that holds its unfolded
/// [OwnedExpansionsStrip], indented to line up past the row's thumbnail.
class UnfoldedExpansions extends StatelessWidget {
  final int baseId;
  final String baseName;
  final List<Game> expansions;

  const UnfoldedExpansions({
    super.key,
    required this.baseId,
    required this.baseName,
    required this.expansions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(56, 8, 8, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withAlpha(14),
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: OwnedExpansionsStrip(
        baseId: baseId,
        baseName: baseName,
        expansions: expansions,
      ),
    );
  }
}

/// The fold state a list page keeps for its rows' owned expansions: which
/// rows are unfolded, the [ExpansionsFoldToggle] for a row, and the row with
/// its [UnfoldedExpansions] band beneath when unfolded. The state lives in
/// the page, not the row, so a row scrolled away and back keeps its fold.
/// Keys start with [expansionsKeyPrefix]: `<prefix>-expansions-toggle-<id>`
/// for the toggle and `<prefix>-expansions-<id>` for the band.
mixin FoldedExpansions<T extends StatefulWidget> on State<T> {
  final Set<int> _unfolded = {};

  String get expansionsKeyPrefix;

  /// The toggle that folds and unfolds the expansions of [baseId].
  Widget expansionsFoldToggle(int baseId, int count) => ExpansionsFoldToggle(
    key: ValueKey('$expansionsKeyPrefix-expansions-toggle-$baseId'),
    count: count,
    unfolded: _unfolded.contains(baseId),
    onTap: () => setState(() {
      if (!_unfolded.remove(baseId)) _unfolded.add(baseId);
    }),
  );

  /// [row] with [expansions] beneath it when the row is unfolded.
  Widget withUnfoldedExpansions(
    Widget row, {
    required int baseId,
    required String baseName,
    required List<Game> expansions,
  }) {
    if (expansions.isEmpty || !_unfolded.contains(baseId)) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        UnfoldedExpansions(
          key: ValueKey('$expansionsKeyPrefix-expansions-$baseId'),
          baseId: baseId,
          baseName: baseName,
          expansions: expansions,
        ),
      ],
    );
  }
}
