import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';

import 'game_picker_sheet.dart';
import 'known_games.dart';
import 'log_play_dialog.dart';

/// Asks which game was played, then logs a play of it as [logPlayOf] does.
Future<void> pickGameAndLogPlay(BuildContext context) async {
  final game = await GamePickerSheet.show(context);
  if (game == null || !context.mounted) return;
  await logPlayOf(context, game);
}

/// Opens the log screen for [game] and records the play if it is saved.
Future<void> logPlayOf(BuildContext context, GameRef game) async {
  final model = AppModel.of(context, listen: false);
  final service = await context.gameServices.playLog();
  if (!context.mounted) return;
  if (model.minPlaytimeFor(game.id) == null) {
    model.minPlaytimeLookups.request(game.id);
  }
  final entry = await LogPlayDialog.show(
    context,
    game: game,
    suggestedPlayers: () => model.regularPlayerNames,
    usualMinutes: () => model.minPlaytimeFor(game.id),
    changes: Listenable.merge([model, model.minPlaytimeLookups]),
    primaryPlayer: model.primaryPlayerName,
    locations: service.locations,
  );
  if (entry == null) return;
  service.logPlay(entry);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Logged a play of ${game.name}')));
  }
}
