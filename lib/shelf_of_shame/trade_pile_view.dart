import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/owned_expansions_strip.dart';
import 'package:how_many_mobile_meeple/components/page_loading.dart';
import 'package:how_many_mobile_meeple/favourites/favourite_game.dart';
import 'package:how_many_mobile_meeple/favourites/kept_games_service.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/games.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/trade_pile.dart';
import 'package:how_many_mobile_meeple/theme_extensions.dart';

import 'shelf_banner.dart';
import 'shelf_game_tile.dart';
import 'shelf_message.dart';

/// The primary player's games that might be worth trading, each with why
/// (see [tradePile]), and those they chose to keep folded away at the end.
class TradePileView extends StatefulWidget {
  final Games collection;
  final AppModel model;

  const TradePileView({
    super.key,
    required this.collection,
    required this.model,
  });

  @override
  State<TradePileView> createState() => _TradePileViewState();
}

class _TradePileViewState extends State<TradePileView>
    with FoldedExpansions<TradePileView> {
  @override
  String get expansionsKeyPrefix => 'trade';

  KeptGamesService? _kept;
  bool _showKept = false;

  List<TradeCandidate> _pile = const [];
  Object? _pileKey;

  @override
  void initState() {
    super.initState();
    KeptGamesService.instance().then((service) {
      if (!mounted) return;
      service.addListener(_onKeptChanged);
      setState(() => _kept = service);
    });
  }

  @override
  void dispose() {
    _kept?.removeListener(_onKeptChanged);
    super.dispose();
  }

  void _onKeptChanged() => setState(() {});

  /// Everything the rules suggest, kept or not. Worked out again only when
  /// what it's based on changes: the page rebuilds far more often.
  List<TradeCandidate> _suggestions() {
    final model = widget.model;
    final now = DateTime.now();
    final key = (
      widget.collection,
      model.allPlays,
      model.playsData,
      model.ownedExpansionsByBase,
      DateTime(now.year, now.month, now.day),
    );
    if (key != _pileKey) {
      _pile = tradePile(
        collection: widget.collection.games,
        plays: model.allPlays,
        playCount: model.getPlayCount,
        expansionsFor: model.ownedExpansionsFor,
        now: now,
      );
      _pileKey = key;
    }
    return _pile;
  }

  void _keep(KeptGamesService service, Game game) {
    service.toggle(
      FavouriteGame(id: game.id, name: game.name, thumbnail: game.thumbnail),
    );
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Keeping ${game.name}'),
          behavior: SnackBarBehavior.floating,
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => service.remove(game.id),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // A game played on BGG but not here yet would look unplayed.
    if (!widget.model.playsComplete) {
      return const PageLoading(
        child: ShelfMessage(
          icon: SizedBox.square(
            dimension: 48,
            child: CircularProgressIndicator(),
          ),
          title: 'Still fetching your plays',
          body:
              'BoardGameGeek is sending your play history in parts. Your trade '
              'pile shows once it has all arrived, so games you have played '
              'are not listed by mistake.',
        ),
      );
    }
    final service = _kept;
    if (service == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final keptIds = {for (final game in service.games) game.id};
    final toTrade = <TradeCandidate>[];
    final kept = <TradeCandidate>[];
    for (final candidate in _suggestions()) {
      (keptIds.contains(candidate.game.id) ? kept : toTrade).add(candidate);
    }

    return Column(
      children: [
        if (toTrade.isNotEmpty)
          ShelfBanner(
            label:
                '${widget.model.primaryPlayer} • '
                '${toTrade.length} to consider trading',
          ),
        Expanded(
          child: CustomScrollView(
            slivers: [
              if (toTrade.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: ShelfMessage(
                    icon: Icon(
                      Icons.shelves,
                      size: 64,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    title: 'Nothing to trade',
                    body: "Everything's earning its place.",
                  ),
                )
              else
                SliverList.builder(
                  itemCount: toTrade.length,
                  itemBuilder: (context, index) =>
                      _buildCandidate(service, toTrade[index], index),
                ),
              if (kept.isNotEmpty) ...[
                SliverToBoxAdapter(child: _buildKeptHeader(kept.length)),
                if (_showKept)
                  SliverList.builder(
                    itemCount: kept.length,
                    itemBuilder: (context, index) =>
                        _buildKept(service, kept[index].game),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCandidate(
    KeptGamesService service,
    TradeCandidate candidate,
    int index,
  ) {
    final game = candidate.game;
    final expansions = widget.model.ownedExpansionsFor(game.id);
    return withUnfoldedExpansions(
      ShelfGameTile(
        key: ValueKey('trade-${game.id}'),
        game: game,
        index: index,
        details: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                _ReasonChip(candidate.idleLabel, strong: true),
                for (final reason in candidate.reasons) _ReasonChip(reason),
              ],
            ),
          ),
          if (expansions.isNotEmpty)
            expansionsFoldToggle(game.id, expansions.length),
        ],
        trailing: OutlinedButton(
          key: ValueKey('trade-keep-${game.id}'),
          style: _outlined(context),
          onPressed: () => _keep(service, game),
          child: const Text('Keep it'),
        ),
      ),
      baseId: game.id,
      baseName: game.name,
      expansions: expansions,
    );
  }

  /// The default border is white on white in the light theme, and the default
  /// label too dim to read in the dark one.
  ButtonStyle _outlined(BuildContext context) {
    final theme = Theme.of(context);
    return OutlinedButton.styleFrom(
      foregroundColor: theme.colorScheme.onSurface,
      side: BorderSide(color: theme.linkColor),
    );
  }

  Widget _buildKeptHeader(int count) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.onSurface.withAlpha(14),
      shape: Border.symmetric(
        horizontal: BorderSide(color: theme.dividerColor),
      ),
      child: ListTile(
        key: const ValueKey('trade-kept-header'),
        title: Text("Games you're keeping ($count)"),
        trailing: Icon(_showKept ? Icons.expand_less : Icons.expand_more),
        onTap: () => setState(() => _showKept = !_showKept),
      ),
    );
  }

  Widget _buildKept(KeptGamesService service, Game game) {
    return Material(
      color: Theme.of(context).colorScheme.onSurface.withAlpha(14),
      child: ListTile(
        leading: ShelfThumbnail(url: game.thumbnail),
        title: Text(game.name),
        trailing: OutlinedButton(
          key: ValueKey('trade-put-back-${game.id}'),
          style: _outlined(context),
          onPressed: () => service.remove(game.id),
          child: const Text('Put back'),
        ),
      ),
    );
  }
}

/// One reason a game is on the trade pile. [strong] marks how long it has
/// gone unplayed, the reason they all share.
class _ReasonChip extends StatelessWidget {
  final String label;
  final bool strong;

  const _ReasonChip(this.label, {this.strong = false});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = strong ? scheme.error : scheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        border: Border.all(color: color.withAlpha(90)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
  }
}
