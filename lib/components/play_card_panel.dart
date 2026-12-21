import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/model/play_card.dart';

/// Opens the rulebook at a page.
typedef PageOpener = void Function(int page);

/// A game's play card as a "Quick reference" panel, folded until tapped:
/// the goal and how it ends, the turn order, key rules, what the symbols
/// mean and what people forget, with setup and scoring folded away.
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
    if (card.turnSummary != null || card.sequences.isNotEmpty)
      _Section('Turn order', [
        if (card.turnSummary != null) _Prose(card.turnSummary!),
        for (final sequence in card.topSequences)
          _SequenceView(
            sequence: sequence,
            card: card,
            openPage: openPage,
            opened: {sequence.name.toLowerCase()},
          ),
      ]),
    if (card.rules.isNotEmpty)
      _Section('Rules', [
        for (final rule in card.rules) _EntryLine(rule, openPage),
      ]),
    if (card.symbols.isNotEmpty)
      _Section('Symbols', [
        for (final symbol in card.symbols) _EntryLine(symbol, openPage),
      ]),
    if (card.oftenForgotten.isNotEmpty)
      _Section('Often forgotten', [
        for (final line in card.oftenForgotten)
          _Line(line, openPage, marker: '!'),
      ], highlight: true),
    if (card.setup.isNotEmpty || card.scoring.isNotEmpty)
      _SetupAndScoring(card: card, openPage: openPage),
  ];
}

/// Setup and scoring matter less mid-game, so they stay folded.
class _SetupAndScoring extends StatelessWidget {
  final PlayCard card;
  final PageOpener? openPage;

  const _SetupAndScoring({required this.card, required this.openPage});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: ExpansionTile(
        key: const ValueKey('play-card-setup-scoring'),
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
          'Setup and scoring',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
        children: [
          if (card.setup.isNotEmpty)
            _Section('Setup', [
              for (final (index, line) in card.setup.indexed)
                _Line(line, openPage, marker: '${index + 1}.'),
            ]),
          if (card.scoring.isNotEmpty)
            _Section('Scoring', [
              for (final line in card.scoring) _Line(line, openPage),
            ]),
        ],
      ),
    );
  }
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

/// A sequence: its name, when it applies, how its steps are taken, then the
/// steps, numbered when in order. A step that opens into another sequence
/// shows that sequence under it, once: [opened] stops a loop.
class _SequenceView extends StatelessWidget {
  static const int maxDepth = 3;

  final CardSequence sequence;
  final PlayCard card;
  final PageOpener? openPage;
  final Set<String> opened;
  final int depth;

  const _SequenceView({
    required this.sequence,
    required this.card,
    required this.openPage,
    required this.opened,
    this.depth = 0,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final howTaken = switch (sequence.order) {
      StepOrder.inOrder => null,
      StepOrder.anyOrder => 'In any order',
      StepOrder.choose => 'Choose ${sequence.choose ?? 'one'}',
    };
    return Padding(
      padding: EdgeInsets.only(top: 6, left: depth == 0 ? 0 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                sequence.name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (sequence.appliesTo != null)
                _Tag(
                  sequence.appliesTo!,
                  scheme.secondaryContainer,
                  scheme.onSecondaryContainer,
                ),
            ],
          ),
          if (howTaken != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                howTaken,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          const SizedBox(height: 2),
          for (final (index, step) in sequence.steps.indexed) ...[
            _StepLine(
              step,
              openPage,
              marker: switch (sequence.order) {
                StepOrder.inOrder => '${index + 1}.',
                StepOrder.anyOrder => '•',
                StepOrder.choose => '◇',
              },
            ),
            for (final detail in step.details)
              Padding(
                padding: const EdgeInsets.only(left: 20),
                child: _Line(detail, openPage, marker: '–'),
              ),
            if (depth < maxDepth)
              for (final name in step.expands)
                if (!opened.contains(name.toLowerCase()))
                  if (card.sequenceNamed(name) case final inner?)
                    _SequenceView(
                      sequence: inner,
                      card: card,
                      openPage: openPage,
                      opened: {...opened, name.toLowerCase()},
                      depth: depth + 1,
                    ),
          ],
        ],
      ),
    );
  }
}

/// A step: who acts, what they do, when it applies, and whether it may be
/// skipped, ending in its rulebook page.
class _StepLine extends StatelessWidget {
  final CardStep step;
  final PageOpener? openPage;
  final String marker;

  const _StepLine(this.step, this.openPage, {required this.marker});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.bodyMedium;
    final muted = style?.copyWith(color: scheme.onSurfaceVariant);
    final page = step.page;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 20, child: Text(marker, style: style)),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: style,
                children: [
                  if (step.who != null)
                    TextSpan(
                      text: '${step.who}: ',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  TextSpan(text: step.text),
                  if (step.condition != null)
                    TextSpan(text: ' (${step.condition})', style: muted),
                  if (step.optional)
                    TextSpan(
                      text: ' · optional',
                      style: muted?.copyWith(fontStyle: FontStyle.italic),
                    ),
                ],
              ),
            ),
          ),
          if (page != null) _PageLink(page, openPage, scheme),
        ],
      ),
    );
  }
}

/// A rule or symbol: its name in bold, then one line on it.
class _EntryLine extends StatelessWidget {
  final CardEntry entry;
  final PageOpener? openPage;

  const _EntryLine(this.entry, this.openPage);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final page = entry.page;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                style: theme.textTheme.bodyMedium,
                children: [
                  TextSpan(
                    text: '${entry.name}: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: entry.text),
                ],
              ),
            ),
          ),
          if (page != null) _PageLink(page, openPage, theme.colorScheme),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const _Tag(this.label, this.background, this.foreground);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: foreground),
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
