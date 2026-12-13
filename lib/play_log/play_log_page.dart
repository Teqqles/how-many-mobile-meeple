import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/app_page.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/components/feature_drawer.dart';
import 'package:how_many_mobile_meeple/components/lazy_game_thumbnail.dart';
import 'package:how_many_mobile_meeple/components/list_empty_state.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_banner.dart';
import 'package:how_many_mobile_meeple/model/play_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'bg_stats.dart';
import 'link_opener.dart';
import 'log_play.dart';
import 'log_play_dialog.dart';
import 'placement.dart';
import 'play_date_format.dart';
import 'play_grid.dart';
import 'play_grid_view.dart';
import 'play_log_file.dart';
import 'play_log_entry.dart';
import 'play_log_service.dart';
import 'share_play_dialog.dart';

/// One row in the merged play history: either a locally logged play (editable)
/// or a play loaded from BGG (read-only). Plays on BGG are badged with its
/// logo, including a logged play that is there too.
class _HistoryItem {
  final PlayLogEntry? local;
  final BggPlayRecord? bgg;
  final bool onBgg;

  _HistoryItem.local(this.local, {required this.onBgg}) : bgg = null;
  _HistoryItem.bgg(this.bgg) : local = null, onBgg = true;

  bool get isBgg => bgg != null;

  int get gameId => local?.gameId ?? bgg!.gameId;

  String get name => local?.name ?? bgg!.gameName;

  String? get thumbnail => local?.thumbnail ?? bgg?.thumbnail;

  /// When it was played: null for a BGG play recorded without a date.
  DateTime? get playedOn => local?.playedAt ?? bgg!.play.date;

  /// A stable date used for sorting; BGG plays with no date sort last.
  DateTime get date => playedOn ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// This play for the thumbnail grid, with the user's place worked out by
  /// [isSelf], which tells their names from others'.
  GamePlay toGamePlay(bool Function(String) isSelf) => GamePlay(
    gameId: gameId,
    name: name,
    thumbnail: thumbnail,
    date: playedOn,
    place: placeOf([
      for (final player in local?.players ?? const <PlayerResult>[])
        (isSelf: player.isUser(isSelf), won: player.won, score: player.score),
      for (final player in bgg?.play.players ?? const <BggPlayer>[])
        (
          isSelf: isSelf(player.username) || isSelf(player.name),
          won: player.win,
          score: player.score,
        ),
    ]),
  );
}

/// Chronological history of plays, newest first.
///
/// Merges locally logged plays with individual plays loaded from BGG. Local
/// plays can be edited or removed; BGG plays are shown read-only and badged.
/// A nudge appears when a previously regular game hasn't been played in a
/// while. The app bar menu exports and imports the locally logged plays.
class PlayLogPage extends StatefulWidget {
  /// How play log files are saved and opened; defaults to the platform's.
  final PlayLogFiles? files;

  final LinkOpener openLink;

  const PlayLogPage({super.key, this.files, this.openLink = openOutsideApp});

  @override
  State<PlayLogPage> createState() => _PlayLogPageState();
}

class _PlayLogPageState extends State<PlayLogPage> with AppPage {
  /// Remembers whether the history was last shown as the thumbnail grid.
  static const String gridViewKey = 'play_log_grid_view';

  PlayLogService? _service;
  bool _gridView = false;

