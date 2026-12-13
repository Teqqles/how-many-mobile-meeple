import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_common.dart';
import 'bg_stats.dart';
import 'known_games.dart';
import 'link_opener.dart';
import 'locator_stub.dart' if (dart.library.js_interop) 'locator_web.dart';
import 'places.dart';
import 'play_date_format.dart';
import 'play_log_entry.dart';
import 'player_suggestions.dart';

/// Bottom sheet for recording or editing a play.
///
/// Provide [game] to log a new play, or [existing] to edit one. Everything
/// beyond the game is optional: the date defaults to now (or the existing
/// play's date) but can be changed, and the user may add players, mark winners
/// and enter scores. Returns the assembled [PlayLogEntry] on save (reusing the
/// existing id when editing), or null if dismissed without saving.
class LogPlayDialog extends StatefulWidget {
  final GameRef? game;
  final PlayLogEntry? existing;

  /// People to suggest, most regular first. Offered as chips, narrowed to the
  /// matching names as the user types.
  final List<String> suggestedPlayers;

  /// The user's own name (BGG primary player), pre-filled as a participant when
  /// logging a new play. Ignored when editing.
  final String? primaryPlayer;

  /// The game's minimum playtime, filled in as a new play's duration until
  /// the user types their own.
  final int? usualMinutes;

  /// Where earlier plays were, most recent first, offered as chips.
  final List<String> locations;

  /// Finds where the device is, for "Use my location"; null hides it.
  final Locator? locator;

  final LinkOpener openLink;

  /// Finds a player's BGG username, to keep with their name.
  final String? Function(String name)? usernameOf;

  /// Removes the play being edited; null hides the button for it.
  final VoidCallback? onRemove;

  const LogPlayDialog({
    super.key,
    this.game,
    this.existing,
    this.suggestedPlayers = const [],
    this.primaryPlayer,
    this.usualMinutes,
    this.locations = const [],
    this.locator,
    this.openLink = openOutsideApp,
    this.usernameOf,
    this.onRemove,
  }) : assert(
         game != null || existing != null,
         'Provide a game to log or an entry to edit',
       );

  bool get isEditing => existing != null;

  int get gameId => existing?.gameId ?? game!.id;
  String get gameName => existing?.name ?? game!.name;
  String? get thumbnail => existing?.thumbnail ?? game?.thumbnail;

  /// Opens the sheet. [suggestedPlayers] and [usualMinutes] are read again
  /// whenever [changes] notifies, so what is still loading turns up while the
  /// sheet is open.
  static Future<PlayLogEntry?> show(
    BuildContext context, {
    GameRef? game,
    PlayLogEntry? existing,
    List<String> Function()? suggestedPlayers,
    int? Function()? usualMinutes,
    Listenable? changes,
    String? primaryPlayer,
    List<String> locations = const [],
    Locator? locator,
    LinkOpener openLink = openOutsideApp,
    String? Function(String name)? usernameOf,
    VoidCallback? onRemove,
  }) {
    return showModalBottomSheet<PlayLogEntry>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ListenableBuilder(
        listenable: changes ?? const AlwaysStoppedAnimation(0),
        builder: (_, _) => LogPlayDialog(
          game: game,
          existing: existing,
          suggestedPlayers: suggestedPlayers?.call() ?? const [],
          primaryPlayer: primaryPlayer,
          usualMinutes: usualMinutes?.call(),
          locations: locations,
          locator: locator ?? deviceLocator,
          openLink: openLink,
          usernameOf: usernameOf,
          onRemove: onRemove,
        ),
      ),
    );
  }

  @override
  State<LogPlayDialog> createState() => _LogPlayDialogState();
}

class _LogPlayDialogState extends State<LogPlayDialog> {
  /// Suggestions shown at once; typing reaches the rest.
  static const int _maxSuggestions = 8;

