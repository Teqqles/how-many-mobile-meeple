/// One line of a play card, with the rulebook page it comes from, when known.
class CardLine {
  final String text;

  /// 1 is the rulebook PDF's first page.
  final int? page;

  const CardLine(this.text, {this.page});

  static CardLine? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final text = _text(json['text']);
    if (text == null) return null;
    return CardLine(text, page: _page(json['page']));
  }
}

/// One step of a [CardSequence].
class CardStep {
  final String text;

  /// Who acts, as the rulebook names them: "each player", "A then H".
  final String? who;

  /// When or how it applies: "skipped on round 1", "if applicable".
  final String? condition;

  final bool optional;
  final int? page;

  /// Sub-steps in order, or an option's add-ons.
  final List<CardLine> details;

  /// Names of other sequences that spell this step out, shown under it.
  final List<String> expands;

  const CardStep(
    this.text, {
    this.who,
    this.condition,
    this.optional = false,
    this.page,
    this.details = const [],
    this.expands = const [],
  });

  static CardStep? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final text = _text(json['text']);
    if (text == null) return null;
    return CardStep(
      text,
      who: _text(json['who']),
      condition: _text(json['condition']),
      optional: json['optional'] == true,
      page: _page(json['page']),
      details: _lines(json['details']),
      expands: _list(json['expands'], _text),
    );
  }
}

/// How a sequence's steps are taken.
enum StepOrder {
  inOrder,
  anyOrder,

  /// The steps are options to pick from.
  choose;

  static StepOrder parse(Object? json) => switch (json) {
    'any_order' => anyOrder,
    'choose' => choose,
    _ => inOrder,
  };
}

/// A run of steps, such as a round, a turn, a phase or combat.
class CardSequence {
  final String name;

  /// When it is used, if not always: "chapters 3 and 4", "2 players".
  final String? appliesTo;

  final StepOrder order;

  /// With [StepOrder.choose], how many: "up to 1".
  final String? choose;

  final List<CardStep> steps;

  const CardSequence(
    this.name,
    this.steps, {
    this.appliesTo,
    this.order = StepOrder.inOrder,
    this.choose,
  });

  static CardSequence? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final name = _text(json['name']);
    final steps = _list(json['steps'], CardStep.tryParse);
    if (name == null || steps.isEmpty) return null;
    return CardSequence(
      name,
      steps,
      appliesTo: _text(json['applies_to']),
      order: StepOrder.parse(json['order']),
      choose: _text(json['choose']),
    );
  }
}

/// A rule, or what a symbol means: a name and one line on it.
class CardEntry {
  final String name;
  final String text;
  final int? page;

  const CardEntry(this.name, this.text, {this.page});

  static CardEntry? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final name = _text(json['name']);
    final text = _text(json['text']);
    if (name == null || text == null) return null;
    return CardEntry(name, text, page: _page(json['page']));
  }
}

/// A quick reference for a game, made from its rulebook, for people who have
/// learned it: its turn order, the rules needed mid-game and what its symbols
/// mean, as far as the rulebook gives them. Any part can be missing.
class PlayCard {
  final String? edition;
  final String? players;
  final String? goal;
  final CardLine? gameEnd;
  final String? turnSummary;
  final List<CardSequence> sequences;
  final List<CardEntry> rules;
  final List<CardEntry> symbols;
  final List<CardLine> setup;
  final List<CardLine> scoring;
  final List<CardLine> oftenForgotten;

  const PlayCard({
    this.edition,
    this.players,
    this.goal,
    this.gameEnd,
    this.turnSummary,
    this.sequences = const [],
    this.rules = const [],
    this.symbols = const [],
    this.setup = const [],
    this.scoring = const [],
    this.oftenForgotten = const [],
  });

  /// Null unless [json] is a card with something worth showing. Malformed
  /// parts are dropped rather than failing the whole card. The API's
  /// `uncertain` notes are for reviewers, so they are not read.
  static PlayCard? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final card = PlayCard(
      edition: _text(json['edition']),
      players: _text(json['players']),
      goal: _text(json['goal']),
      gameEnd: CardLine.tryParse(json['game_end']),
      turnSummary: _text(json['turn_summary']),
      sequences: _list(json['sequences'], CardSequence.tryParse),
      rules: _list(json['rules'], CardEntry.tryParse),
      symbols: _list(json['symbols'], CardEntry.tryParse),
      setup: _lines(json['setup']),
      scoring: _lines(json['scoring']),
      oftenForgotten: _lines(json['often_forgotten']),
    );
    return card._hasRules ? card : null;
  }

  /// The sequence named [name], if the card has one.
  CardSequence? sequenceNamed(String name) {
    final wanted = name.toLowerCase();
    for (final sequence in sequences) {
      if (sequence.name.toLowerCase() == wanted) return sequence;
    }
    return null;
  }

  /// The sequences to show at the top level: those no step opens into. A card
  /// whose sequences all open into each other shows them all.
  List<CardSequence> get topSequences {
    final expanded = {
      for (final sequence in sequences)
        for (final step in sequence.steps)
          for (final name in step.expands) name.toLowerCase(),
    };
    final top = sequences
        .where((s) => !expanded.contains(s.name.toLowerCase()))
        .toList(growable: false);
    return top.isEmpty ? sequences : top;
  }

  // Edition and player count describe a card; on their own they teach nothing.
  bool get _hasRules =>
      goal != null ||
      gameEnd != null ||
      turnSummary != null ||
      sequences.isNotEmpty ||
      rules.isNotEmpty ||
      symbols.isNotEmpty ||
      setup.isNotEmpty ||
      scoring.isNotEmpty ||
      oftenForgotten.isNotEmpty;
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

int? _page(Object? value) => value is int && value > 0 ? value : null;

List<CardLine> _lines(Object? json) => _list(json, CardLine.tryParse);

List<T> _list<T>(Object? json, T? Function(Object?) parse) => json is List
    ? json.map(parse).whereType<T>().toList(growable: false)
    : const [];
