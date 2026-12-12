import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'known_games.dart';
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

  const LogPlayDialog({
    super.key,
    this.game,
    this.existing,
    this.suggestedPlayers = const [],
    this.primaryPlayer,
  }) : assert(
         game != null || existing != null,
         'Provide a game to log or an entry to edit',
       );

  bool get isEditing => existing != null;

  int get gameId => existing?.gameId ?? game!.id;
  String get gameName => existing?.name ?? game!.name;
  String? get thumbnail => existing?.thumbnail ?? game?.thumbnail;

  /// Opens the sheet. [suggestedPlayers] is read again whenever
  /// [suggestionsChanged] notifies, so names from plays still loading turn up
  /// while the sheet is open.
  static Future<PlayLogEntry?> show(
    BuildContext context, {
    GameRef? game,
    PlayLogEntry? existing,
    List<String> Function()? suggestedPlayers,
    Listenable? suggestionsChanged,
    String? primaryPlayer,
  }) {
    return showModalBottomSheet<PlayLogEntry>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ListenableBuilder(
        listenable: suggestionsChanged ?? const AlwaysStoppedAnimation(0),
        builder: (_, _) => LogPlayDialog(
          game: game,
          existing: existing,
          suggestedPlayers: suggestedPlayers?.call() ?? const [],
          primaryPlayer: primaryPlayer,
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
  }

  @override
  void dispose() {
    _addPlayerController.dispose();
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
      won: current.won,
      score: int.tryParse(value.trim()),
    );
  }

  void _save() {
    final entry = PlayLogEntry(
      id:
          widget.existing?.id ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      gameId: widget.gameId,
      name: widget.gameName,
      thumbnail: widget.thumbnail,
      playedAt: _playedAt,
      players: List.unmodifiable(_players),
    );
    Navigator.of(context).pop(entry);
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
            const SizedBox(height: 28),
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
            const SizedBox(height: 12),
            _buildBgStatsLink(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildBgStatsLink(ThemeData theme) {
    return TextButton.icon(
      onPressed: () => launchUrl(
        Uri.parse('https://www.bgstatsapp.com/'),
        mode: LaunchMode.externalApplication,
      ),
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
    final suggestions = matchPlayers(widget.suggestedPlayers, query)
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
