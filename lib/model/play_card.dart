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
    final page = json['page'];
    return CardLine(text, page: page is int && page > 0 ? page : null);
  }
}

/// A named part of a turn, such as an action phase, and what happens in it.
class CardPhase {
  final String name;
  final List<CardLine> steps;

  const CardPhase(this.name, this.steps);

  static CardPhase? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final name = _text(json['name']);
    final steps = _lines(json['steps']);
    if (name == null || steps.isEmpty) return null;
    return CardPhase(name, steps);
  }
}

/// A reminder of how a game plays, made from its rulebook, for people who
/// have learned it. Any part can be missing.
class PlayCard {
  final String? edition;
  final String? players;
  final String? goal;
  final CardLine? gameEnd;
  final List<CardLine> setup;
  final String? turnSummary;
  final List<CardPhase> phases;
  final List<CardLine> scoring;
  final List<CardLine> oftenForgotten;

  const PlayCard({
    this.edition,
    this.players,
    this.goal,
    this.gameEnd,
    this.setup = const [],
    this.turnSummary,
    this.phases = const [],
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
      setup: _lines(json['setup']),
      turnSummary: _text(json['turn_summary']),
      phases: _list(json['phases'], CardPhase.tryParse),
      scoring: _lines(json['scoring']),
      oftenForgotten: _lines(json['often_forgotten']),
    );
    return card._hasRules ? card : null;
  }

  // Edition and player count describe a card; on their own they teach nothing.
  bool get _hasRules =>
      goal != null ||
      gameEnd != null ||
      turnSummary != null ||
      setup.isNotEmpty ||
      phases.isNotEmpty ||
      scoring.isNotEmpty ||
      oftenForgotten.isNotEmpty;
}

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

List<CardLine> _lines(Object? json) => _list(json, CardLine.tryParse);

List<T> _list<T>(Object? json, T? Function(Object?) parse) => json is List
    ? json.map(parse).whereType<T>().toList(growable: false)
    : const [];