  @override
  void initState() {
    super.initState();
    _loadService();
    _loadGridView();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final model = AppModel.of(context, listen: false);
      if (!model.playsLoaded && model.primaryPlayer != null) {
        model.loadPlays();
      }
    });
  }

  Future<void> _loadService() async {
    final service = await PlayLogService.instance();
    service.addListener(_onChanged);
    if (mounted) setState(() => _service = service);
  }

  Future<void> _loadGridView() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(gridViewKey);
    if (saved != null && mounted) setState(() => _gridView = saved);
  }

  Future<void> _setGridView(bool grid) async {
    setState(() => _gridView = grid);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(gridViewKey, grid);
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service?.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: HowManyMeepleAppBar(
        'Play History',
        context: context,
        helpSection: 'play-log',
        actions: [if (_service != null) _buildFileMenu()],
      ),
      drawer: const FeatureDrawer(),
      endDrawer: pageDrawer(context),
      bottomNavigationBar: const PlaysLoadingIndicator(),
      body: _service == null
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(context, AppModel.of(context)),
    );
  }

  PlayLogFiles get _files => widget.files ?? PlayLogFiles.platform;

  /// Export of every play, logged here or loaded from BGG, and import of
  /// logged plays (see [PlayLogService.importJson]).
  Widget _buildFileMenu() {
    final bggPlays = AppModel.of(context).bggPlays;
    final canExport = _service!.entries.isNotEmpty || bggPlays.isNotEmpty;
    final canImport = _files.pick != null;
    return PopupMenuButton<VoidCallback>(
      key: const ValueKey('play-log-file-menu'),
      icon: const Icon(Icons.import_export, size: 20),
      tooltip: 'Export or import plays',
      onSelected: (action) => action(),
      itemBuilder: (_) => [
        PopupMenuItem(
          key: const ValueKey('play-log-export'),
          value: () => _exportPlays(bggPlays),
          enabled: canExport,
          child: const ListTile(
            leading: Icon(Icons.download),
            title: Text('Export play log'),
          ),
        ),
        if (canImport)
          PopupMenuItem(
            key: const ValueKey('play-log-import'),
            value: _importPlays,
            child: const ListTile(
              leading: Icon(Icons.upload),
              title: Text('Import play log'),
            ),
          ),
      ],
    );
  }

  Future<void> _exportPlays(List<BggPlayRecord> bggPlays) async {
    final now = DateTime.now();
    final username = AppModel.of(context, listen: false).primaryPlayer;
    await _files.save(
      PlayLogFiles.fileName(now, username: username),
      _service!.exportJson(now: now, username: username, bggPlays: bggPlays),
    );
  }

  Future<void> _importPlays() async {
    final contents = await _files.pick!();
    if (contents == null || !mounted) return;
    String message;
    try {
      final added = _service!.importJson(contents);
      message = 'Imported $added new ${added == 1 ? 'play' : 'plays'}';
    } on FormatException catch (e) {
      message = "Couldn't import: ${e.message}";
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  List<_HistoryItem> _mergedItems(AppModel model) {
    final duplicates = model.loggedIdsByBggPlayId;
    final loggedOnBgg = duplicates.values.toSet();
    final items = <_HistoryItem>[
      for (final entry in _service!.entries)
        _HistoryItem.local(entry, onBgg: loggedOnBgg.contains(entry.id)),
      for (final record in model.bggPlays)
        if (!duplicates.containsKey(record.play.playId))
          _HistoryItem.bgg(record),
    ];
    items.sort((a, b) => b.date.compareTo(a.date));
    return items;
  }

  Widget _buildBody(BuildContext context, AppModel model) {
    final items = _mergedItems(model);
    if (items.isEmpty) {
      return _buildEmptyState(context);
    }

    final nudge = _buildNudge(context, items);
    return Column(
      children: [
        const YearInReviewBanner(
          seasonal: true,
          margin: EdgeInsets.fromLTRB(12, 12, 12, 0),
        ),
        _buildToolbar(context),
        Expanded(
          child: _gridView
              ? _buildGrid(items, model, nudge)
              : _buildList(items, nudge),
        ),
      ],
    );
  }

  /// Logging a play, and the switch between the list of plays and the
  /// thumbnail grid.
  Widget _buildToolbar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Gives way to the switch on a narrow screen or with large text.
          Flexible(child: _buildLogButton(context)),
          const SizedBox(width: 8),
          _buildViewToggle(),
        ],
      ),
    );
  }

  Widget _buildLogButton(BuildContext context) => FilledButton.icon(
    key: const ValueKey('play-log-log-a-play'),
    onPressed: () => pickGameAndLogPlay(context),
    icon: const Icon(Icons.add, size: 18),
    label: const Text(
      'Log a Play',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    style: const ButtonStyle(visualDensity: VisualDensity.compact),
  );

  Widget _buildViewToggle() {
    return SegmentedButton<bool>(
      key: const ValueKey('play-log-view-toggle'),
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: const [
        ButtonSegment(
          value: false,
          icon: Icon(Icons.view_list, key: ValueKey('play-log-view-list')),
          tooltip: 'List',
        ),
        ButtonSegment(
          value: true,
          icon: Icon(Icons.grid_view, key: ValueKey('play-log-view-grid')),
          tooltip: 'Thumbnails by month',
        ),
      ],
      selected: {_gridView},
      onSelectionChanged: (selection) => _setGridView(selection.single),
    );
  }

  Widget _buildGrid(List<_HistoryItem> items, AppModel model, Widget? nudge) {
    final isSelf = model.primaryPlayerMatcher;
    return PlayGridView(
      grid: PlayGrid.from(items.map((item) => item.toGamePlay(isSelf))),
      header: nudge,
    );
  }

  Widget _buildList(List<_HistoryItem> items, Widget? nudge) {
    return ListView.builder(
      itemCount: items.length + (nudge != null ? 1 : 0),
      itemBuilder: (context, index) {
        if (nudge != null && index == 0) return nudge;
        final item = items[index - (nudge != null ? 1 : 0)];
        return _buildRow(context, item, index);
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return ListEmptyState(
      icon: Icons.history,
      title: 'No plays logged yet',
      description: 'Log your first play to start building your play history.',
      action: _buildLogButton(context),
    );
  }

  Widget _buildRow(BuildContext context, _HistoryItem item, int index) {
    // BGG plays live upstream and are shown read-only, so they aren't
    // dismissible and tapping them does nothing.
    if (item.isBgg) {
      return _buildTile(context, item, index);
    }
    final entry = item.local!;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: Theme.of(context).colorScheme.error,
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      onDismissed: (_) => _service!.remove(entry.id),
      child: _buildTile(context, item, index),
    );
  }

  /// Surfaces a game the user used to play but hasn't in 3+ months, nudging
  /// them to bring it back. Picks the neglected game with the most plays (a
  /// former regular), so recent activity on other games never suppresses it.
  Widget? _buildNudge(BuildContext context, List<_HistoryItem> items) {
    // items is sorted newest-first, so the first row seen for a game holds its
    // most recent play (why putIfAbsent below records the latest date).
    final playCounts = <int, int>{};
    final lastPlayed = <int, DateTime>{};
    final names = <int, String>{};
    for (final item in items) {
      final id = item.gameId;
      playCounts.update(id, (c) => c + 1, ifAbsent: () => 1);
      lastPlayed.putIfAbsent(id, () => item.date);
      names.putIfAbsent(id, () => item.name);
    }

    int? neglectedId;
    for (final id in playCounts.keys) {
      if (PlayDateFormat.monthsSince(lastPlayed[id]!) < 3) continue;
      if (neglectedId == null || playCounts[id]! > playCounts[neglectedId]!) {
        neglectedId = id;
      }
    }
    if (neglectedId == null) return null;

    final months = PlayDateFormat.monthsSince(lastPlayed[neglectedId]!);
    final name = names[neglectedId]!;
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lightbulb_outline,
            color: Theme.of(context).colorScheme.onTertiaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "You haven't played $name in $months months - "
              'time to bring it back to the table?',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onTertiaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(BuildContext context, _HistoryItem item, int index) {
    final isEven = index % 2 == 0;
    final thumbnail = item.thumbnail;
    final hasMoreLines = item.isBgg
        ? item.bgg!.play.players.isNotEmpty
        : item.local!.players.isNotEmpty || item.local!.comments != null;

    return Material(
      color: isEven
          ? Colors.transparent
          : Theme.of(context).colorScheme.primary.withAlpha(8),
      child: ListTile(
        leading: LazyGameThumbnail(gameId: item.gameId, thumbnail: thumbnail),
        title: Row(
          children: [
            Flexible(child: Text(item.name)),
            if (item.onBgg) ...[const SizedBox(width: 8), _bggBadge(context)],
          ],
        ),
        subtitle: Text(_buildSubtitle(item)),
        isThreeLine: hasMoreLines,
        trailing: item.isBgg ? null : _buildRowActions(context, item.local!),
        onTap: item.isBgg ? null : () => _editEntry(item.local!),
      ),
    );
  }

  Widget _buildRowActions(BuildContext context, PlayLogEntry entry) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canPostToBgStats)
          IconButton(
            key: ValueKey('post-to-bg-stats-${entry.id}'),
            icon: Image.asset(
              'lib/images/bg_stats_icon.png',
              width: 24,
              height: 24,
              errorBuilder: (_, _, _) => const Icon(Icons.send_outlined),
            ),
            tooltip: 'Post to BG Stats',
            onPressed: () =>
                widget.openLink(bgStatsLink(_withUsernames(entry))),
          ),
        // A menu, as a third button would squeeze the play on a small phone.
        PopupMenuButton<VoidCallback>(
          key: ValueKey('play-actions-${entry.id}'),
          tooltip: 'More',
          onSelected: (action) => action(),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: () =>
                  SharePlayDialog.show(this.context, _withUsernames(entry)),
              child: const ListTile(
                leading: Icon(Icons.qr_code_2),
                title: Text('Share play'),
              ),
            ),
            PopupMenuItem(
              value: () => _service!.remove(entry.id),
              child: ListTile(
                leading: Icon(
                  Icons.remove_circle_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Remove'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// [entry] with usernames learned since it was logged.
  PlayLogEntry _withUsernames(PlayLogEntry entry) =>
      entry.withUsernames(AppModel.of(context, listen: false).bggUsernameOf);

  Widget _bggBadge(BuildContext context) {
    // The BGG logo asset is a single white shape; tint it with the theme
    // colour so it reads on our light surfaces and matches the app.
    return SvgPicture.asset(
      'lib/images/bgg-logo.svg',
      height: 16,
      fit: BoxFit.contain,
      colorFilter: ColorFilter.mode(
        Theme.of(context).colorScheme.primary,
        BlendMode.srcIn,
      ),
      semanticsLabel: 'On BoardGameGeek',
    );
  }

  Future<void> _editEntry(PlayLogEntry entry) async {
    final model = AppModel.of(context, listen: false);
    final updated = await LogPlayDialog.show(
      context,
      existing: entry,
      suggestedPlayers: () => model.regularPlayerNames,
      changes: model,
      locations: _service!.locations,
      openLink: widget.openLink,
      usernameOf: model.bggUsernameOf,
    );
    if (updated != null) _service!.update(updated);
  }

  String _buildSubtitle(_HistoryItem item) {
    if (item.isBgg) {
      final play = item.bgg!.play;
      final date = play.date;
      final buffer = StringBuffer(
        date != null ? PlayDateFormat.relative(date) : 'Date unknown',
      );
      if (play.players.isNotEmpty) {
        buffer.write('\n');
        buffer.write(
          play.players
              .map((p) => _formatParticipant(p.name, p.score, p.win))
              .join(', '),
        );
      }
      return buffer.toString();
    }

    final entry = item.local!;
    final buffer = StringBuffer(
      [
        PlayDateFormat.relative(entry.playedAt),
        if (entry.minutes case final minutes?) AppCommon.minutesToTime(minutes),
        ?entry.location,
      ].join(' · '),
    );
    if (entry.players.isNotEmpty) {
      buffer.write('\n');
      buffer.write(
        entry.players
            .map((p) => _formatParticipant(p.name, p.score, p.won))
            .join(', '),
      );
    }
    if (entry.comments case final comments?) buffer.write('\n$comments');
    return buffer.toString();
  }

  String _formatParticipant(String name, int? score, bool won) {
    final parts = StringBuffer(name);
    if (score != null) parts.write(' ($score)');
    if (won) parts.write(' 🏆');
    return parts.toString();
  }
}
