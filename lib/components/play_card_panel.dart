import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';

/// Opens the rulebook at a page.
typedef PageOpener = void Function(int page);

/// A game's play card as a "Quick reference" panel, folded until tapped:
/// the goal, how it ends, setup, the turn, scoring and what people forget.
/// Each line names its rulebook page, as a link when [openPage] is given.
/// [initiallyExpanded] starts it open, for where it is the only thing shown.
class PlayCardPanel extends StatelessWidget {
  static const double maxWidth = 448;

  final PlayCard card;
  final PageOpener? openPage;
  final bool initiallyExpanded;

  const PlayCardPanel({
    super.key,
    required this.card,
    this.openPage,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final about = [card.edition, card.players].nonNulls.join(' · ');

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      child: Material(
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          key: const ValueKey('play-card'),
          initiallyExpanded: initiallyExpanded,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          leading: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              Icons.style_outlined,
              size: 20,
              color: scheme.onPrimaryContainer,
            ),
          ),
          title: Text(
            'Quick reference',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: about.isEmpty
              ? null
              : Text(
                  about,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
          children: _sections(),
        ),
      ),
    );
  }

  List<Widget> _sections() => [
    if (card.goal != null) _Section('Goal', [_Prose(card.goal!)]),
    if (card.gameEnd != null)
      _Section('Game end', [_Line(card.gameEnd!, openPage)]),
    if (card.setup.isNotEmpty)
      _Section('Setup', [
        for (final (index, line) in card.setup.indexed)
          _Line(line, openPage, marker: '${index + 1}.'),
      ]),
    if (card.turnSummary != null || card.phases.isNotEmpty)
      _Section('On your turn', [
        if (card.turnSummary != null) _Prose(card.turnSummary!),
        for (final phase in card.phases) ...[
          _PhaseName(phase.name),
          for (final step in phase.steps) _Line(step, openPage),
        ],
      ]),
    if (card.scoring.isNotEmpty)
      _Section('Scoring', [
        for (final line in card.scoring) _Line(line, openPage),
      ]),
    if (card.oftenForgotten.isNotEmpty)
      _Section('Often forgotten', [
        for (final line in card.oftenForgotten)
          _Line(line, openPage, marker: '!'),
      ], highlight: true),
  ];
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool highlight;

  const _Section(this.title, this.children, {this.highlight = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelLarge?.copyWith(
            color: highlight ? scheme.onTertiaryContainer : scheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        ...children,
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: highlight
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: content,
            )
          : content,
    );
  }
}

class _Prose extends StatelessWidget {
  final String text;

  const _Prose(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}

class _PhaseName extends StatelessWidget {
  final String name;

  const _PhaseName(this.name);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 2),
    child: Text(
      name,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

/// A line of the card, marked with a bullet or [marker], ending in its
/// rulebook page.
class _Line extends StatelessWidget {
  final CardLine line;
  final PageOpener? openPage;
  final String marker;

  const _Line(this.line, this.openPage, {this.marker = '•'});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final page = line.page;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 20,
            child: Text(marker, style: theme.textTheme.bodyMedium),
          ),
          Expanded(child: Text(line.text, style: theme.textTheme.bodyMedium)),
          if (page != null) _PageLink(page, openPage, scheme),
        ],
      ),
    );
  }
}

class _PageLink extends StatelessWidget {
  final int page;
  final PageOpener? openPage;
  final ColorScheme scheme;

  const _PageLink(this.page, this.openPage, this.scheme);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    final label = 'p. $page';
    final open = openPage;
    if (open == null) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Text(
          label,
          style: style?.copyWith(color: scheme.onSurfaceVariant),
        ),
      );
    }
    return Tooltip(
      message: 'Open the rulebook at page $page',
      child: InkWell(
        key: ValueKey('play-card-page-$page'),
        onTap: () => open(page),
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label,
            style: style?.copyWith(
              color: scheme.primary,
              decoration: TextDecoration.underline,
            ),
          ),
        ),
      ),
    );
  }
}
