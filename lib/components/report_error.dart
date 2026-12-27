import 'package:how_many_mobile_meeple/platform/router.dart' as r;

/// A guide a report is about: what it is ("rulebook") and, unless the app
/// made it itself, its address.
class ReportSubject {
  final String name;
  final Uri? link;

  const ReportSubject(this.name, [this.link]);
}

/// Routes whose parameters name only a game, a cafe or a help section.
const _publicRoutes = [
  r.Router.gameDetailRoute,
  r.Router.expansionRoute,
  r.Router.cafeRoute,
  r.Router.helpRoute,
];

/// The page at [location], safe to put in a public issue. App addresses can
/// carry BoardGameGeek usernames, a collection or a shared play, so anything
/// not known to be public is cut: `/list/alice?players=4` is just `/list`, and
/// a bare collection link, `/alice`, is the home page.
String reportablePage(Uri location) {
  final path = location.path;
  if (_publicRoutes.any((route) => path.startsWith('$route/'))) return path;
  final first = '/${path.split('/').skip(1).firstOrNull ?? ''}';
  final known = [...r.Router.pageRoutes, ...r.Router.routeList];
  return known.contains(first) ? first : r.Router.homeRoute;
}

/// GitHub's form for a new issue, filled in with where the problem is. Nothing
/// is sent until the reader submits it there.
Uri reportErrorUrl({
  required Uri location,
  required String version,
  ReportSubject? subject,
}) {
  final page = reportablePage(location);
  final link = subject?.link;
  return Uri.https('github.com', '/Teqqles/how-many-mobile-meeple/issues/new', {
    'title': subject == null
        ? 'Problem on $page'
        : 'Problem with the ${subject.name} on $page',
    'body': [
      '**What went wrong?**',
      '',
      '',
      '**What did you expect?**',
      '',
      '',
      '---',
      'Page: $page',
      if (link != null) 'Link: $link',
      if (version.isNotEmpty) 'Version: $version',
      '',
      '_Issues are public, so leave out anything private._',
    ].join('\n'),
  });
}
