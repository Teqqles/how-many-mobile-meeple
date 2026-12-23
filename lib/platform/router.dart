import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/app_events.dart';
import 'package:how_many_mobile_meeple/platform/deferred_load.dart';
import 'package:how_many_mobile_meeple/favourites/favourites_service.dart';
import 'package:how_many_mobile_meeple/favourites/ignored_games_service.dart';
import 'package:how_many_mobile_meeple/model/game.dart';
import 'package:how_many_mobile_meeple/model/game_night.dart';
import 'package:how_many_mobile_meeple/model/item.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:how_many_mobile_meeple/platform/common/not_found_page.dart';
import 'package:how_many_mobile_meeple/platform/pages.dart';
import 'package:how_many_mobile_meeple/platform/web/url_fragment_encoder.dart';

import 'package:how_many_mobile_meeple/about_page.dart' deferred as about;
import 'package:how_many_mobile_meeple/cafes/cafe_page.dart' deferred as cafe;
import 'package:how_many_mobile_meeple/cafes/cafe_picker_page.dart'
    deferred as cafe_picker;
import 'package:how_many_mobile_meeple/collection_insights/collection_insights_page.dart'
    deferred as collection_insights;
import 'package:how_many_mobile_meeple/favourites/game_list_page.dart'
    deferred as game_list;
import 'package:how_many_mobile_meeple/help/help_page.dart' deferred as help;
import 'package:how_many_mobile_meeple/platform/common/game_detail_page.dart'
    deferred as game_detail;
import 'package:how_many_mobile_meeple/play_log/play_log_page.dart'
    deferred as play_log;
import 'package:how_many_mobile_meeple/privacy/privacy_page.dart'
    deferred as privacy;
import 'package:how_many_mobile_meeple/settings_summary_page.dart'
    deferred as settings_page;
import 'package:how_many_mobile_meeple/play_log/shared_play_page.dart'
    deferred as shared_play;
import 'package:how_many_mobile_meeple/shelf_of_shame/shelf_of_shame_page.dart'
    deferred as shelf_of_shame;
import 'package:how_many_mobile_meeple/year_in_review/year_in_review_page.dart'
    deferred as year_in_review;

class Router {
  static const String homeRoute = '/';
  static const String listRoute = '/list';
  static const String randomRoute = '/random';
  static const String settingsRoute = '/settings';
  static const String gameDetailRoute = '/game';
  static const String expansionRoute = '/expansion';
  static const String favouritesRoute = '/favourites';
  static const String ignoredRoute = '/ignored';
  static const String playLogRoute = '/play-log';

  /// A play a friend shared, e.g. `/shared-play?p=<play>`.
  static const String sharedPlayRoute = '/shared-play';
  static const String aboutRoute = '/about';
  static const String helpRoute = '/help';
  static const String shelfOfShameRoute = '/shelf-of-shame';
  static const String insightsRoute = '/insights';
  static const String yearInReviewRoute = '/year-in-review';
  static const String privacyRoute = '/privacy';

  /// The board game cafe picker; `/cafe/<id>` is one cafe's own page, which
  /// printed QR codes point at.
  static const String cafeRoute = '/cafe';

  /// Path prefix for a shared Game Night link, e.g. `/gameNight/teqqles`. The
  /// prefix - not a query flag - is what puts the recipient in Game Night mode.
  static const String gameNightRoute = '/gameNight';

  /// Pages whose links never carry an encoded collection. A trailing segment
  /// on these is a page parameter (a game id, a username, a help section, a
  /// year), never a collection - reading it as one seeds a bogus source.
  /// A collection link can be any bare name (`/teqqles`), so a new page's
  /// route must be listed here too.
  static const List<String> pageRoutes = [
    settingsRoute,
    gameDetailRoute,
    expansionRoute,
    favouritesRoute,
    ignoredRoute,
    playLogRoute,
    sharedPlayRoute,
    aboutRoute,
    helpRoute,
    privacyRoute,
    shelfOfShameRoute,
    insightsRoute,
    yearInReviewRoute,
    cafeRoute,
  ];

  /// Whether [location] is one of [pageRoutes], bare or with parameters.
  static bool isPageRoute(String location) {
    final path = location.split('?').first;
    return pageRoutes.any(
      (route) => path == route || path.startsWith('$route/'),
    );
  }

