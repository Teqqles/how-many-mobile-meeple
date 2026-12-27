import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/components/app_bottom_bar.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/insights_charts.dart';
import 'package:how_many_mobile_meeple/components/list_empty_state.dart';
import 'package:how_many_mobile_meeple/components/loading_screen.dart';
import 'package:how_many_mobile_meeple/components/page_loading.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/collection_analytics.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/owned_expansions.dart';
import 'package:how_many_mobile_meeple/model/play_insights.dart';

import 'package:how_many_mobile_meeple/year_in_review/year_in_review_banner.dart';

import 'play_calendar.dart';

/// A dashboard summarising the primary player's collection from the analytics
/// endpoint. Reads [AppModel.collectionAnalytics] reactively: a loading screen
/// while the player's plays load, then a soft empty state, not an error, until
/// data arrives.
class CollectionInsightsPage extends StatefulWidget {
  const CollectionInsightsPage({super.key});

  @override
  State<CollectionInsightsPage> createState() => _CollectionInsightsPageState();
}

class _CollectionInsightsPageState extends State<CollectionInsightsPage>
    with AppPage {
  @override
  void initState() {
    super.initState();
    // Analytics are owned by the model (with retry), loaded with the plays. On
    // a refresh or a direct link, whose they are has to be loaded first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppModel.of(context, listen: false);
      if (model.hasLoadedPersistedData) {
        model.loadPlays();
      } else {
        model.ensureLoaded();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        'Collection Insights',
        context: context,
        helpSection: 'collection-insights',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const AppBottomBar(),
      body: Consumer<AppModel>(
        builder: (context, model, child) {
          final analytics = model.collectionAnalytics;
          if (analytics == null || !analytics.hasData) {
            final loading =
                !model.hasLoadedPersistedData ||
                (model.primaryPlayer != null && !model.playsLoaded);
            return loading
                ? const LoadingScreen(message: 'Getting your insights ready')
                : _buildEmptyState(context);
          }
          return _buildDashboard(model, analytics);
        },
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return const PageLoading(
      child: ListEmptyState(
        icon: Icons.insights,
        title: 'Insights are on their way',
        description:
            'Your collection dashboard will appear here once we\'ve '
            'analysed your games. Add a BGG collection in Step 1 if you '
            'haven\'t yet.',
      ),
    );
  }

  Widget _buildDashboard(AppModel model, CollectionAnalytics analytics) {
    final sections = <Widget>[];

    // Play metrics only with play features (see AppModel.showPlayFeatures).
    final stats = (model.showPlayCounts && model.collectionGameIds.isNotEmpty)
        ? PlayInsights.from(
            collectionGameIds: model.collectionGameIds,
            playsData: model.playsData,
            playCount: model.getPlayCount,
            now: DateTime.now(),
          )
        : null;

    final summary = analytics.summary;
    if (summary != null) {
      sections.add(
        _Section(
          title: 'Overview',
          child: InsightsSummaryGrid(
            summary: summary,
            backlogPlayed: stats?.playedGames,
            backlogUnplayed: stats?.unplayedGames,
            backlogTotal: stats?.totalGames,
          ),
        ),
      );
    } else if (stats != null) {
      sections.add(
        _Section(
          title: 'Overview',
          child: SplitDonut(
            primaryValue: stats.playedGames,
            primaryLabel: 'Played',
            secondaryValue: stats.unplayedGames,
            secondaryLabel: 'Unplayed',
            total: stats.totalGames,
            centerLabel: 'Backlog',
          ),
        ),
      );
    }

    if (analytics.complexityDistribution.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Complexity',
          child: HorizontalBarChart(
            data: _bucketData(analytics.complexityDistribution),
          ),
        ),
      );
    }

    if (analytics.playtimeDistribution.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Play Time',
          child: HorizontalBarChart(
            data: _bucketData(analytics.playtimeDistribution),
          ),
        ),
      );
    }

    if (analytics.playerCountCoverage.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Player Counts',
          subtitle:
              'Best/recommended (solid) within supported (shaded), '
              'by player count',
          child: PlayerCoverageChart(coverage: analytics.playerCountCoverage),
        ),
      );
    }

    if (analytics.topMechanics.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Top Mechanics',
          child: MechanicChips(
            data: [
              for (final m in analytics.topMechanics)
                BarDatum(label: m.name, value: m.count),
            ],
          ),
        ),
      );
    }

    _addExpansionsSection(model, sections);

    if (stats != null) _addPlaySections(model, stats, sections);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [const YearInReviewBanner(), ...sections],
    );
  }

  void _addPlaySections(
    AppModel model,
    PlayInsights stats,
    List<Widget> sections,
  ) {
    if (stats.hasPlays) {
      sections.add(
        _Section(
          title: 'Play Activity',
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              StatTile(label: 'Total Plays', value: '${stats.totalPlays}'),
              if (stats.totalMinutes > 0)
                StatTile(
                  label: 'Hours Played',
                  value: '${(stats.totalMinutes / 60).round()}',
                ),
              StatTile(
                label: 'Played this Year',
                value: '${stats.playsThisYear}',
              ),
              StatTile(label: 'Played Once', value: '${stats.playedOnce}'),
              StatTile(label: 'Repeated', value: '${stats.playedRepeatedly}'),
            ],
          ),
        ),
      );
    }

    final plays = model.allPlays;
    if (plays.any((play) => play.date != null)) {
      sections.add(
        _Section(
          key: const ValueKey('insights-play-calendar'),
          title: 'Play Calendar',
          subtitle: 'Days you played, from BGG and logged here',
          child: PlayCalendar(plays: plays, now: DateTime.now()),
        ),
      );
    }

    if (stats.mostPlayed.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Most Played',
          child: MechanicChips(
            data: [
              for (final m in stats.mostPlayed)
                BarDatum(label: m.name, value: m.plays),
            ],
          ),
        ),
      );
    }

    if (stats.playsPerYear.isNotEmpty) {
      sections.add(
        _Section(
          title: 'Plays Per Year',
          child: PlaysPerYearChart(
            data: [
              for (final y in stats.playsPerYear)
                YearPlaysDatum(
                  label: '${y.year}',
                  total: y.plays,
                  collection: y.collectionPlays,
                ),
            ],
          ),
        ),
      );
    }
  }

  /// How many expansions the primary player owns, across how many games,
  /// how many of those games are still unplayed, and the most expanded.
  /// Absent when they own none.
  void _addExpansionsSection(AppModel model, List<Widget> sections) {
    final byBase = model.ownedExpansionsByBase;
    if (model.ownedExpansionIds.isEmpty) return;
    final mostExpanded = mostExpandedGames(byBase, model.collectionGameNames);
    final unplayedExpanded = model.showPlayCounts
        ? byBase.keys
              .where((id) => model.isInCollection(id) && model.isUnplayed(id))
              .length
        : null;
    sections.add(
      _Section(
        key: const ValueKey('insights-expansions'),
        title: 'Expansions',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                StatTile(
                  label: 'Expansions Owned',
                  value: '${model.ownedExpansionIds.length}',
                ),
                StatTile(label: 'Games Expanded', value: '${byBase.length}'),
                if (unplayedExpanded != null)
                  StatTile(
                    label: 'Expanded, Unplayed',
                    value: '$unplayedExpanded',
                  ),
              ],
            ),
            if (mostExpanded.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Most expanded',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              MechanicChips(
                data: [
                  for (final g in mostExpanded)
                    BarDatum(label: g.name, value: g.count),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<BarDatum> _bucketData(List<DistributionBucket> buckets) => [
    for (final b in buckets) BarDatum(label: b.name, value: b.count),
  ];
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
