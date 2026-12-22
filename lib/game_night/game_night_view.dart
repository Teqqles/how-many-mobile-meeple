import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/components/game_expansion_card.dart';
import 'package:how_many_mobile_meeple/components/platform_independent_image.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/game_sources.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/model/owned_expansions.dart';
import 'package:how_many_mobile_meeple/model/settings.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:how_many_mobile_meeple/play_log/log_play.dart';
import 'package:share_plus/share_plus.dart';

/// Recommends an evening's lineup - filler, main and backup - from a pool
/// within a time budget. Any slot can be pinned and the rest regenerated.
/// When a source owns an expansion for the main game, one is suggested too.
class GameNightView extends StatefulWidget {
  final AppModel model;
  final List<Game> pool;

  /// Expansions the sources own, each listing the base games it expands. Kept
  /// out of [pool] so they never fill a slot; one is suggested for the main.
  final List<Game> expansions;

  /// Which source each pool game came from, so a slot can show its provenance.
  final GameSources sources;
  final GameNightPlanner planner;

  GameNightView({
    super.key,
    required this.model,
    required this.pool,
    this.expansions = const [],
    this.sources = const GameSources.empty(),
    GameNightPlanner? planner,
  }) : planner = planner ?? GameNightPlanner();

  @override
  State<GameNightView> createState() => _GameNightViewState();
}

class _GameNightViewState extends State<GameNightView> {
  static const List<_DurationPreset> _presets = [
    _DurationPreset('2h', 120),
    _DurationPreset('3h', 180),
    _DurationPreset('4h', 240),
    _DurationPreset('5h', 300),
  ];

  /// How many mechanics to offer per slot, most common in the pool first.
  static const int _maxMechanicOptions = 12;

  final Map<GameNightSlot, Game> _pinned = {};
  final Map<GameNightSlot, String> _slotMechanics = {};
  GameNightLineup _lineup = const GameNightLineup();

  /// The slots whose game gets owned expansions suggested under it: the main,
  /// and the backup that stands in for it. Filler and outro are short by
  /// design, so expansions would work against them.
  static const _expandableSlots = [GameNightSlot.main, GameNightSlot.backup];

  /// Owned expansions for each expandable slot's game, tonight's suggestion
  /// first (see [GameNightPlanner.pickExpansions]). Re-drawn whenever the
  /// lineup is.
  Map<GameNightSlot, List<Game>> _expansions = const {};

  /// The slots whose expansions beyond the suggestion are shown. Collapses
  /// again on every re-plan, as the suggestion changes.
  final Set<GameNightSlot> _showAllExpansions = {};
  _PlayFilter _playFilter = _PlayFilter.all;

  /// The source shown on each filled slot's chip.
  final Map<GameNightSlot, Item> _slotSources = {};

  /// Sources baked into a restored shared link. These beat [widget.sources]
  /// while the slot holds the shared game, so every viewer sees the sender's.
  final Map<GameNightSlot, Item> _sharedSources = {};

  /// True until the recipient of a shared lineup first edits it. While set, the
  /// planner leaves the slots the sender left empty empty, so the evening is
  /// reproduced exactly rather than filled with a different game each reload.
  bool _fromSharedLineup = false;

  static const List<int> _playerCounts = [1, 2, 3, 4, 5, 6, 7, 8];

  int get _durationMinutes => widget.model.settings
      .setting(Settings.gameNightDurationMinutes.name)
      .getInt();

  /// Chosen player count, or null for "any". A value narrows the pool to games
  /// that seat that many players; null keeps the whole collection.
  int? get _playerCount {
    final setting = widget.model.settings.setting(
      Settings.gameNightPlayerCount.name,
    );
    return setting.enabled ? setting.getInt() : null;
  }

  /// Outro only matters on a long night; toggle and slot stay hidden below the
  /// planner's threshold.
  bool get _outroApplies =>
      _durationMinutes > GameNightPlanner.outroMinDurationMinutes;

  bool get _includeOutro =>
      widget.model.settings.setting(Settings.gameNightOutro.name).getBool();

