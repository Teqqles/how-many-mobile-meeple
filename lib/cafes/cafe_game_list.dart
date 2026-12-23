import 'package:flutter/material.dart';

import '../app_common.dart';
import '../components/game_thumbnail.dart';
import '../components/rating_badge.dart';
import '../model/game.dart';
import '../model/owned_expansions.dart';
import '../screen_tools.dart';
import 'cafe_game_sort.dart';

/// A cafe's games in columns, each heading sorting by its column.
class CafeGameList extends StatelessWidget with ScreenTools {
  final List<Game> games;
  final CafeGameSort sort;
  final ValueChanged<CafeGameField> onSort;
  final ValueChanged<Game> onOpen;

  CafeGameList({
    super.key,
    required this.games,
    required this.sort,
    required this.onSort,
    required this.onOpen,
  });

  static const double _thumbnailSize = 44;
  static const double _gap = 8;
  static const Map<CafeGameField, double> _widths = {
    CafeGameField.players: 46,
    CafeGameField.maxPlaytime: 46,
    CafeGameField.weight: 42,
    CafeGameField.rating: 48,
  };

  double _width(BuildContext context, CafeGameField field) =>
      _widths[field]! * (isWideScreen(context) ? 2 : 1);

  /// Stands in for a figure BGG doesn't have.
  static const String _unknown = '-';

  @override
  Widget build(BuildContext context) {
    final sorted = sort.apply(games);
    return Column(
      children: [
        _buildHeadings(context),
        Expanded(
          child: ListView.builder(
            itemCount: sorted.length,
            itemBuilder: (context, index) =>
                _buildGame(context, sorted[index], shaded: index.isOdd),
          ),
        ),
      ],
    );
  }

  Widget _buildHeadings(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: _gap),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
    ),
    child: Row(
      children: [
        const SizedBox(width: _thumbnailSize + _gap),
        Expanded(
          child: _heading(
            context,
            CafeGameField.name,
            tooltip: 'Sort by name',
            label: const Text(
              'Name',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            alignment: MainAxisAlignment.start,
          ),
        ),
        for (final (field, icon, tooltip) in const [
          (CafeGameField.players, Icons.people, 'Sort by players'),
          (CafeGameField.maxPlaytime, Icons.timer, 'Sort by time'),
          (CafeGameField.weight, Icons.fitness_center, 'Sort by difficulty'),
          (CafeGameField.rating, Icons.star, 'Sort by rating'),
        ])
          SizedBox(
            width: _width(context, field),
            child: _heading(
              context,
              field,
              tooltip: tooltip,
              label: Icon(icon, size: 18),
            ),
          ),
      ],
    ),
  );

  Widget _heading(
    BuildContext context,
    CafeGameField field, {
    required String tooltip,
    required Widget label,
    MainAxisAlignment alignment = MainAxisAlignment.center,
  }) => Tooltip(
    message: tooltip,
    child: InkWell(
      onTap: () => onSort(field),
      child: SizedBox(
        height: 48,
        child: Row(
          mainAxisAlignment: alignment,
          children: [
            label,
            if (sort.field == field)
              Icon(
                sort.ascending ? Icons.arrow_upward : Icons.arrow_downward,
                size: 12,
              ),
          ],
        ),
      ),
    ),
  );

  Widget _buildGame(BuildContext context, Game game, {required bool shaded}) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: shaded ? scheme.primary.withAlpha(8) : Colors.transparent,
      child: InkWell(
        onTap: () => onOpen(game),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: _gap, vertical: 6),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: Row(
            children: [
              GameThumbnail(thumbnail: game.thumbnail, size: _thumbnailSize),
              const SizedBox(width: _gap),
              Expanded(
                child: Text(
                  game.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _figure(
                context,
                CafeGameField.players,
                game.maxPlayers > 0
                    ? playerRangeLabel(game.playerRange, suffix: '')
                    : _unknown,
              ),
              _figure(
                context,
                CafeGameField.maxPlaytime,
                game.maxPlaytime > 0 ? _time(context, game) : _unknown,
              ),
              _figure(
                context,
                CafeGameField.weight,
                game.averageWeight > 0
                    ? game.averageWeight.toStringAsFixed(1)
                    : _unknown,
              ),
              SizedBox(
                width: _width(context, CafeGameField.rating),
                child: Center(
                  child: game.averageRating > 0
                      ? MiniRatingBadge(rating: game.averageRating, size: 34)
                      : const Text(_unknown),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Minutes alone on a phone, whose column has no room for hours beside them.
  String _time(BuildContext context, Game game) => isWideScreen(context)
      ? AppCommon.minutesToTime(game.maxPlaytime)
      : '${game.maxPlaytime}m';

  Widget _figure(BuildContext context, CafeGameField field, String text) =>
      SizedBox(
        width: _width(context, field),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(fontSize: 13),
        ),
      );
}