  /// Bare routes that carry no encoded model. [UrlFragmentExtractor] uses this
  /// to tell a plain navigation target (`/list`, `/gameNight`) from a
  /// model-bearing deep link (`/list/<collection>?<settings>`). Only
  /// `/gameNight/<collection>` carries a shared lineup; bare `/gameNight` is
  /// only the mode-toggle mirror.
  static List<String> routeList = [
    randomRoute,
    listRoute,
    shelfOfShameRoute,
    insightsRoute,
    settingsRoute,
    homeRoute,
    gameNightRoute,
  ];

  /// The app's single [GoRouter]. Built once so its state (and the browser
  /// history it drives) survives widget rebuilds. Using the Router API gives us
  /// Flutter's [MultiEntryBrowserHistory], which maps browser back/forward to
  /// real Navigator pops - unlike the Navigator 1.0 API's single-entry history,
  /// which cancelled every popstate with `history.go(-1)` and bounced a
  /// re-visited tab off the app entirely.
  static final GoRouter router = _buildRouter();

  static GoRouter _buildRouter() {
    // Without this, go_router leaves the address bar on the previous location
    // for context.push, so drawer pages (favourites, play log, insights, etc.)
    // never appear in the URL. Keeps push's back-stack semantics.
    GoRouter.optionURLReflectsImperativeAPIs = true;
    return GoRouter(
      routes: _routes(),
      errorBuilder: (context, state) => NotFoundPage(location: state.uri),
    );
  }