  /// The pool the planner draws from: ignored games dropped, the chosen player
  /// count applied (counting the primary player's owned expansions), then the
  /// play-history filter. Player count is filtered here rather than at fetch
  /// so [widget.pool] stays whole and a shared lineup can still pin a game the
  /// count excludes (pinned games bypass this pool). The play-history filter
  /// waits for plays to load, else every game looks unplayed.
  List<Game> get _effectivePool {
    var pool = _withoutIgnored(widget.pool);
    final count = _playerCount;
    if (count != null) {
      // A game counts as seating the group with the expansions the primary
      // player owns for it, e.g. a 4-player game with its 5-6 extension.
      pool = pool
          .where(
            (g) => seatsWithExpansions(
              g,
              widget.model.ownedExpansionsFor(g.id),
              count,
            ),
          )
          .toList();
    }
    if (_playFilter == _PlayFilter.all || !widget.model.showPlayCounts) {
      return pool;
    }
    final wantPlayed = _playFilter == _PlayFilter.played;
    return pool
        .where((g) => (widget.model.getPlayCount(g.id) > 0) == wantPlayed)
        .toList();
  }

  List<Game> _withoutIgnored(List<Game> games) {
    final ignored = IgnoredGamesService.cached;
    if (ignored == null) return games;
    return games.where((g) => !ignored.contains(g.id)).toList();
  }