  late DateTime _playedAt;
  final List<PlayerResult> _players = [];
  final TextEditingController _addPlayerController = TextEditingController();
  late final _minutesController = TextEditingController(
    text: widget.existing?.minutes?.toString(),
  );
  late final _locationController = TextEditingController(
    text: widget.existing?.location,
  );
  late final _commentsController = TextEditingController(
    text: widget.existing?.comments,
  );

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _playedAt = existing?.playedAt ?? DateTime.now();
    if (existing != null) {
      _players.addAll(existing.players.map((p) => p.copyWith()));
    } else {
      final self = widget.primaryPlayer?.trim();
      if (self != null && self.isNotEmpty) {
        _players.add(PlayerResult(name: self));
      }
    }
    _fillUsualMinutes();
  }

  @override
  void didUpdateWidget(LogPlayDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.usualMinutes != oldWidget.usualMinutes) _fillUsualMinutes();
  }

  bool _minutesEdited = false;

  void _fillUsualMinutes() {
    if (widget.isEditing || _minutesEdited) return;
    _minutesController.text = widget.usualMinutes?.toString() ?? '';
  }

  @override
  void dispose() {
    _addPlayerController.dispose();
    _minutesController.dispose();
    _locationController.dispose();
    _commentsController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _playedAt,
      firstDate: DateTime(now.year - 20),
      lastDate: now,
    );
    if (picked != null) {
      setState(() {
        // Preserve time-of-day so ordering stays stable for same-day plays.
        _playedAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _playedAt.hour,
          _playedAt.minute,
          _playedAt.second,
        );
      });
    }
  }

  void _addPlayer(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final lower = trimmed.toLowerCase();
    if (_players.any((p) => p.name.toLowerCase() == lower)) {
      return;
    }
    // A known name typed in full keeps its usual spelling, so "steve" and
    // "Steve" don't become two people.
    final known = widget.suggestedPlayers
        .where((s) => s.toLowerCase() == lower)
        .firstOrNull;
    setState(() {
      _players.add(PlayerResult(name: known ?? trimmed));
      _addPlayerController.clear();
    });
  }

  void _removePlayer(int index) {
    setState(() => _players.removeAt(index));
  }

  void _toggleWinner(int index) {
    setState(() {
      _players[index] = _players[index].copyWith(won: !_players[index].won);
    });
  }

  void _setScore(int index, String value) {
    // Build directly rather than via copyWith so an empty field clears the
    // score (copyWith treats a null score as "leave unchanged").
    final current = _players[index];
    _players[index] = PlayerResult(
      name: current.name,
      username: current.username,
      won: current.won,
      score: int.tryParse(value.trim()),
    );
  }

  static String? _textOrNull(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  /// The duration typed or filled in; null when blank or zero.
  int? get _minutes => switch (int.tryParse(_minutesController.text)) {
    final minutes? when minutes > 0 => minutes,
    _ => null,
  };

  /// Where the device was found to be, to remember under the saved name.
  Position? _position;
  bool _locating = false;
  String? _locationHint;

  /// Fills in the named place the device is at. Somewhere new is remembered
  /// under whatever name the play is saved with.
  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locationHint = null;
    });
    String? hint;
    try {
      final position = await widget.locator!();
      final place = await Places.nearest(position);
      if (!mounted) return;
      _position = position;
      if (place != null) {
        _locationController.text = place;
      } else {
        hint = 'New place: name it, and it will be picked next time';
      }
    } catch (_) {
      hint = "Couldn't find your location. Check it's allowed in your browser";
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locationHint = hint;
    });
  }

  void _save() => Navigator.of(context).pop(_buildEntry());

  /// Sends the play to BG Stats, saving it here too.
  void _postToBgStats() {
    final entry = _buildEntry();
    widget.openLink(bgStatsLink(entry));
    Navigator.of(context).pop(entry);
  }

  /// The play as entered, remembering where it was if the device was asked.
  PlayLogEntry _buildEntry() {
    final location = _textOrNull(_locationController);
    if ((location, _position) case (final name?, final position?)) {
      unawaited(Places.remember(name, position).catchError((_) {}));
    }
    final entry = PlayLogEntry(
      id:
          widget.existing?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      gameId: widget.gameId,
      name: widget.gameName,
      thumbnail: widget.thumbnail,
      playedAt: _playedAt,
      players: List.unmodifiable(_players),
      minutes: _minutes,
      location: location,
      comments: _textOrNull(_commentsController),
    );
    final usernameOf = widget.usernameOf;
    return usernameOf == null ? entry : entry.withUsernames(usernameOf);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 24,
          bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              widget.isEditing ? 'Edit play' : 'Log a play',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              widget.gameName,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            _buildDateRow(theme),
            const SizedBox(height: 24),
            _buildPlayersSection(theme),
            const SizedBox(height: 12),
            _buildMoreDetails(theme),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text(
                'Save play',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            if (widget.onRemove case final onRemove?) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  onRemove();
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove play'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (canPostToBgStats) ...[
              _buildPostToBgStats(theme),
              const SizedBox(height: 4),
            ],
            _buildBgStatsLink(theme),
          ],
        ),
      ),
    );
  }

  /// Optional extras, closed for a new play so quick logging stays quick and
  /// open when the play being edited has any.
  Widget _buildMoreDetails(ThemeData theme) {
    final existing = widget.existing;
    return ExpansionTile(
      title: Text(
        'More details',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      // What will be saved, so a duration filled in for the user is in plain
      // sight with the section closed.
      subtitle: ListenableBuilder(
        listenable: Listenable.merge([_minutesController, _locationController]),
        builder: (_, _) {
          final summary = [
            if (_minutes case final minutes?) AppCommon.minutesToTime(minutes),
            ?_textOrNull(_locationController),
          ].join(' · ');
          return summary.isEmpty ? const SizedBox.shrink() : Text(summary);
        },
      ),
      leading: Icon(Icons.tune, size: 20, color: theme.colorScheme.primary),
      tilePadding: EdgeInsets.zero,
      shape: const Border(),
      childrenPadding: const EdgeInsets.only(top: 4, bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      initiallyExpanded:
          existing?.minutes != null ||
          existing?.location != null ||
          existing?.comments != null,
      children: [
        TextField(
          controller: _minutesController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          textInputAction: TextInputAction.next,
          onChanged: (_) => _minutesEdited = true,
          decoration: const InputDecoration(
            labelText: 'Duration (minutes)',
            prefixIcon: Icon(Icons.schedule),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _locationController,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Location',
            prefixIcon: const Icon(Icons.place_outlined),
            helperText: _locationHint,
            helperMaxLines: 2,
            suffixIcon: widget.locator == null
                ? null
                : IconButton(
                    tooltip: 'Use my location',
                    onPressed: _locating ? null : _useMyLocation,
                    icon: _locating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                  ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _locationController,
          builder: (_, typed, _) => _buildLocationChips(typed.text),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _commentsController,
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Comments',
            prefixIcon: Icon(Icons.notes),
          ),
        ),
      ],
    );
  }

  /// Earlier locations matching [typed], bar the one already entered.
  Widget _buildLocationChips(String typed) {
    final entered = typed.trim().toLowerCase();
    final matches = matchNames(widget.locations, typed)
        .where((location) => location.toLowerCase() != entered)
        .take(_maxSuggestions);
    if (matches.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final location in matches)
            ActionChip(
              avatar: const Icon(Icons.history, size: 16),
              label: Text(location),
              onPressed: () => _locationController.text = location,
            ),
        ],
      ),
    );
  }

  /// BG Stats' own button artwork, as they ask apps to use.
  Widget _buildPostToBgStats(ThemeData theme) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: 'Post to BG Stats',
          excludeSemantics: true,
          onTap: _postToBgStats,
          child: InkWell(
            key: const ValueKey('post-to-bg-stats'),
            onTap: _postToBgStats,
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'lib/images/post_to_bg_stats.png',
              height: 48,
              errorBuilder: (_, _, _) => const SizedBox(
                height: 48,
                child: Center(child: Text('Post to BG Stats')),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Saves the play here too',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildBgStatsLink(ThemeData theme) {
    return TextButton.icon(
      onPressed: () =>
          widget.openLink(Uri.parse('https://www.bgstatsapp.com/')),
      icon: const Icon(Icons.open_in_new, size: 16),
      iconAlignment: IconAlignment.end,
      label: Text(
        'Need advanced play logging features? Take a look at BG Stats',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildDateRow(ThemeData theme) {
    return Row(
      children: [
        Icon(Icons.event, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          'Date',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const Spacer(),
        OutlinedButton.icon(
          onPressed: _pickDate,
          icon: const Icon(Icons.edit_calendar, size: 18),
          label: Text(PlayDateFormat.absolute(_playedAt)),
        ),
      ],
    );
  }

  Widget _buildPlayersSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.people, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              'Players',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '(optional)',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ..._players.asMap().entries.map((e) => _buildPlayerRow(theme, e.key)),
        const SizedBox(height: 8),
        _buildAddPlayerField(theme),
        // Only the suggestions follow the typing, not the whole sheet.
        ValueListenableBuilder(
          valueListenable: _addPlayerController,
          builder: (_, typed, _) => _buildSuggestions(theme, typed.text),
        ),
      ],
    );
  }

  /// The regulars not yet added whose names match [query], as chips.
  Widget _buildSuggestions(ThemeData theme, String query) {
    final added = {for (final player in _players) player.name.toLowerCase()};
    final suggestions = matchNames(widget.suggestedPlayers, query)
        .where((name) => !added.contains(name.toLowerCase()))
        .take(_maxSuggestions)
        .toList();
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          query.trim().isEmpty ? 'You often play with' : 'Tap to add',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final name in suggestions)
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text(name),
                onPressed: () => _addPlayer(name),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPlayerRow(ThemeData theme, int index) {
    final player = _players[index];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Tooltip(
            message: 'Winner',
            child: Checkbox(
              value: player.won,
              onChanged: (_) => _toggleWinner(index),
            ),
          ),
          Icon(
            Icons.emoji_events,
            size: 18,
            color: player.won
                ? Colors.amber.shade700
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(player.name)),
          SizedBox(
            width: 72,
            child: TextFormField(
              key: ValueKey('score_${player.name}'),
              initialValue: player.score?.toString(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Score',
                isDense: true,
              ),
              onChanged: (value) => _setScore(index, value),
            ),
          ),
          IconButton(
            tooltip: 'Remove player',
            icon: Icon(Icons.close, color: theme.colorScheme.error),
            onPressed: () => _removePlayer(index),
          ),
        ],
      ),
    );
  }

  Widget _buildAddPlayerField(ThemeData theme) {
    return TextField(
      controller: _addPlayerController,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.words,
      // Scrolls the suggestions under the field clear of the keyboard too.
      scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 160),
      decoration: InputDecoration(
        hintText: 'Add a player',
        prefixIcon: const Icon(Icons.person_add_alt),
        suffixIcon: IconButton(
          icon: const Icon(Icons.add),
          onPressed: () => _addPlayer(_addPlayerController.text),
        ),
      ),
      onSubmitted: _addPlayer,
    );
  }
}
