@Tags(['unit'])
library;

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/thumbnail_lookups.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryStore implements ThumbnailStore {
  final Completer<Map<int, String>> loaded = Completer();
  Map<int, String>? saved;

  @override
  Future<Map<int, String>> load() => loaded.future;

  @override
  Future<void> save(Map<int, String> thumbnails) async => saved = thumbnails;
}

void main() {
  late Map<int, Completer<String?>> pending;
  late List<int> started;
  late ThumbnailLookups lookups;

  setUp(() {
    pending = {};
    started = [];
    lookups = ThumbnailLookups((gameId) {
      started.add(gameId);
      return (pending[gameId] = Completer<String?>()).future;
    }, concurrency: 2);
  });

  void requestAll(List<int> ids) => ids.forEach(lookups.request);

  test('runs at most the concurrency limit at once', () {
    requestAll([1, 2, 3, 4]);
    expect(started, hasLength(2));
  });

  test('serves the newest waiting request first', () async {
    requestAll([1, 2, 3, 4, 5]);
    expect(started, [1, 2]);

    pending[1]!.complete('one.jpg');
    await pumpEventQueue();

    expect(started, [1, 2, 5]);
    expect(lookups[1], 'one.jpg');
  });

  test('notifies listeners of each thumbnail found', () async {
    var notified = 0;
    lookups.addListener(() => notified++);
    requestAll([1, 2]);

    pending[1]!.complete('one.jpg');
    pending[2]!.complete(null);
    await pumpEventQueue();

    expect(notified, 1);
  });

  test('a cancelled request never starts', () async {
    requestAll([1, 2, 3]);
    lookups.cancel(3);
    pending[1]!.complete(null);
    await pumpEventQueue();

    expect(started, [1, 2]);
  });

  test('looks each game up once, even after a failure', () async {
    lookups.request(1);
    pending[1]!.completeError(Exception('BGG down'));
    await pumpEventQueue();
    lookups.request(1);

    expect(started, [1]);
    expect(lookups[1], isNull);
  });

  test('a repeated waiting request is not queued twice', () async {
    requestAll([1, 2, 3, 3]);
    pending[1]!.complete(null);
    pending[2]!.complete(null);
    await pumpEventQueue();

    expect(started, [1, 2, 3]);
  });

  test('after dispose nothing new starts and nothing is kept', () async {
    requestAll([1, 2, 3]);
    lookups.dispose();
    pending[1]!.complete('one.jpg');
    await pumpEventQueue();

    expect(started, [1, 2]);
    expect(lookups[1], isNull);
  });

  group('with a store', () {
    late _MemoryStore store;

    setUp(() {
      store = _MemoryStore();
      lookups = ThumbnailLookups((gameId) {
        started.add(gameId);
        return (pending[gameId] = Completer<String?>()).future;
      }, store: store);
    });

    test('starts no lookup until saved thumbnails are restored', () async {
      requestAll([1, 2]);
      expect(started, isEmpty);

      store.loaded.complete({1: 'saved.jpg'});
      await pumpEventQueue();

      expect(lookups[1], 'saved.jpg');
      expect(started, [2]);
    });

    test('saves each thumbnail found', () async {
      store.loaded.complete({1: 'saved.jpg'});
      await pumpEventQueue();
      lookups.request(2);
      pending[2]!.complete('two.jpg');
      await pumpEventQueue();

      expect(store.saved, {1: 'saved.jpg', 2: 'two.jpg'});
    });

    test('looks thumbnails up when restoring fails', () async {
      lookups.request(1);
      store.loaded.completeError(Exception('corrupt'));
      await pumpEventQueue();

      expect(started, [1]);
    });
  });

  test('PrefsThumbnailStore round-trips through SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    const store = PrefsThumbnailStore();

    expect(await store.load(), isEmpty);
    await store.save({1: 'one.jpg', 22: 'two.jpg'});
    expect(await store.load(), {1: 'one.jpg', 22: 'two.jpg'});
  });
}