  /// Mechanics present in the pool, most common first, so every option matches
  /// at least one game. The game-night fetch whitelists `mechanics`.
  List<String> get _poolMechanics {
    final counts = <String, int>{};
    for (final game in widget.pool) {
      for (final mechanic in game.mechanics) {
        counts[mechanic] = (counts[mechanic] ?? 0) + 1;
      }
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return sorted.take(_maxMechanicOptions).toList();
  }

  @override
  void initState() {
    super.initState();
    _restoreSharedLineup();
    _ensureListsLoaded();
    _regenerate();
  }

  /// Ignored and favourites lists cache lazily elsewhere, so may be unloaded
  /// when Game Night opens first. Load them and re-plan, else ignored games
  /// leak in and favourites carry no weight.
  void _ensureListsLoaded() {
    if (IgnoredGamesService.cached != null &&
        FavouritesService.cached != null) {
      return;
    }
    Future.wait([IgnoredGamesService.instance(), FavouritesService.instance()])
        .then((_) {
          if (mounted) _regenerate();
        });
  }

  /// Pins the games a shared permalink carries so the recipient sees the exact
  /// lineup. The lineup is a URL-only token that the model never persists (see
  /// AppModel._storeSettings) and re-reads from the URL on every home-page mount
  /// (AppModel.applyRouteUrl), so restoring here is safe to repeat and needs no
  /// one-shot "consume" - two stacked pages, or a re-visit of the same link,
  /// each pin the identical lineup rather than racing to blank a shared setting.
  /// A game the collection no longer holds is skipped, leaving its slot to
  /// regenerate.
  void _restoreSharedLineup() {
    final setting = widget.model.settings.setting(
      Settings.gameNightLineup.name,
    );
    if (!setting.enabled) return;
    final token = setting.getString();
    if (token.isEmpty) return;

    final sources = GameNightPermalink.decodeSources(token);
    GameNightPermalink.decode(token).forEach((slot, id) {
      final game = _findInPool(id);
      if (game == null) return;
      _pinned[slot] = game;
      // The link's source is authoritative, not one re-derived per recipient.
      final source = sources[slot];
      if (source != null) _sharedSources[slot] = source;
    });
    // Hold the shared lineup exactly as sent: empty slots stay empty until the
    // recipient edits it, rather than auto-filling with a fresh game each load.
    _fromSharedLineup = true;
  }

  Game? _findInPool(int id) {
    for (final game in widget.pool) {
      if (game.id == id) return game;
    }
    return null;
  }

  Future<void> _share() async {
    final analytics = context.analytics;
    final url = r.Router.gameNightPermalink(
      widget.model,
      _lineup,
      slotSources: _slotSources,
    );
    try {
      await SharePlus.instance.share(
        ShareParams(
          title: 'My game night on How Many Meeple',
          uri: Uri.parse(url),
        ),
      );
      analytics.gameNightShared(ShareVia.shareSheet);
    } catch (_) {
      analytics.gameNightShared(ShareVia.clipboard);
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: url));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Game night link copied to clipboard')),
      );
    }
  }

  @override
  void didUpdateWidget(GameNightView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A fresh fetch (e.g. after a source change) hands us a new pool list.
    // One that only adds games - more of a source still loading - keeps the
    // lineup shown and just fills its empty slots.
    if (identical(oldWidget.pool, widget.pool)) return;
    if (_onlyAdds(oldWidget.pool, widget.pool)) {
      _fillGaps();
    } else {
      _regenerate();
    }
  }

  static bool _onlyAdds(List<Game> before, List<Game> after) {
    final ids = {for (final g in after) g.id};
    return before.every((g) => ids.contains(g.id));
  }

  /// Plans again with every filled slot held, so only empty ones change.
  /// Expansion suggestions are redrawn only for slots whose game changed.
  void _fillGaps() {
    final before = _lineup;
    final held = {
      for (final slot in GameNightSlot.values)
        if (before.slot(slot) case final game?) slot: game,
    };
    final after = _plan({...held, ..._pinned});
    final changed = GameNightSlot.values
        .where((slot) => after.slot(slot)?.id != before.slot(slot)?.id)
        .toList();
    if (changed.isEmpty) return;
    setState(() {
      _lineup = after;
      _expansions = {
        ..._expansions,
        for (final slot in changed)
          if (_expandableSlots.contains(slot))
            slot: widget.planner.pickExpansions(
              after.slot(slot),
              widget.expansions,
            ),
      };
      _showAllExpansions.removeAll(changed);
      _syncSlotSources();
    });
  }

  GameNightLineup _plan(Map<GameNightSlot, Game> pinned) {
    // A freshly restored share keeps the sender's empty slots empty; once the
    // recipient edits it, those slots fill like any other.
    final lockedEmpty = _fromSharedLineup
        ? GameNightSlot.values
              .where((slot) => !_pinned.containsKey(slot))
              .toSet()
        : const <GameNightSlot>{};
    return widget.planner.plan(
      pool: _effectivePool,
      durationMinutes: _durationMinutes,
      pinned: pinned,
      slotMechanics: Map.of(_slotMechanics),
      includeOutro: _includeOutro,
      favouriteIds: _favouriteIds,
      playCounts: _playCounts,
      lockedEmpty: lockedEmpty,
    );
  }

  void _regenerate() {
    setState(() {
      _lineup = _plan(Map.of(_pinned));
      _expansions = {
        for (final slot in _expandableSlots)
          slot: widget.planner.pickExpansions(
            _lineup.slot(slot),
            widget.expansions,
          ),
      };
      _showAllExpansions.clear();
      _syncSlotSources();
    });
  }

  /// Refreshes each slot's source chip. A slot still holding a shared-link game
  /// keeps the baked source; others take it from the fetched pool.
  void _syncSlotSources() {
    for (final slot in GameNightSlot.values) {
      final game = _lineup.slot(slot);
      if (game == null) {
        _slotSources.remove(slot);
        continue;
      }
      final shared = _sharedSources[slot];
      if (shared != null && _pinned[slot]?.id == game.id) {
        _slotSources[slot] = shared;
        continue;
      }
      final source = widget.sources.sourceFor(game.id);
      if (source != null) {
        _slotSources[slot] = source;
      } else {
        _slotSources.remove(slot);
      }
    }
  }

  /// The recipient of a shared lineup has started editing it, so drop the hold
  /// that kept the sender's empty slots empty and let them fill normally.
  void _releaseSharedLineup() => _fromSharedLineup = false;

  /// Regenerate at the user's request: releases a restored share so empty slots
  /// fill, then re-plans.
  void _userRegenerate() {
    context.analytics.gameNightRegenerated();
    _releaseSharedLineup();
    _regenerate();
  }

  Set<int> get _favouriteIds {
    final favourites = FavouritesService.cached;
    if (favourites == null) return const {};
    return favourites.games.map((g) => g.id).toSet();
  }

  /// Pool play counts, used to fill an empty slot with a well-played game.
  /// Empty until plays load, so the planner then falls back on length.
  Map<int, int> get _playCounts {
    if (!widget.model.playsLoaded) return const {};
    return {
      for (final game in widget.pool)
        game.id: widget.model.getPlayCount(game.id),
    };
  }

  /// Outro draws from the pool in hand, so toggling re-plans locally; the
  /// choice is persisted so it sticks across visits.
  void _setIncludeOutro(bool enabled) {
    final setting = widget.model.settings.setting(Settings.gameNightOutro.name)
      ..value = enabled
      ..enabled = true;
    widget.model.settings.updateSetting(setting);
    widget.model.updateStore();
    _releaseSharedLineup();
    _regenerate();
  }

  /// Slot mechanic filters the pool in hand, so it re-plans locally without a
  /// refetch.
  void _setSlotMechanic(GameNightSlot slot, String? mechanic) {
    if (mechanic == null) {
      _slotMechanics.remove(slot);
    } else {
      _slotMechanics[slot] = mechanic;
    }
    _releaseSharedLineup();
    _regenerate();
  }

  void _setPlayFilter(_PlayFilter filter) {
    if (filter == _playFilter) return;
    _playFilter = filter;
    _releaseSharedLineup();
    _regenerate();
  }

  /// Player count filters the pool in hand, so it re-plans locally without a
  /// refetch; the choice is persisted so it sticks across visits.
  void _setPlayerCount(int? count) {
    final setting = widget.model.settings.setting(
      Settings.gameNightPlayerCount.name,
    );
    setting.enabled = count != null;
    if (count != null) setting.value = count;
    widget.model.settings.updateSetting(setting);
    widget.model.updateStore();
    _releaseSharedLineup();
    _regenerate();
  }

  void _setDuration(int minutes) {
    final setting = widget.model.settings.setting(
      Settings.gameNightDurationMinutes.name,
    );
    setting.value = minutes;
    setting.enabled = true;
    widget.model.settings.updateSetting(setting);
    widget.model.updateStore();
    _releaseSharedLineup();
    _regenerate();
  }

  void _openGameDetail(BuildContext context, Game game) {
    _holdLineupForReturn();
    context.push(r.Router.gameDetailPath(game));
  }

  /// Freeze the current lineup before leaving for a game's detail, so returning
  /// shows the same games rather than a fresh plan. Pins every filled slot for
  /// the common case (this view stays mounted underneath the detail page), and
  /// stores the lineup as the URL-only token so it is re-pinned even if the pool
  /// refetches and remounts the view (see [_restoreSharedLineup]).
  void _holdLineupForReturn() {
    for (final slot in GameNightSlot.values) {
      final game = _lineup.slot(slot);
      if (game != null) _pinned[slot] = game;
    }
    final setting = widget.model.settings.setting(Settings.gameNightLineup.name)
      ..value = GameNightPermalink.encode(_lineup, slotSources: _slotSources)
      ..enabled = true;
    widget.model.settings.updateSetting(setting);
  }

  void _togglePin(GameNightSlot slot) {
    final game = _lineup.slot(slot);
    final wasPinned = _pinned.containsKey(slot);
    if (!wasPinned && game == null) return;
    _releaseSharedLineup();
    setState(() {
      if (wasPinned) {
        _pinned.remove(slot);
      } else {
        _pinned[slot] = game!;
      }
    });
    context.analytics.gameNightSlotPinned(slot.name, pinned: !wasPinned);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pool.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Load a collection to plan a game night.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDurationPicker(context),
          const SizedBox(height: 16),
          _buildPlayerCountPicker(context),
          if (widget.model.showPlayCounts) ...[
            const SizedBox(height: 16),
            _buildPlayFilter(context),
          ],
          if (_outroApplies) ...[
            const SizedBox(height: 8),
            _buildOutroToggle(context),
          ],
          const SizedBox(height: 20),
          _buildSlot(context, GameNightSlot.filler, 'Filler', 'Warm-up', 0),
          if (_lineup.filler != null && _lineup.main != null)
            _buildChangeover(context, GameNightSlot.main, _lineup.main!),
          _buildSlot(context, GameNightSlot.main, 'Main', 'The centrepiece', 1),
          _buildExpansions(context, GameNightSlot.main),
          _buildSlot(
            context,
            GameNightSlot.backup,
            'Backup',
            'If the mood shifts',
            2,
          ),
          _buildExpansions(context, GameNightSlot.backup),
          if (_outroApplies && _includeOutro) ...[
            if (_lineup.main != null && _lineup.outro != null)
              _buildChangeover(context, GameNightSlot.outro, _lineup.outro!),
            _buildSlot(
              context,
              GameNightSlot.outro,
              'Outro',
              'Wind-down closer',
              3,
            ),
          ],
          _buildSpareSummary(context),
          _buildPinnedNotice(context),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('game-night-regenerate'),
                  onPressed: _userRegenerate,
                  icon: const Icon(Icons.casino),
                  label: const Text('Regenerate'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('game-night-share'),
                onPressed: _lineup.isEmpty ? null : _share,
                icon: const Icon(Icons.share),
                label: const Text('Share'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDurationPicker(BuildContext context) {
    final duration = _durationMinutes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Evening length', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final preset in _presets)
              ChoiceChip(
                label: Text(preset.label),
                selected: duration == preset.minutes,
                onSelected: (_) => _setDuration(preset.minutes),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Slider(
                min: 60,
                max: 360,
                divisions: 20,
                value: duration.clamp(60, 360).toDouble(),
                label: _formatDuration(duration),
                onChanged: (value) => _setDuration(value.round()),
              ),
            ),
            SizedBox(
              width: 56,
              child: Text(_formatDuration(duration), textAlign: TextAlign.end),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildOutroToggle(BuildContext context) {
    return SwitchListTile(
      key: const ValueKey('game-night-outro-toggle'),
      contentPadding: EdgeInsets.zero,
      title: const Text('End with a wind-down game'),
      subtitle: const Text('A short closer after the main, on a long night'),
      value: _includeOutro,
      onChanged: _setIncludeOutro,
    );
  }

  Widget _buildPlayerCountPicker(BuildContext context) {
    final selected = _playerCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Players', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Any'),
              selected: selected == null,
              onSelected: (_) => _setPlayerCount(null),
            ),
            for (final count in _playerCounts)
              ChoiceChip(
                label: Text('$count'),
                selected: selected == count,
                onSelected: (_) => _setPlayerCount(count),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPlayFilter(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Play history', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<_PlayFilter>(
          segments: const [
            ButtonSegment(value: _PlayFilter.all, label: Text('Show all')),
            ButtonSegment(value: _PlayFilter.unplayed, label: Text('Unplayed')),
            ButtonSegment(value: _PlayFilter.played, label: Text('Played')),
          ],
          selected: {_playFilter},
          showSelectedIcon: false,
          onSelectionChanged: (selection) => _setPlayFilter(selection.first),
        ),
      ],
    );
  }

  Widget _buildSlot(
    BuildContext context,
    GameNightSlot slot,
    String title,
    String subtitle,
    int index,
  ) {
    final game = _lineup.slot(slot);
    final pinned = _pinned.containsKey(slot);
    final scheme = Theme.of(context).colorScheme;
    // Alternating row tints make the three slots easier to scan apart.
    final stripe = index.isEven
        ? scheme.surfaceContainerHighest
        : scheme.surfaceContainerLow;
    return Card(
      color: stripe,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                key: ValueKey('game-night-open-${slot.name}'),
                borderRadius: BorderRadius.circular(8),
                // A filled slot opens its game detail; the mechanic dropdown
                // nested below keeps its own tap handling.
                onTap: game == null
                    ? null
                    : () => _openGameDetail(context, game),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (game != null) ...[
                      _buildThumbnail(context, game),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$title · $subtitle',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          if (game != null) ...[
                            Text(
                              game.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            _buildSourceChip(context, slot),
                            const SizedBox(height: 6),
                            _buildGameDetails(context, game),
                          ] else
                            Text(
                              'No fit for this slot',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          _buildSlotMechanic(context, slot),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (game != null)
              Column(
                children: [
                  // A pinned slot gets a filled button so the locked state
                  // reads at a glance; an unpinned one stays a plain outline.
                  pinned
                      ? IconButton.filled(
                          tooltip: 'Unpin',
                          icon: const Icon(Icons.push_pin),
                          onPressed: () => _togglePin(slot),
                        )
                      : IconButton(
                          tooltip: 'Pin',
                          icon: const Icon(Icons.push_pin_outlined),
                          onPressed: () => _togglePin(slot),
                        ),
                  const SizedBox(height: 4),
                  _buildPlayedIt(context, slot, game),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// Logs a play of [game], in the green Played it has on a game's own page.
  Widget _buildPlayedIt(BuildContext context, GameNightSlot slot, Game game) =>
      IconButton(
        key: ValueKey('game-night-played-${slot.name}'),
        tooltip: 'Played it',
        icon: const Icon(Icons.check_circle_outline),
        style: IconButton.styleFrom(
          backgroundColor: Colors.green.shade700,
          foregroundColor: Colors.white,
        ),
        onPressed: () => logPlayOf(context, (
          id: game.id,
          name: game.name,
          thumbnail: game.thumbnail,
        )),
      );

  /// The owned expansions for [slot]'s game, under it as a lighter card: up to
  /// [GameNightPlanner.maxSuggestedExpansions] as compact tiles, with the rest
  /// behind a "+N more" toggle. They follow their game, so none has a pin.
  /// Nothing when the game has no owned expansions.
  Widget _buildExpansions(BuildContext context, GameNightSlot slot) {
    final expansions = _expansions[slot] ?? const <Game>[];
    if (expansions.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    const suggested = GameNightPlanner.maxSuggestedExpansions;
    final showAll = _showAllExpansions.contains(slot);
    final hidden = expansions.length - suggested;
    final shown = showAll || hidden <= 0
        ? expansions
        : expansions.take(suggested).toList();
    final keyPrefix = 'game-night-${slot.name}';
    return Card(
      key: ValueKey('$keyPrefix-expansions'),
      color: scheme.surfaceContainerLow,
      margin: const EdgeInsets.only(left: 24, bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.extension, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(
                  expansions.length == 1
                      ? 'Expansion · Add to the ${slot.name}'
                      : 'Expansions · Add to the ${slot.name}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final expansion in shown)
                  GameExpansionCard(
                    key: ValueKey('$keyPrefix-expansion-${expansion.id}'),
                    expansion: expansion,
                    label: shortExpansionName(
                      expansion.name,
                      _lineup.slot(slot)?.name,
                    ),
                    onTap: () => _openGameDetail(context, expansion),
                  ),
              ],
            ),
            if (hidden > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: ValueKey('$keyPrefix-expansions-more'),
                  onPressed: () => setState(() {
                    if (!_showAllExpansions.remove(slot)) {
                      _showAllExpansions.add(slot);
                    }
                  }),
                  child: Text(showAll ? 'Show fewer' : '+$hidden more you own'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// A chip naming a slot's source, with a per-type icon. Absent when unknown.
  Widget _buildSourceChip(BuildContext context, GameNightSlot slot) {
    final source = _slotSources[slot];
    if (source == null) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final isGeeklist = source.itemType == ItemType.geekList;
    return Padding(
      key: ValueKey('game-night-source-${slot.name}'),
      padding: const EdgeInsets.only(top: 4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isGeeklist ? Icons.format_list_bulleted : Icons.person_outline,
              size: 13,
              color: scheme.onSecondaryContainer,
            ),
            const SizedBox(width: 4),
            Text(
              source.name,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
          ],
        ),
      ),
    );
  }

  /// Setup, teardown and breather reserved before [next], so the evening's gaps
  /// are visible rather than hidden inside the budget.
  Widget _buildChangeover(BuildContext context, GameNightSlot slot, Game next) {
    final minutes = GameNightPlanner.overheadFor(next);
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      key: ValueKey('game-night-changeover-${slot.name}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.hourglass_bottom, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            '$minutes min to reset and set up',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  /// Time left after every played game and its changeover - the evening's
  /// breathing room.
  Widget _buildSpareSummary(BuildContext context) {
    if (_lineup.filler == null && _lineup.main == null) {
      return const SizedBox.shrink();
    }
    final spare = GameNightPlanner.spareMinutes(
      durationMinutes: _durationMinutes,
      filler: _lineup.filler,
      main: _lineup.main,
      outro: _lineup.outro,
    );
    final scheme = Theme.of(context).colorScheme;
    final label = spare == 0
        ? 'No spare time - the evening is full'
        : '${_formatGap(spare)} spare';
    return Padding(
      key: const ValueKey('game-night-spare'),
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.free_breakfast_outlined, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge
                ?.copyWith(color: scheme.primary),
          ),
        ],
      ),
    );
  }

  /// Every filled slot is pinned, so Regenerate can change nothing. True after
  /// returning from a game's detail (the lineup is frozen) or once the user has
  /// pinned each slot themselves.
  bool get _allFilledSlotsPinned {
    final filled = GameNightSlot.values.where(
      (slot) => _lineup.slot(slot) != null,
    );
    return filled.isNotEmpty && filled.every(_pinned.containsKey);
  }

  /// Tells the user why Regenerate looks inert and how to free it up.
  Widget _buildPinnedNotice(BuildContext context) {
    if (!_allFilledSlotsPinned) return const SizedBox.shrink();
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      key: const ValueKey('game-night-pinned-notice'),
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.info_outline, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'All games pinned - unpin one to regenerate',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  /// Compact per-slot mechanic quick-pick, hidden until the pool carries
  /// mechanics so it degrades gracefully when the field is absent.
  Widget _buildSlotMechanic(BuildContext context, GameNightSlot slot) {
    final options = _poolMechanics;
    if (options.isEmpty) return const SizedBox.shrink();
    final selected = _slotMechanics[slot];
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tune, size: 14, color: color),
          const SizedBox(width: 4),
          DropdownButton<String?>(
            key: ValueKey('game-night-mechanic-${slot.name}'),
            value: selected,
            isDense: true,
            underline: const SizedBox.shrink(),
            hint: Text(
              'Any mechanic',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: color),
            ),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
            items: [
              const DropdownMenuItem(value: null, child: Text('Any mechanic')),
              for (final mechanic in options)
                DropdownMenuItem(value: mechanic, child: Text(mechanic)),
            ],
            onChanged: (value) => _setSlotMechanic(slot, value),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, Game game) {
    final url = (game.thumbnail?.isNotEmpty ?? false)
        ? game.thumbnail!
        : game.imageUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 64,
        height: 64,
        child: url.isEmpty
            ? Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Icon(
                  Icons.casino,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            : PlatformIndependentImage(imageUrl: url, fit: BoxFit.cover),
      ),
    );
  }

  Widget _buildGameDetails(BuildContext context, Game game) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        _detail(context, Icons.schedule, '${game.maxPlaytime} min'),
        _detail(context, Icons.people_outline, _playerRange(game)),
        if (game.averageRating > 0)
          _detail(
            context,
            Icons.star_outline,
            game.averageRating.toStringAsFixed(1),
          ),
        _detail(
          context,
          Icons.fitness_center,
          _weightLabel(game.averageWeight),
        ),
        if (widget.model.showPlayCounts)
          _detail(context, Icons.history, _playsLabel(game)),
      ],
    );
  }

  String _playsLabel(Game game) {
    final plays = widget.model.getPlayCount(game.id);
    return plays > 0 ? 'Played $plays×' : 'Unplayed';
  }

  Widget _detail(BuildContext context, IconData icon, String text) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }

  static String _playerRange(Game game) =>
      playerRangeLabel(game.playerRange, suffix: ' players');

  static String _formatDuration(int minutes) {
    final hours = minutes / 60;
    if (minutes % 60 == 0) return '${minutes ~/ 60}h';
    return '${hours.toStringAsFixed(1)}h';
  }

  /// Short spans read better in minutes; longer ones in hours.
  static String _formatGap(int minutes) {
    if (minutes < 60) return '$minutes min';
    return _formatDuration(minutes);
  }

  static String _weightLabel(double weight) {
    if (weight < 2.0) return 'Light';
    if (weight <= 3.0) return 'Medium';
    return 'Heavy';
  }
}

class _DurationPreset {
  final String label;
  final int minutes;

  const _DurationPreset(this.label, this.minutes);
}

/// Filters the pool by whether the primary player has logged plays, so an
/// evening can favour familiar games or fresh ones to try.
enum _PlayFilter { all, unplayed, played }
