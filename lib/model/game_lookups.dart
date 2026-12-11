import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Finds one fact about a game - its thumbnail URL, its playtime - by its
/// BGG id; null if it has none.
typedef GameLookup<T> = Future<T?> Function(int gameId);

/// Keeps found facts between visits, so each game is looked up once.
abstract class LookupStore<T> {
  Future<Map<int, T>> load();
  Future<void> save(Map<int, T> found);
}

/// [LookupStore] in SharedPreferences under [key], as one JSON map of id to
/// value. [T] must be a JSON value: a String or a number.
class PrefsLookupStore<T> implements LookupStore<T> {
  final String key;

  const PrefsLookupStore(this.key);

  @override
  Future<Map<int, T>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(key);
    if (saved == null) return {};
    return {
      for (final MapEntry(:key, :value)
          in (jsonDecode(saved) as Map<String, dynamic>).entries)
        int.parse(key): value as T,
    };
  }

  @override
  Future<void> save(Map<int, T> found) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode({for (final e in found.entries) '${e.key}': e.value}),
    );
  }
}

/// A fact about games looked up on demand - say thumbnails for played games
/// outside the collection, as their rows come on screen.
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
/// With a [LookupStore], facts found on earlier visits are restored
/// first - no lookup starts until they are - and each new find is saved.
class GameLookups<T> extends ChangeNotifier {
  final GameLookup<T> _lookUp;
  final LookupStore<T>? _store;
  final int concurrency;

  final Map<int, T> _found = {};
  final List<int> _waiting = [];
  final Set<int> _started = {};
  int _running = 0;
  bool _disposed = false;
  bool _restored;

  GameLookups(this._lookUp, {LookupStore<T>? store, this.concurrency = 6})
    : _store = store,
      _restored = store == null {
    if (store != null) unawaited(_restore(store));
  }

  /// What was found for [gameId], if anything.
  T? operator [](int gameId) => _found[gameId];

  /// How many games have something found: grows with each arrival.
  int get foundCount => _found.length;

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

  bool _saving = false;
  bool _saveAgain = false;

  /// Saves what's found, one save at a time: finds that land while a save
  /// is running go together in the next, not one write each - every save
  /// writes the whole map.
  void _scheduleSave() {
    if (_store == null) return;
    if (_saving) {
      _saveAgain = true;
      return;
    }
    unawaited(_save());
  }

  Future<void> _save() async {
    _saving = true;
    do {
      _saveAgain = false;
      try {
        await _store!.save(Map.of(_found));
      } catch (_) {
        // Not kept this time; looked up again on a later visit.
      }
    } while (_saveAgain);
    _saving = false;
  }

  Future<void> _restore(LookupStore<T> store) async {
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
    T? found;
    try {
      found = await _lookUp(gameId);
    } catch (_) {
      // A missing fact is cosmetic: callers carry on without it.
    }
    _running--;
    if (_disposed) return;
    if (found != null) {
      _found[gameId] = found;
      notifyListeners();
      _scheduleSave();
    }
    _startNext();
  }
}
