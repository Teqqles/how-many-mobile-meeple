enum SortableGameField { name, maxPlaytime, rating, weight, plays }

class Game {
  final int id;
  final String name;
  final int maxPlayers;
  final int minPlayers;
  final int maxPlaytime;
  final String imageUrl;
  final String? thumbnail;
  final double averageRating;
  final double averageWeight;

  /// The date this game entered the owner's collection. Null when the backend
  /// reported no date or a whitelist omitted the field.
  final DateTime? lastModified;

  /// The game's mechanics, e.g. "Worker Placement". Empty unless the fetch
  /// whitelisted `mechanics`; the game night asks for it so slots can filter
  /// on mechanic locally.
  final List<String> mechanics;

  /// How many expansions for this game the source's owner has. Zero for a
  /// geeklist or hotlist, or unless the fetch whitelisted `owned_expansions`.
  final int ownedExpansions;

  /// True when BGG lists this game as an expansion. False unless the fetch
  /// whitelisted `expansion`.
  final bool isExpansion;

  /// For an expansion, the ids of the base games it expands. Empty unless the
  /// fetch whitelisted `expands`; the game night asks for it to suggest an
  /// owned expansion for the main game.
  final List<int> expands;

  Game({
    required this.id,
    required this.name,
    required this.maxPlayers,
    required this.minPlayers,
    required this.maxPlaytime,
    required this.imageUrl,
    this.thumbnail,
    required this.averageRating,
    required this.averageWeight,
    this.lastModified,
    this.mechanics = const [],
    this.ownedExpansions = 0,
    this.isExpansion = false,
    this.expands = const [],
  });

  /// The game's own player counts, as a range.
  ({int min, int max}) get playerRange => (min: minPlayers, max: maxPlayers);

  factory Game.fromJson(Map<String, dynamic> json) {
    return Game(
      id: json['id'],
      name: json['name'],
      maxPlayers: json['maxplayers'] ?? 0,
      minPlayers: json['minplayers'] ?? 0,
      maxPlaytime: json['maxplaytime'] ?? 0,
      imageUrl: json['image'] ?? '',
      thumbnail: json['thumbnail'],
      averageRating: (json['stats']?['average'] ?? 0).toDouble(),
      averageWeight: (json['stats']?['averageweight'] ?? 0).toDouble(),
      lastModified: _parseLastModified(json['lastmodified']),
      mechanics: _parseMechanics(json['mechanics']),
      ownedExpansions: switch (json['owned_expansions']) {
        final int count => count,
        _ => 0,
      },
      isExpansion: json['expansion'] == true,
      expands: _parseIds(json['expands']),
    );
  }

  static List<int> _parseIds(Object? value) {
    if (value is! List) return const [];
    return value.whereType<int>().toList();
  }

  static List<String> _parseMechanics(Object? value) {
    if (value is! List) return const [];
    return value.whereType<String>().toList();
  }

  static DateTime? _parseLastModified(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  @override
  String toString() {
    return "$name ($id), $minPlayers, $maxPlayers";
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Game && toString() == other.toString();

  @override
  int get hashCode => toString().hashCode;
}
