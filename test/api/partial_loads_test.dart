@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/partial_loads.dart';

http.Response _partial({String? progress, String? retryAfter}) => http.Response(
  '[]',
  200,
  headers: {
    'bgg-complete': 'false',
    'bgg-progress': ?progress,
    'retry-after': ?retryAfter,
  },
);

final _complete = http.Response('[]', 200);

void main() {
  late DateTime now;
  late PartialLoads loads;

  setUp(() {
    now = DateTime(2026, 12, 12, 10);
    loads = PartialLoads(now: () => now);
  });

  test('has nothing loading at first', () {
    expect(loads.progress, isNull);
  });

  test('tracks a partial response with its progress', () {
    loads.record('/collection/a', _partial(progress: '1200/8172'));

    expect(loads.progress, (loaded: 1200, total: 8172));
  });

  test('sums progress over every source still loading', () {
    loads
      ..record('/collection/a', _partial(progress: '10/100'))
      ..record('/geeklist/1', _partial(progress: '5/20'));

    expect(loads.progress, (loaded: 15, total: 120));
  });

  test('has no total while any source has none', () {
    loads
      ..record('/collection/a', _partial(progress: '10/100'))
      ..record('/plays/a', _partial());

    expect(loads.progress, (loaded: 10, total: null));
  });

  test('stops tracking a source once it answers in full', () {
    loads
      ..record('/collection/a', _partial(progress: '10/100'))
      ..record('/collection/a', _complete);

    expect(loads.progress, isNull);
  });

  test('forgets a source nobody came back for', () {
    loads.record('/collection/a', _partial(progress: '10/100'));

    now = now.add(PartialLoads.forgetAfter + const Duration(seconds: 1));

    expect(loads.progress, isNull);
  });

  test(
    'tells listeners of each change, not of complete answers it never tracked',
    () {
      var notified = 0;
      loads.addListener(() => notified++);

      loads
        ..record('/collection/a', _complete)
        ..record('/collection/a', _partial())
        ..record('/collection/a', _complete);

      expect(notified, 2);
    },
  );

  test('asks again as soon as any source suggests', () {
    loads
      ..record('/collection/a', _partial(retryAfter: '20'))
      ..record('/geeklist/1', _partial(retryAfter: '45'));

    expect(loads.retryAfter, const Duration(seconds: 20));
  });

  test('asks again after 30 seconds without a usable Retry-After', () {
    loads.record('/collection/a', _partial(retryAfter: 'soon'));

    expect(loads.retryAfter, PartialLoads.defaultRetryAfter);
  });

  test('tells partial responses from complete ones', () {
    expect(PartialLoads.isPartial(_partial()), isTrue);
    expect(PartialLoads.isPartial(_complete), isFalse);
  });
}
