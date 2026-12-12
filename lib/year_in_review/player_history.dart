import 'package:how_many_mobile_meeple/api/plays_service.dart';
import 'package:how_many_mobile_meeple/api/prefetch_service.dart';
import 'package:how_many_mobile_meeple/model/collection_snapshot.dart';
import 'package:how_many_mobile_meeple/model/game_play.dart';
import 'package:how_many_mobile_meeple/model/model.dart';

/// Someone else's plays, loaded from BGG for a link to their Year in Review.
/// Their collection comes separately (see [loadCollection]): a big one can
/// take minutes on a first visit, and the story doesn't wait for it.
class PlayerHistory {
  final List<GamePlay> plays;

  /// False while BGG is still gathering the plays: worth loading again,
  /// after [retryAfterSeconds] when BGG says.
  final bool complete;
  final int retryAfterSeconds;

  const PlayerHistory({
    required this.plays,
    this.complete = true,
    this.retryAfterSeconds = 0,
  });

  /// [username]'s plays. Asks the API to prefetch their plays and collection
  /// first, so neither request has to load a big history in one go.
  static Future<PlayerHistory> load(
    String username, {
    Map<int, String> thumbnails = const {},
  }) async {
    await PrefetchService.warmPlayer(username);
    final played = await PlaysService.fetchPlays(username);
    return PlayerHistory(
      plays: AppModel.bggGamePlays(
        played.plays,
        username: username,
        thumbnails: thumbnails,
      ),
      complete: played.complete,
      retryAfterSeconds: played.retryAfterSeconds,
    );
  }

  /// [username]'s collection; waits while the API prefetches it.
  static Future<CollectionSnapshot> loadCollection(String username) async {
    await PrefetchService.warmPlayer(username);
    return CollectionSnapshot.fromJson(
      (await AppModel.fetchCollection(username)).items,
    );
  }
}
