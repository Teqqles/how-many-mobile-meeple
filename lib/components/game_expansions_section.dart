import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/components/game_expansion_card.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/services/service_locator.dart';
import 'package:provider/provider.dart';

/// Every expansion of [baseGame], as compact cards: the primary player's owned
/// ones first with a tick, then the rest by name. The first [initialCount]
/// show, the rest behind a "+N more" toggle. [currentId] outlines the
/// expansion whose page this is. Hidden while loading, on error, and when the
/// game has no expansions.
class GameExpansionsSection extends StatefulWidget {
  static const int initialCount = 12;

  final Game baseGame;
  final int? currentId;

  const GameExpansionsSection({
    super.key,
    required this.baseGame,
    this.currentId,
  });

  @override
  State<GameExpansionsSection> createState() => _GameExpansionsSectionState();
}

class _GameExpansionsSectionState extends State<GameExpansionsSection> {
  Future<List<Game>>? _future;
  bool _showAll = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= context.expansionsFetcher.fetchExpansions(widget.baseGame.id);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Game>>(
      future: _future,
      builder: (context, snapshot) {
        final expansions = snapshot.data;
        if (expansions == null || expansions.isEmpty) {
          return const SizedBox.shrink();
        }
        // Listen, so ticks appear once the primary player's collection loads.
        final owned = Provider.of<AppModel>(context).ownedExpansionIds;
        return _buildSection(context, _ownedFirst(expansions, owned), owned);
      },
    );
  }

  /// Owned expansions first; each group keeps the API's by-name order.
  List<Game> _ownedFirst(List<Game> expansions, Set<int> owned) => [
    ...expansions.where((e) => owned.contains(e.id)),
    ...expansions.where((e) => !owned.contains(e.id)),
  ];

  Widget _buildSection(
    BuildContext context,
    List<Game> expansions,
    Set<int> owned,
  ) {
    final theme = Theme.of(context);
    final ownedCount = expansions.where((e) => owned.contains(e.id)).length;
    final hidden = expansions.length - GameExpansionsSection.initialCount;
    final shown = _showAll || hidden <= 0
        ? expansions
        : expansions.take(GameExpansionsSection.initialCount).toList();
    final isExpansionPage = widget.currentId != null;

    return Padding(
      key: const ValueKey('game-expansions'),
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Text(
            isExpansionPage
                ? 'Expansions for ${widget.baseGame.name}'
                : 'Expansions',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            textAlign: TextAlign.center,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Text(
              ownedCount > 0
                  ? '${expansions.length} in all · you own $ownedCount'
                  : '${expansions.length} in all',
              key: const ValueKey('game-expansions-count'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final expansion in shown)
                GameExpansionCard(
                  key: ValueKey('game-expansion-${expansion.id}'),
                  expansion: expansion,
                  label: shortExpansionName(
                    expansion.name,
                    widget.baseGame.name,
                  ),
                  owned: owned.contains(expansion.id),
                  current: expansion.id == widget.currentId,
                  onTap: expansion.id == widget.currentId
                      ? null
                      : () => context.push(r.Router.gameDetailPath(expansion)),
                ),
            ],
          ),
          if (hidden > 0)
            TextButton(
              key: const ValueKey('game-expansions-more'),
              onPressed: () => setState(() => _showAll = !_showAll),
              child: Text(_showAll ? 'Show fewer' : '+$hidden more'),
            ),
        ],
      ),
    );
  }
}
