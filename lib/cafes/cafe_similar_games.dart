import '../model/recommendation.dart';
import '../services/service_locator.dart';
import 'cafe_directory.dart';
import 'cafe_library.dart';
import 'cafe_request.dart';

/// How far down the games most like another to look for ones the cafe has. Even
/// a big library holds only one or two of the first hundred.
const int _searched = 500;

const int _shown = 10;

/// The games most like [gameId] in the library of the cafe [cafeId], closest
/// first; none for a cafe that isn't listed.
Future<List<Recommendation>> similarGamesAtCafe(
  String cafeId,
  int gameId, {
  required RecommendationsFetcher fetcher,
  CafeDirectory? directory,
}) async {
  final cafe = await (directory ?? CafeDirectory.instance).find(cafeId);
  if (cafe == null) return const [];
  final (library, similar) = await (
    CafeLibrary.everyGame(cafeRequest(cafe)),
    fetcher.fetchRecommendations(
      gameIds: [gameId],
      headers: const {},
      limit: _searched,
    ),
  ).wait;
  final atCafe = {for (final game in library.games) game.id};
  return similar
      .where((game) => atCafe.contains(game.gameId))
      .take(_shown)
      .toList();
}
