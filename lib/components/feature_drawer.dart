import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/components/quick_pick_sheet.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/play_features.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/play_log/log_play.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_game.dart';
import 'package:how_many_mobile_meeple/recently_viewed/recently_viewed_service.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review.dart';
import 'package:how_many_mobile_meeple/app_common.dart';

class FeatureDrawer extends StatelessWidget {
  const FeatureDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppModel>(
      builder: (context, model, child) {
        final hasSources = model.items.itemList.isNotEmpty;
        final hasCollection = model.items.itemList.any(
          (item) => item.itemType == ItemType.collection,
        );
        // The primary player's collection: Shelf of Shame or My Collection.
        Widget collectionItem() => _buildItem(
          context,
          icon: Icons.shelves,
          label: PlayFeatures.shelfTitle(model.showPlayFeatures),
          enabled: hasCollection,
          disabledMessage: 'Add a BGG collection first',
          onTap: () {
            Navigator.of(context).pop();
            final username = model.primaryPlayer ?? '';
            context.push(
              '${r.Router.shelfOfShameRoute}/${Uri.encodeComponent(username)}',
            );
          },
        );

        return Drawer(
          child: SafeArea(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _buildHeader(context),
                _buildSectionTitle(context, 'Play'),
                _buildItem(
                  context,
                  icon: Icons.check_circle_outline,
                  label: 'Log a Play',
                  onTap: () {
                    // The drawer is gone once it closes, so the sheets open
                    // from its navigator instead.
                    final navigator = Navigator.of(context)..pop();
                    pickGameAndLogPlay(navigator.context);
                  },
                ),
                _buildItem(
                  context,
                  icon: Icons.bolt,
                  label: 'Quick Pick',
                  enabled: hasSources,
                  onTap: () {
                    Navigator.of(context).pop();
                    QuickPickSheet.show(context, from: EntryPoint.drawer);
                  },
                ),
                _buildItem(
                  context,
                  icon: Icons.casino,
                  label: 'Random Game',
                  enabled: hasSources,
                  onTap: () {
                    context.analytics.randomRolled(EntryPoint.drawer);
                    Navigator.of(context).pop();
                    final location = r.Router.encodeLocation(
                      r.Router.randomRoute,
                      model,
                    );
                    model.pageRefreshed = true;
                    context.pushReplacement(location);
                  },
                ),
                _buildItem(
                  context,
                  icon: Icons.format_list_numbered,
                  label: 'View List',
                  enabled: hasSources,
                  onTap: () {
                    Navigator.of(context).pop();
                    final location = r.Router.encodeLocation(
                      r.Router.listRoute,
                      model,
                    );
                    model.pageRefreshed = true;
                    context.pushReplacement(location);
                  },
                ),
                const Divider(),
                _buildSectionTitle(context, 'Discover'),
                // With play features it's a shelf to discover; without, the
                // plain collection sits with the user's own games below.
                if (model.showPlayFeatures) collectionItem(),
                _buildItem(
                  context,
                  icon: Icons.insights,
                  label: 'Collection Insights',
                  enabled: hasCollection,
                  disabledMessage: 'Add a BGG collection first',
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push(r.Router.insightsRoute);
                  },
                ),
                _buildItem(
                  context,
                  icon: Icons.local_cafe,
                  label: 'BG Cafe',
                  onTap: () {
                    Navigator.of(context).pop();
                    context.go(r.Router.cafeRoute);
                  },
                ),
                if (YearInReview.reviewableYears(
                  model.allPlays,
                  DateTime.now(),
                  ownedGames: model.ownedGames,
                ).isNotEmpty)
                  _buildItem(
                    context,
                    icon: Icons.auto_awesome,
                    label: 'Year in Review',
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(
                        r.Router.yearInReviewPath(
                          username: model.primaryPlayer,
                        ),
                      );
                    },
                  ),
                const Divider(),
                _buildSectionTitle(context, 'My Games'),
                if (!model.showPlayFeatures) collectionItem(),
                _buildItem(
                  context,
                  icon: Icons.favorite,
                  label: 'Favourites',
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push(r.Router.favouritesRoute);
                  },
                ),
                if (model.showPlayFeatures)
                  _buildItem(
                    context,
                    icon: Icons.history,
                    label: 'Play History',
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(r.Router.playLogRoute);
                    },
                  ),
                _buildItem(
                  context,
                  icon: Icons.visibility_off,
                  label: 'Ignored Games',
                  onTap: () {
                    Navigator.of(context).pop();
                    context.push(r.Router.ignoredRoute);
                  },
                ),
                _buildItem(
                  context,
                  icon: Icons.newspaper,
                  label: 'Board Game News',
                  onTap: () {
                    Navigator.of(context).pop();
                    launchUrl(
                      Uri.parse('https://www.boardgamenews.co.uk/'),
                      mode: LaunchMode.externalApplication,
                    );
                  },
                ),
                _buildRecentlyViewed(context),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Inline list of the last few games the user opened. Hidden entirely until
  /// there is at least one, and kept in sync with the service so a game viewed
  /// in this session appears without reopening the drawer.
  Widget _buildRecentlyViewed(BuildContext context) {
    return FutureBuilder<RecentlyViewedService>(
      future: RecentlyViewedService.instance(),
      builder: (context, snapshot) {
        final service = snapshot.data;
        if (service == null) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: service,
          builder: (context, _) {
            final games = service.games;
            if (games.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Divider(),
                _buildSectionTitle(context, 'Recently Viewed'),
                ...games.map((game) => _buildRecentlyViewedTile(context, game)),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildRecentlyViewedTile(
    BuildContext context,
    RecentlyViewedGame game,
  ) {
    final thumbnail = game.thumbnail;
    return ListTile(
      dense: true,
      leading: (thumbnail != null && thumbnail.isNotEmpty)
          ? SizedBox(
              width: 32,
              height: 32,
              child: Image.network(
                thumbnail,
                fit: BoxFit.cover,
                errorBuilder: (context, _, __) =>
                    const Icon(Icons.casino, size: 20),
              ),
            )
          : const Icon(Icons.casino, size: 20),
      title: Text(
        game.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      onTap: () {
        Navigator.of(context).pop();
        context.push('${r.Router.gameDetailRoute}/${game.id}');
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      height: 80.0,
      child: DrawerHeader(
        padding: const EdgeInsets.only(left: 16),
        margin: EdgeInsets.zero,
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
        child: Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () {
              Navigator.of(context).pop();
              context.go(r.Router.homeRoute);
            },
            child: Text(
              AppCommon.appTitle,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, top: 12, bottom: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool enabled = true,
    String disabledMessage = 'Add a source first',
  }) {
    return ListTile(
      dense: true,
      leading: Icon(
        icon,
        size: 20,
        color: enabled
            ? null
            : Theme.of(context).colorScheme.onSurface.withAlpha(100),
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          color: enabled
              ? null
              : Theme.of(context).colorScheme.onSurface.withAlpha(100),
        ),
      ),
      onTap: enabled
          ? onTap
          : () {
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(disabledMessage),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
    );
  }
}
