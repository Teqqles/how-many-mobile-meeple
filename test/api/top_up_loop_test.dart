@Tags(['unit'])
library;

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/api/top_up_loop.dart';

void main() {
  late PartialLoads loads;
  late TopUpLoop loop;
  late int topUps;
  late int gaveUp;

  setUp(() {
    loads = PartialLoads()
      ..record(
        '/collection/a',
        http.Response(
          '[]',
          200,
          headers: {'bgg-complete': 'false', 'bgg-progress': '1/9'},
        ),
      );
    loop = TopUpLoop(loads: loads);
    topUps = 0;
    gaveUp = 0;
  });

  tearDown(() => loop.cancel());

  void after({bool complete = false, bool empty = false}) => loop.after(
    complete: complete,
    empty: empty,
    topUp: () => topUps++,
    onGiveUp: () => gaveUp++,
  );

  test('does nothing once the fetch is complete', () {
    fakeAsync((async) {
      after(complete: true);
      async.elapse(const Duration(minutes: 1));
      expect(topUps, 0);
    });
  });

  test('comes back soon, then less often', () {
    fakeAsync((async) {
      after();
      async.elapse(const Duration(seconds: 4));
      expect(topUps, 0);
      async.elapse(const Duration(seconds: 1));
      expect(topUps, 1);

      after();
      async.elapse(const Duration(seconds: 9));
      expect(topUps, 1);
      async.elapse(const Duration(seconds: 1));
      expect(topUps, 2);
    });
  });

  test('starts the ramp over on restart', () {
    fakeAsync((async) {
      after();
      async.elapse(PartialLoads.firstTopUp);
      after();
      loop.restart();
      async.elapse(const Duration(minutes: 1));
      expect(topUps, 1, reason: 'restart cancels the pending top-up');

      after();
      async.elapse(PartialLoads.firstTopUp);
      expect(topUps, 2);
    });
  });

  test('gives up after waiting giveUpAfter in all', () {
    fakeAsync((async) {
      var rounds = 0;
      while (gaveUp == 0 && rounds < 1000) {
        after(empty: true);
        async.elapse(PartialLoads.firstTopUp);
        rounds++;
      }
      expect(gaveUp, 1);
      expect(
        rounds,
        PartialLoads.giveUpAfter.inSeconds ~/
                PartialLoads.firstTopUp.inSeconds +
            1,
      );
    });
  });
}
