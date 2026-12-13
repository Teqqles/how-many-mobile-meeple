import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app_common.dart';
import '../app_page.dart';
import '../components/disclaimer_text.dart';
import '../components/feature_drawer.dart';
import '../components/lazy_game_thumbnail.dart';
import '../components/list_empty_state.dart';
import '../how_many_meeple_app_bar.dart';
import '../model/model.dart';
import '../platform/router.dart' as r;
import 'bg_stats.dart';
import 'bg_stats_logging.dart';
import 'link_opener.dart';
import 'play_date_format.dart';
import 'play_log_entry.dart';
import 'play_log_service.dart';
import 'shared_play.dart';

/// A play a friend shared, to add to the user's own history or, on a phone or
/// tablet, to BG Stats. Nothing is saved until they ask.
class SharedPlayPage extends StatefulWidget {
  /// The play as the link carries it, see [sharedPlayFrom].
  final String? data;

  final LinkOpener openLink;

  const SharedPlayPage({
    super.key,
    required this.data,
    this.openLink = openOutsideApp,
  });

  @override
  State<SharedPlayPage> createState() => _SharedPlayPageState();
}

class _SharedPlayPageState extends State<SharedPlayPage> with AppPage {
  late final PlayLogEntry? _entry = sharedPlayFrom(widget.data);
  PlayLogService? _service;

  /// Which player the user says they are, by place in the list.
  int? _self;

  @override
  void initState() {
    super.initState();
    _loadService();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppModel.of(context, listen: false).ensureLoaded();
    });
  }

  Future<void> _loadService() async {
    final service = await PlayLogService.instance();
    if (mounted) setState(() => _service = service);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        'Shared Play',
        context: context,
        helpSection: 'play-log',
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const AppFooter(),
      body: switch ((_entry, _service)) {
        (null, _) => const ListEmptyState(
          icon: Icons.link_off,
          title: "This link doesn't work",
          description:
              'Part of it may be missing. Ask your friend to share the play '
              'again.',
        ),
        (_, null) => const Center(child: CircularProgressIndicator()),
        (final entry?, final service?) => _buildPlay(context, entry, service),
      },
    );
  }

  Widget _buildPlay(
    BuildContext context,
    PlayLogEntry entry,
    PlayLogService service,
  ) {
    final model = AppModel.of(context);
    final saved =
        service.entries.any((e) => e.id == entry.id) ||
        model.bggPlays.any((p) => bggPlayEntryId(p.play.playId) == entry.id);
    final isSelf = model.primaryPlayerMatcher;
    // Friends rarely write someone's name as BGG has it.
    final asksWhichIsSelf =
        !saved &&
        model.primaryPlayerName != null &&
        entry.players.isNotEmpty &&
        !entry.players.any((player) => player.isUser(isSelf));
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildGame(context, entry),
            if (entry.players.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (final player in entry.players) _buildPlayer(context, player),
            ],
            if (asksWhichIsSelf) ...[
              const SizedBox(height: 16),
              _buildSelfPicker(context, entry),
            ],
            const SizedBox(height: 24),
            ..._buildActions(context, entry, service, saved: saved),
          ],
        ),
      ),
    );
  }

  Widget _buildGame(BuildContext context, PlayLogEntry entry) => Row(
    children: [
      LazyGameThumbnail(gameId: entry.gameId, thumbnail: null, size: 72),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              [
                PlayDateFormat.absolute(entry.playedAt),
                if (entry.minutes case final minutes?)
                  AppCommon.minutesToTime(minutes),
                ?entry.location,
              ].join(' · '),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _buildPlayer(BuildContext context, PlayerResult player) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(player.won ? '${player.name} 🏆' : player.name)),
        if (player.score case final score?)
          Text('$score', style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  Widget _buildSelfPicker(BuildContext context, PlayLogEntry entry) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Which one is you?', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, player) in entry.players.indexed)
            ChoiceChip(
              label: Text(player.name),
              selected: _self == index,
              onSelected: (selected) =>
                  setState(() => _self = selected ? index : null),
            ),
        ],
      ),
    ],
  );

  List<Widget> _buildActions(
    BuildContext context,
    PlayLogEntry entry,
    PlayLogService service, {
    required bool saved,
  }) {
    final save = saved
        ? (
            icon: const Icon(Icons.history),
            label: const Text('Already in your play history'),
            onPressed: () => context.pushReplacement(r.Router.playLogRoute),
          )
        : (
            icon: const Icon(Icons.add),
            label: const Text('Add to my plays'),
            onPressed: () => _save(entry, service),
          );
    final bgStats = (
      icon: Image.asset(
        'lib/images/bg_stats_icon.png',
        width: 20,
        height: 20,
        errorBuilder: (_, _, _) => const Icon(Icons.send_outlined),
      ),
      label: const Text('Add to BG Stats'),
      onPressed: () => widget.openLink(bgStatsLink(entry)),
    );
    // Whichever the user logs plays in comes first.
    final (first, second) = BgStatsLogging.instance.enabled
        ? (bgStats, save)
        : (save, canPostToBgStats ? bgStats : null);
    return [
      FilledButton.icon(
        icon: first.icon,
        label: first.label,
        onPressed: first.onPressed,
      ),
      if (second != null) ...[
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: second.icon,
          label: second.label,
          onPressed: second.onPressed,
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    ];
  }

  void _save(PlayLogEntry entry, PlayLogService service) {
    final self = _self;
    final model = AppModel.of(context, listen: false);
    final name = model.primaryPlayerName;
    service.logPlay(
      self == null || name == null
          ? entry
          : entry.withPlayers([
              for (final (index, player) in entry.players.indexed)
                index == self
                    ? player.copyWith(name: name, username: model.primaryPlayer)
                    : player,
            ]),
    );
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Added a play of ${entry.name}')));
    context.pushReplacement(r.Router.playLogRoute);
  }
}
