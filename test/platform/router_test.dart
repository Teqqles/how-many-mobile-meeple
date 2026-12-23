@Tags(['unit'])
library;

import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;
import 'package:test/test.dart';

void main() {
  final config = r.Router.router.configuration;

  RouteMatchList match(String location) =>
      config.findMatch(Uri.parse(location));

  group('GoRouter route matching', () {
    for (final location in <String>[
      '/',
      '/gameNight',
      '/gameNight/teqqles',
      '/gameNight/teqqles?gameNightLineup=822-243759-251661-223770',
      '/list',
      '/list/teqqles?maxPlayers=4',
      '/random',
      '/random/teqqles',
      '/settings',
      '/favourites',
      '/ignored',
      '/play-log',
      '/insights',
      '/about',
      '/help',
      '/help/home',
      '/shelf-of-shame',
      '/shelf-of-shame/testuser',
      '/shelf-of-shame/user%20name',
      '/year-in-review',
      '/year-in-review/teqqles',
      '/year-in-review/teqqles/2026',
      '/cafe',
      '/cafe/dice-and-dough-leeds',
      '/cafe/dice-and-dough-leeds/game/174430',
      '/game/174430',
      '/game/Wingspan/174430',
    ]) {
      test('matches $location', () {
        expect(match(location).isError, isFalse);
      });
    }

    test('game detail exposes the id path parameter', () {
      expect(match('/game/Wingspan/174430').pathParameters['id'], '174430');
      expect(match('/game/174430').pathParameters['id'], '174430');
    });

    test('shelf of shame exposes the user path parameter', () {
      expect(
        match('/shelf-of-shame/testuser').pathParameters['user'],
        'testuser',
      );
    });

    test('year in review exposes the user and year', () {
      final params = match('/year-in-review/teqqles/2026').pathParameters;
      expect(params['user'], 'teqqles');
      expect(params['year'], '2026');
    });

    test('a cafe link is a page, not a collection', () {
      expect(r.Router.isPageRoute('/cafe'), isTrue);
      expect(
        r.Router.isPageRoute(r.Router.cafePath('dice-and-dough-leeds')),
        isTrue,
      );
      expect(r.Router.isPageRoute('/cafelover'), isFalse);
    });

    test('builds year in review paths', () {
      expect(r.Router.yearInReviewPath(), '/year-in-review');
      expect(
        r.Router.yearInReviewPath(username: 'teqqles'),
        '/year-in-review/teqqles',
      );
      expect(
        r.Router.yearInReviewPath(username: 'user name', year: 2026),
        '/year-in-review/user%20name/2026',
      );
    });

    test(
      'an unknown path fails to match, falling back to the error builder',
      () {
        expect(match('/unknown/deep/path').isError, isTrue);
      },
    );
  });
}
