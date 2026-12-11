import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Finds a game's thumbnail URL by its BGG id; null if it has none.
typedef ThumbnailLookup = Future<String?> Function(int gameId);

/// Keeps found thumbnails between visits, so each game is looked up once.
abstract class ThumbnailStore {
  Future<Map<int, String>> load();
  Future<void> save(Map<int, String> thumbnails);
}

/// [ThumbnailStore] in SharedPreferences, as one JSON map of id to URL.
class PrefsThumbnailStore implements ThumbnailStore {
  static const String key = 'looked_up_thumbnails';

  const PrefsThumbnailStore();

  @override
  Future<Map<int, String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(key);
    if (saved == null) return {};
    return {
      for (final MapEntry(:key, :value)
          in (jsonDecode(saved) as Map<String, dynamic>).entries)
        int.parse(key): value as String,
    };
  }

  @override
  Future<void> save(Map<int, String> thumbnails) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({for (final e in thumbnails.entries) '${e.key}': e.value}),
    );
  }
}

/// Thumbnails looked up on demand, for games shown without one (played but
/// not in the collection), as their rows come on screen.
///
/// At most [concurrency] lookups run at once. Waiting requests are served
/// newest first, so after a fast scroll the rows now in view load before the
/// ones scrolled past, and a row that leaves the screen before its lookup
/// starts can [cancel] it. Each game is looked up at most once a visit: a
/// failed lookup is not retried until the next, the row keeps its
/// placeholder.
///
/// Listeners - the thumbnails waiting on a lookup - hear of each one found,
/// so an arrival rebuilds those thumbnails rather than whole pages.
///
/// With a [ThumbnailStore], thumbnails found on earlier visits are restored
/// first - no lookup starts until they are - and each new find is saved.
class ThumbnailLookups extends ChangeNotifier {
  final ThumbnailLookup _lookUp;
  final ThumbnailStore? _store;
  final int concurrency;

  final Map<int, String> _found = {};
  final List<int> _waiting = [];
  final Set<int> _started = {};
  int _running = 0;
  bool _disposed = false;
  bool _restored;

  ThumbnailLookups(this._lookUp, {ThumbnailStore? store, this.concurrency = 6})
    : _store = store,
      _restored = store == null {
    if (store != null) unawaited(_restore(store));
  }

  /// The thumbnail found for [gameId], if any.
  String? operator [](int gameId) => _found[gameId];

  /// Queues a lookup for [gameId] unless one is waiting or has already run.
  void request(int gameId) {
    if (_disposed || _found.containsKey(gameId) || _started.contains(gameId)) {
      return;
    }
    _waiting
      ..remove(gameId)
      ..add(gameId);
    _startNext();
  }

  /// Drops a waiting lookup; one already running finishes.
  void cancel(int gameId) => _waiting.remove(gameId);

  @override
  void dispose() {
    _disposed = true;
    _waiting.clear();
    super.dispose();
  }

  Future<void> _restore(ThumbnailStore store) async {
    try {
      final saved = await store.load();
      for (final MapEntry(:key, :value) in saved.entries) {
        _found.putIfAbsent(key, () => value);
      }
    } catch (_) {
      // Nothing restored: the thumbnails are looked up again.
    }
    if (_disposed) return;
    _restored = true;
    _waiting.removeWhere(_found.containsKey);
    if (_found.isNotEmpty) notifyListeners();
    _startNext();
  }

  void _startNext() {
    while (_restored && _running < concurrency && _waiting.isNotEmpty) {
      final gameId = _waiting.removeLast();
      _started.add(gameId);
      _running++;
      unawaited(_run(gameId));
    }
  }

  Future<void> _run(int gameId) async {
    String? thumbnail;
    try {
      thumbnail = await _lookUp(gameId);
    } catch (_) {
      // A missing thumbnail is cosmetic: keep the placeholder.
    }
    _running--;
    if (_disposed) return;
    if (thumbnail != null) {
      _found[gameId] = thumbnail;
      notifyListeners();
      unawaited(_store?.save(Map.of(_found)).catchError((_) {}));
    }
    _startNext();
  }
}
