import 'package:how_many_mobile_meeple/model/play_card.dart';

/// A link to a game's rulebook, or to a video teaching it.
class GuideLink {
  final Uri url;

  /// A video's channel, or the kind of site holding a rulebook.
  final String? source;

  /// A video's title, or a rulebook's edition.
  final String? detail;

  const GuideLink({required this.url, this.source, this.detail});

  /// Null unless [json] holds a web address that can be opened.
  static GuideLink? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final address = json['url'];
    final url = address is String ? Uri.tryParse(address) : null;
    if (url == null || url.host.isEmpty) return null;
    if (!url.isScheme('https') && !url.isScheme('http')) return null;
    return GuideLink(
      url: url,
      source: _text(json['source']),
      detail: _text(json['detail']),
    );
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  /// The YouTube video this links to, or null if it is not one; so the app
  /// knows it can play it itself.
  String? get youTubeId {
    final host = url.host.toLowerCase();
    final segments = url.pathSegments.where((s) => s.isNotEmpty).toList();
    final String? candidate;
    if (host == 'youtu.be') {
      candidate = segments.firstOrNull;
    } else if (_isYouTubeHost(host)) {
      candidate = switch (segments) {
        ['watch'] => url.queryParameters['v'],
        ['embed' || 'shorts' || 'live', final id, ...] => id,
        _ => null,
      };
    } else {
      candidate = null;
    }
    return candidate != null && _videoId.hasMatch(candidate) ? candidate : null;
  }

  /// Sites whose PDFs refuse to show inside another site's page.
  static const _unframeableHosts = [
    'alderac.com',
    'iellogames.com',
    'munchkin.game',
    'riograndegames.com',
    'lookout-spiele.de',
    'fantasyflightgames.com',
    'rebel.pl',
  ];

  /// Whether this is a PDF the app can show in a window of its own, going by
  /// its address: a direct link, over https as the app is, from a site not
  /// known to refuse.
  bool get isFrameablePdf =>
      url.isScheme('https') &&
      url.path.toLowerCase().endsWith('.pdf') &&
      !_isOnAny(_unframeableHosts, url.host.toLowerCase());

  static final _videoId = RegExp(r'^[A-Za-z0-9_-]{11}$');

  static bool _isYouTubeHost(String host) =>
      _isOnAny(const ['youtube.com', 'youtube-nocookie.com'], host);

  static bool _isOnAny(List<String> domains, String host) =>
      domains.any((domain) => host == domain || host.endsWith('.$domain'));
}

/// What is published to help learn a game. Any part can be missing.
class GameGuides {
  final GuideLink? rulebook;
  final GuideLink? howToPlay;
  final PlayCard? playCard;

  const GameGuides({this.rulebook, this.howToPlay, this.playCard});

  factory GameGuides.fromJson(Map<String, dynamic> json) => GameGuides(
    rulebook: GuideLink.tryParse(json['rulebook']),
    howToPlay: GuideLink.tryParse(json['how_to_play']),
    playCard: PlayCard.tryParse(json['play_card']),
  );

  bool get isEmpty => rulebook == null && howToPlay == null && playCard == null;
}
