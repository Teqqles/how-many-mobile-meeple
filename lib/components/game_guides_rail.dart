import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/components/play_card_panel.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:how_many_mobile_meeple/components/rulebook_page.dart';
import 'package:how_many_mobile_meeple/components/video_player_page.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';
import 'package:how_many_mobile_meeple/play_log/link_opener.dart';
import 'package:how_many_mobile_meeple/services/service_locator.dart';

/// Builds the page under the rail, given how much space to leave at its
/// bottom so its last item can scroll clear of the rail.
typedef RailClearanceBuilder = Widget Function(
  BuildContext context,
  double bottomClearance,
);

/// Fetches a game's guides and pins them as a small rail to the bottom right
/// of [builder]'s page, which stays free for the game's own sections. Hidden,
/// with no clearance, while loading, on error, and when there are none.
class GameGuidesRailHost extends StatefulWidget {
  final int gameId;
  final LinkOpener openLink;
  final RailClearanceBuilder builder;

  const GameGuidesRailHost({
    super.key,
    required this.gameId,
    required this.builder,
    this.openLink = openOutsideApp,
  });

  @override
  State<GameGuidesRailHost> createState() => _GameGuidesRailHostState();
}

class _GameGuidesRailHostState extends State<GameGuidesRailHost> {
  Future<GameGuides>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= context.guidesFetcher.fetchGuides(widget.gameId);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameGuides>(
      future: _future,
      builder: (context, snapshot) {
        final guides = snapshot.data;
        if (guides == null || guides.isEmpty) {
          return widget.builder(context, 0);
        }
        final rail = GameGuidesRail(guides: guides, openLink: widget.openLink);
        return Stack(
          children: [
            Positioned.fill(child: widget.builder(context, rail.clearance)),
            Positioned(right: 0, bottom: GameGuidesRail.bottomGap, child: rail),
          ],
        );
      },
    );
  }
}

/// Up to three buttons in a pill against the screen's right edge, each shown
/// only when the game has it: the rulebook, in a window over the page where the
/// browser can show it there, and outside the app where not; the quick
/// reference, in a sheet; and a how-to-play video, which plays in a
/// full-window player when it is on YouTube and opens outside the app when
/// not. Marked beta, because they are found automatically.
class GameGuidesRail extends StatelessWidget {
  static const double buttonSize = 52;
  static const double bottomGap = 20;
  static const double _gap = 6;
  static const double _padding = 8;
  static const double _labelHeight = 14;

  final GameGuides guides;
  final LinkOpener openLink;

  const GameGuidesRail({
    super.key,
    required this.guides,
    this.openLink = openOutsideApp,
  });

  int get _buttonCount =>
      [guides.rulebook, guides.playCard, guides.howToPlay].nonNulls.length;

  /// The space a page needs at its bottom so its last item can scroll above
  /// the rail.
  double get clearance {
    final height =
        2 * _padding + _buttonCount * (buttonSize + _gap) + _labelHeight;
    return height + bottomGap + 8;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rulebook = guides.rulebook;
    final playCard = guides.playCard;
    final video = guides.howToPlay;

    return Material(
      key: const ValueKey('game-guides'),
      color: scheme.surface,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(32)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(7, _padding, 5, _padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (rulebook != null)
              _RailButton(
                key: const ValueKey('game-guides-rulebook'),
                icon: Icons.menu_book_outlined,
                tooltip: _label('Rulebook', rulebook.detail ?? rulebook.source),
                onPressed: () =>
                    showRulebook(context, rulebook, openLink: openLink),
              ),
            if (playCard != null)
              _RailButton(
                key: const ValueKey('game-guides-play-card'),
                icon: Icons.style_outlined,
                tooltip: 'Quick reference',
                onPressed: () => _showPlayCard(context, playCard),
              ),
            if (video != null)
              _RailButton(
                key: const ValueKey('game-guides-video'),
                icon: Icons.play_circle_outline,
                tooltip: _label('How to play', video.detail),
                onPressed: video.youTubeId != null
                    ? () => showVideoPlayer(context, video, openLink: openLink)
                    : () => openLink(video.url),
              ),
            SizedBox(
              height: _labelHeight,
              child: Text(
                'BETA',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _label(String name, String? detail) =>
      detail == null ? name : '$name: $detail';

  void _showPlayCard(BuildContext context, PlayCard card) {
    final rulebook = guides.rulebook;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => PlayCardSheet(
        card: card,
        openLink: openLink,
        openPage: rulebook == null
            ? null
            : (page) => showRulebook(
                context,
                rulebook,
                page: page,
                openLink: openLink,
              ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _RailButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: GameGuidesRail._gap),
      child: IconButton.filledTonal(
        icon: Icon(icon, size: 26),
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(GameGuidesRail.buttonSize),
        ),
      ),
    );
  }
}

/// A game's play card, open, in a sheet from the rail, with a note that it is
/// made automatically from the rulebook.
class PlayCardSheet extends StatelessWidget {
  final PlayCard card;
  final PageOpener? openPage;
  final LinkOpener openLink;

  const PlayCardSheet({
    super.key,
    required this.card,
    this.openPage,
    this.openLink = openOutsideApp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        children: [
          PlayCardPanel(
            card: card,
            openPage: openPage,
            initiallyExpanded: true,
          ),
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'Experimental · made automatically, so check your edition',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ReportErrorButton(
            subject: const ReportSubject('quick reference'),
            openLink: openLink,
          ),
        ],
      ),
    );
  }
}