  // Each model-bearing route (`/`, `/gameNight`, `/list`, `/random`) is
  // registered twice: bare, and with a `:payload` segment for the encoded
  // collection. Page widgets never read the payload - [AppModel] loads it from
  // the URL - so both variants build the same page. Keying pages by the full
  // location means re-visiting a different shared link remounts the page, which
  // re-runs its once-per-mount URL restore.
  static List<RouteBase> _routes() {
    final pages = Pages.platformPages();
    return [
      GoRoute(
        path: homeRoute,
        pageBuilder: (_, state) => _homePage(pages.homePage()),
      ),
      GoRoute(
        path: gameNightRoute,
        pageBuilder: (_, state) => _homePage(pages.homePage()),
      ),
      GoRoute(
        path: '$gameNightRoute/:payload',
        pageBuilder: (_, state) => page(state, pages.homePage()),
      ),
      GoRoute(
        path: listRoute,
        pageBuilder: (_, state) =>
            page(state, _deferred(pages.listGamesLoader, pages.listGamesPage)),
      ),
      GoRoute(
        path: '$listRoute/:payload',
        pageBuilder: (_, state) =>
            page(state, _deferred(pages.listGamesLoader, pages.listGamesPage)),
      ),
      GoRoute(
        path: randomRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(pages.randomGameLoader, pages.randomGamePage),
        ),
      ),
      GoRoute(
        path: '$randomRoute/:payload',
        pageBuilder: (_, state) => page(
          state,
          _deferred(pages.randomGameLoader, pages.randomGamePage),
        ),
      ),
      GoRoute(
        path: settingsRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            settings_page.loadLibrary,
            () => settings_page.SettingsSummaryPage(),
          ),
        ),
      ),
      GoRoute(
        path: favouritesRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            game_list.loadLibrary,
            () => game_list.GameListPage(
              title: 'Favourites',
              emptyIcon: Icons.favorite_border,
              emptyTitle: 'No favourites yet',
              emptyDescription: 'Swipe right on a game in the list or tap the heart on a game page to add favourites.',
              serviceFactory: FavouritesService.instance,
            ),
          ),
        ),
      ),
      GoRoute(
        path: ignoredRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            game_list.loadLibrary,
            () => game_list.GameListPage(
              title: 'Ignored Games',
              emptyIcon: Icons.visibility_off_outlined,
              emptyTitle: 'No ignored games',
              emptyDescription: 'Swipe left on a game in the list to hide it from future results.',
              serviceFactory: IgnoredGamesService.instance,
            ),
          ),
        ),
      ),
      GoRoute(
        path: playLogRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(play_log.loadLibrary, () => play_log.PlayLogPage()),
        ),
      ),
      GoRoute(
        path: sharedPlayRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            shared_play.loadLibrary,
            () => shared_play.SharedPlayPage(
              data: state.uri.queryParameters['p'],
            ),
          ),
        ),
      ),
      GoRoute(
        path: insightsRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            collection_insights.loadLibrary,
            () => collection_insights.CollectionInsightsPage(),
          ),
        ),
      ),
      GoRoute(
        path: yearInReviewRoute,
        pageBuilder: (_, state) => _yearInReviewPage(state),
      ),
      GoRoute(
        path: '$yearInReviewRoute/:user',
        pageBuilder: (_, state) => _yearInReviewPage(state),
      ),
      GoRoute(
        path: '$yearInReviewRoute/:user/:year',
        pageBuilder: (_, state) => _yearInReviewPage(state),
      ),
      GoRoute(
        path: aboutRoute,
        pageBuilder: (_, state) =>
            page(state, _deferred(about.loadLibrary, () => about.AboutPage())),
      ),
      GoRoute(
        path: privacyRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(privacy.loadLibrary, () => privacy.PrivacyPage()),
        ),
      ),
      GoRoute(
        path: cafeRoute,
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            cafe_picker.loadLibrary,
            () => cafe_picker.CafePickerPage(),
          ),
        ),
      ),
      GoRoute(
        path: '$cafeRoute/:id',
        pageBuilder: (_, state) => page(
          state,
          _deferred(
            cafe.loadLibrary,
            () => cafe.CafePage(
              cafeId: state.pathParameters['id']!,
              openedVia: CafeEntry.fromWireName(state.extra),
            ),
          ),
        ),
      ),
      // A game opened at a cafe: the same page without what is the user's own.
      GoRoute(
        path: '$cafeRoute/:id/game/:gameId',
        pageBuilder: (_, state) => _gameDetailPage(
          state,
          state.pathParameters['gameId'],
          cafeId: state.pathParameters['id'],
        ),
      ),
      GoRoute(
        path: helpRoute,
        pageBuilder: (_, state) => _helpPage(state, null),
      ),
      GoRoute(
        path: '$helpRoute/:section',
        pageBuilder: (_, state) =>
            _helpPage(state, state.pathParameters['section']),
      ),
      GoRoute(
        path: shelfOfShameRoute,
        pageBuilder: (_, state) => _shelfPage(state, null),
      ),
      GoRoute(
        path: '$shelfOfShameRoute/:user',
        pageBuilder: (_, state) => _shelfPage(
          state,
          Uri.decodeComponent(state.pathParameters['user']!),
        ),
      ),
      // A game detail link carries the game id in its last segment. It comes in
      // two shapes: `/game/<id>` and `/game/<name>/<id>`; the name segment is
      // decorative (readable/shareable), so both resolve on the id.
      GoRoute(
        path: '$gameDetailRoute/:id',
        pageBuilder: (_, state) =>
            _gameDetailPage(state, state.pathParameters['id']),
      ),
      GoRoute(
        path: '$gameDetailRoute/:name/:id',
        pageBuilder: (_, state) =>
            _gameDetailPage(state, state.pathParameters['id']),
      ),
      // An expansion has its own path but the same page, which shows the games
      // it expands once it loads.
      GoRoute(
        path: '$expansionRoute/:id',
        pageBuilder: (_, state) =>
            _gameDetailPage(state, state.pathParameters['id']),
      ),
      GoRoute(
        path: '$expansionRoute/:name/:id',
        pageBuilder: (_, state) =>
            _gameDetailPage(state, state.pathParameters['id']),
      ),
    ];
  }

  /// Keys the page by go_router's page key and the full location. The location
  /// remounts a re-visited shared link whose query changed; the page key keeps
  /// each push distinct, so pushing a location already on the stack (game,
  /// then its expansion, then the game again) does not give the Navigator two
  /// pages with one key.
  @visibleForTesting
  static Page<dynamic> page(GoRouterState state, Widget child) => MaterialPage(
    key: ValueKey('${state.pageKey.value}|${state.uri}'),
    child: child,
  );

  /// A fixed key shared by the bare `/` and `/gameNight` routes so toggling the
  /// mode rewrites the URL without remounting, keeping guided-flow step state.
  /// (The `/gameNight/<collection>` deep link still keys by location via [_page]
  /// so re-visiting a shared link remounts and re-reads its lineup.)
  static Page<dynamic> _homePage(Widget child) =>
      MaterialPage(key: const ValueKey('home'), child: child);

  static Page<dynamic> _helpPage(GoRouterState state, String? section) => page(
    state,
    _deferred(help.loadLibrary, () => help.HelpPage(initialSectionId: section)),
  );

  static Page<dynamic> _yearInReviewPage(GoRouterState state) => page(
    state,
    _deferred(
      year_in_review.loadLibrary,
      () => year_in_review.YearInReviewPage(
        username: switch (state.pathParameters['user']) {
          final user? => Uri.decodeComponent(user),
          null => null,
        },
        year: int.tryParse(state.pathParameters['year'] ?? ''),
      ),
    ),
  );

  /// The path to [username]'s Year in Review, at [year] if given; without a
  /// username, the primary player's own.
  static String yearInReviewPath({String? username, int? year}) => [
    yearInReviewRoute,
    if (username != null) ...[
      '/${Uri.encodeComponent(username)}',
      if (year != null) '/$year',
    ],
  ].join();

  static Page<dynamic> _shelfPage(GoRouterState state, String? username) =>
      page(
        state,
        _deferred(
          shelf_of_shame.loadLibrary,
          () => shelf_of_shame.ShelfOfShamePage(username: username),
        ),
      );

  static Page<dynamic> _gameDetailPage(
    GoRouterState state,
    String? idStr, {
    String? cafeId,
  }) {
    final gameId = int.tryParse(idStr ?? '');
    if (gameId == null) {
      return page(state, Pages.platformPages().homePage());
    }
    return page(
      state,
      _deferred(
        game_detail.loadLibrary,
        () => game_detail.GameDetailPage(gameId: gameId, cafeId: cafeId),
      ),
    );
  }

  /// The detail path for [game]: `/expansion/<name>/<id>` for an expansion,
  /// `/game/<name>/<id>` otherwise. Spaces in the name become `+`.
  static String gameDetailPath(Game game) => gameDetailPathFor(
    name: game.name,
    id: game.id,
    isExpansion: game.isExpansion,
  );

  /// [gameDetailPath] for a game known only by its name and id.
  static String gameDetailPathFor({
    required String name,
    required int id,
    bool isExpansion = false,
  }) {
    final route = isExpansion ? expansionRoute : gameDetailRoute;
    return '$route/${name.replaceAll(' ', '+')}/$id';
  }

  /// Encodes the current model (collection + settings) onto [name] as a
  /// clean-path location string, e.g. `/list/teqqles?maxPlayers=4`, for
  /// imperative navigation (`context.pushReplacement(location)`).
  static String encodeLocation(String name, AppModel model) {
    return UrlFragmentEncoder.encode(
      name,
      items: model.items,
      settings: model.settings,
    );
  }

  /// A full shareable URL for the current Game Night lineup, e.g.
  /// `https://host/gameNight/teqqles?gameNightLineup=...`. The `/gameNight` path
  /// prefix puts the recipient in Game Night mode, with the shared collection
  /// loaded and the games pinned (see GameNightView) - no `gameNightMode` flag
  /// needed.
  static String gameNightPermalink(
    AppModel model,
    GameNightLineup lineup, {
    Map<GameNightSlot, Item?> slotSources = const {},
  }) {
    final location = UrlFragmentEncoder.encode(
      gameNightRoute,
      items: model.items,
      settings: model.gameNightPermalinkSettings(
        lineup,
        slotSources: slotSources,
      ),
    );
    // location is a leading-slash path (+ query); join it to the current
    // origin. Building the string directly avoids Uri re-encoding the already
    // encoded settings query.
    return '${originOf(Uri.base)}$location';
  }

  /// A full shareable URL for the current search on [route] (list or random),
  /// e.g. `https://host/list/teqqles?filterNumberOfPlayers=2`. Carries the
  /// sources and search filters only (see AppModel.searchPermalinkSettings).
  static String searchPermalink(String route, AppModel model) {
    final location = UrlFragmentEncoder.encode(
      route,
      items: model.items,
      settings: model.searchPermalinkSettings(),
    );
    return '${originOf(Uri.base)}$location';
  }

  static String cafePath(String id) => '$cafeRoute/$id';

  static String cafeGamePath(String cafeId, int gameId) =>
      '${cafePath(cafeId)}/game/$gameId';

  /// A full shareable URL for a cafe's page.
  static String cafeLink(String id) => '${originOf(Uri.base)}${cafePath(id)}';

  /// A link that opens a shared play, given as `sharedPlayData` writes it. In
  /// the query, as the site's host refuses a path as long as a play can be.
  static String sharedPlayLink(String data) =>
      '${originOf(Uri.base)}$sharedPlayRoute?p=$data';

  /// The scheme+authority to prefix a permalink with. On the web [Uri.base] is
  /// http(s) and [Uri.origin] applies; off the web (e.g. VM tests) [Uri.base]
  /// is a `file:` URI and `.origin` throws, so fall back to scheme+authority.
  static String originOf(Uri base) {
    if (base.isScheme('http') || base.isScheme('https')) return base.origin;
    return '${base.scheme}://${base.authority}';
  }
}

Widget _deferred(
  Future<void> Function() loadLibrary,
  Widget Function() builder,
) {
  return DeferredPage(loadLibrary: loadLibrary, builder: builder);
}
