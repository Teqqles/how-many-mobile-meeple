import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

import 'year_in_review.dart';

/// A way into Year in Review, for the latest reviewable year. With
/// [seasonal], shown only in season (December to mid-January), to promote
/// the year just reviewed.
class YearInReviewBanner extends StatelessWidget {
  final bool seasonal;

  /// The current time; defaults to now. For tests.
  final DateTime? now;

  /// Space around the banner when it shows.
  final EdgeInsets margin;

  const YearInReviewBanner({
    super.key,
    this.seasonal = false,
    this.margin = const EdgeInsets.only(bottom: 16),
    this.now,
  });

  @override
  Widget build(BuildContext context) {
    final today = now ?? DateTime.now();
    final model = AppModel.of(context);
    if (seasonal && !YearInReview.inSeason(today)) {
      return const SizedBox.shrink();
    }
    final years = YearInReview.reviewableYears(
      model.allPlays,
      today,
      ownedGames: model.ownedGames,
    );
    final year = years.firstOrNull;
    final fresh = year == YearInReview.seasonYear(today);
    if (year == null || (seasonal && !fresh)) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: margin,
      child: Material(
        key: const ValueKey('year-in-review-banner'),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
          ),
          child: InkWell(
            onTap: () => context.push(
              r.Router.yearInReviewPath(
                username: AppModel.of(context, listen: false).primaryPlayer,
                year: year,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome, color: scheme.onPrimary, size: 32),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your $year in board games',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: scheme.onPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        Text(
                          fresh
                              ? 'Your Year in Review is ready - take a look'
                              : 'Look back at your year of plays',
                          style: TextStyle(color: scheme.onPrimary),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onPrimary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A slim strip across the top of the home page, in season, when the year
/// it reviews has plays: takes the place of the install prompt (see
/// HomeBanner).
class YearInReviewStrip extends StatelessWidget {
  final int year;

  const YearInReviewStrip({super.key, required this.year});

  /// The year to promote [today]: the season's (see
  /// [YearInReview.seasonYear]), if it has plays or collection additions.
  static int? yearToPromote(
    List<GamePlay> plays,
    DateTime today, {
    Iterable<Game> ownedGames = const [],
  }) {
    final year = YearInReview.seasonYear(today);
    return year != null &&
            YearInReview.reviewableYears(
              plays,
              today,
              ownedGames: ownedGames,
            ).contains(year)
        ? year
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('year-in-review-strip'),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [scheme.primary, scheme.tertiary]),
        ),
        child: InkWell(
          onTap: () => context.push(
            r.Router.yearInReviewPath(
              username: AppModel.of(context, listen: false).primaryPlayer,
              year: year,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.auto_awesome, size: 20, color: scheme.onPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your $year in board games is ready',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onPrimary),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'See it',
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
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
