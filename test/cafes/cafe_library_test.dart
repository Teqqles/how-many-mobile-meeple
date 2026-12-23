@Tags(['unit'])
library;

import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_library.dart';
import 'package:how_many_mobile_meeple/model/game_request.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/items.dart';

import '../helpers/sync_mock_client.dart';

http.Response _games(List<int> ids, {bool complete = true}) => http.Response(
  jsonEncode([
    for (final id in ids) {'id': id, 'name': 'Game $id'},
  ]),
  200,
  headers: {if (!complete) 'bgg-complete': 'false'},
);

GameRequest _request([String players = '4']) => GameRequest(
  items: Items([Item('111', itemType: ItemType.geekList)]),
  headers: {'Bgg-Filter-Player-Count': players},
);

void main() {
  late CafeLibrary library;
  late List<http.Response> answers;
  late int asked;

  /// Whether each request took partial answers.
  late List<bool> accepted;

  setUp(() {
    PartialLoads.instance.reset();
    CafeLibrary.forgetAll();
    library = CafeLibrary();
    answers = [];
    asked = 0;
    accepted = [];
    HttpRetryClient.setTestClient(
      SyncMockClient((request) {
        asked++;
        accepted.add(request.headers.containsKey(PartialLoads.acceptHeader));
        return answers.removeAt(0);
      }),
    );
  });
  tearDown(() {
    HttpRetryClient.resetTestClient();
    PartialLoads.instance.reset();
  });

  /// The ids of the games showing, as text so records of them compare.
  String? ids() => library.games?.games.map((g) => g.id).join(',');

  test('loads a request once, and a changed one afresh', () {
    fakeAsync((async) {
      answers = [
        _games([1, 2]),
        _games([3]),
      ];
      library.load(_request());
      library.load(_request());
      async.flushMicrotasks();
      expect((ids(), asked), ('1,2', 1));

      library.load(_request('2'));
      expect(library.games, isNull);
      async.flushMicrotasks();
      expect((ids(), asked), ('3', 2));
      library.dispose();
    });
  });

  test('keeps a complete library for the next page that wants it', () {
    fakeAsync((async) {
      answers = [
        _games([1, 2]),
      ];
      library.load(_request());
      async.flushMicrotasks();

      final next = CafeLibrary()..load(_request());
      expect(next.games?.games.length, 2);
      var found = 0;
      CafeLibrary.everyGame(_request()).then((g) => found = g.games.length);
      async.flushMicrotasks();
      expect((found, asked), (2, 1));
      next.dispose();
      library.dispose();
    });
  });

  test('keeps a complete library that arrives after the answers change', () {
    fakeAsync((async) {
      answers = [
        _games([1, 2]),
        _games([1]),
      ];
      library
        ..load(_request('4'))
        ..load(_request('2'));
      async.flushMicrotasks();
      expect((ids(), asked), ('1', 2));

      library.load(_request('4'));
      expect((ids(), asked), ('1,2', 2));
      library.dispose();
    });
  });

  test('shares a library already on its way', () {
    fakeAsync((async) {
      answers = [
        _games([1, 2]),
      ];
      library.load(_request());
      var found = 0;
      CafeLibrary.everyGame(_request()).then((g) => found = g.games.length);
      async.flushMicrotasks();
      expect((found, asked), (2, 1));
      library.dispose();
    });
  });

  test('every game waits for the whole library', () {
    fakeAsync((async) {
      answers = [
        _games([1], complete: false),
        http.Response('', 202),
        _games([1, 2]),
      ];
      library.load(_request());
      var found = 0;
      CafeLibrary.everyGame(_request()).then((g) => found = g.games.length);
      async.flushMicrotasks();
      library.dispose();
      expect(found, 0);
      async.elapse(const Duration(seconds: 5));
      expect((found, asked), (2, 3));
      expect(accepted, [true, false, false]);
    });
  });

  test('shows part of a library, then the rest', () {
    fakeAsync((async) {
      answers = [
        http.Response('', 202),
        _games([1], complete: false),
        _games([1, 2]),
      ];
      library.load(_request());
      async.flushMicrotasks();
      expect(library.games, isNull);

      async.elapse(const Duration(seconds: 5));
      expect(ids(), '1');
      async.elapse(const Duration(minutes: 1));
      expect((ids(), asked), ('1,2', 3));
      library.dispose();
    });
  });

  test('keeps what it has when a later fetch fails, and tries again', () {
    fakeAsync((async) {
      answers = [
        _games([1], complete: false),
        http.Response('', 500),
        _games([1, 2]),
      ];
      library.load(_request());
      async.elapse(const Duration(seconds: 6));
      expect((ids(), library.failed), ('1', false));
      async.elapse(const Duration(minutes: 1));
      expect(ids(), '1,2');
      library.dispose();
    });
  });

  test('a failed first fetch can be retried', () {
    fakeAsync((async) {
      answers = [
        http.Response('', 500),
        _games([1]),
      ];
      library.load(_request());
      async.flushMicrotasks();
      expect(library.failed, isTrue);

      library.load(_request());
      async.flushMicrotasks();
      expect((ids(), library.failed), ('1', false));
      library.dispose();
    });
  });

  test('stops asking once disposed', () {
    fakeAsync((async) {
      answers = [
        _games([1], complete: false),
      ];
      library.load(_request());
      async.flushMicrotasks();
      library.dispose();
      async.elapse(const Duration(hours: 1));
      expect(asked, 1);
    });
  });
}
