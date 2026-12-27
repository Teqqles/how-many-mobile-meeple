@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/disclaimer_text.dart';
import 'package:how_many_mobile_meeple/components/report_error.dart';
import 'package:how_many_mobile_meeple/components/report_error_button.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUp(
    () => PackageInfo.setMockInitialValues(
      appName: 'app',
      packageName: 'app',
      version: '9.8.7',
      buildNumber: '1',
      buildSignature: '',
    ),
  );

  group('reportablePage', () {
    String page(String path) =>
        reportablePage(Uri.parse('https://www.howmanymeeple.com$path'));

    test('keeps a game, expansion, cafe or help section', () {
      for (final path in [
        '/game/Wingspan/266192',
        '/game/266192',
        '/expansion/Oceania/300580',
        '/cafe/draughts',
        '/cafe/draughts/game/13',
        '/help/play-log',
      ]) {
        expect(page(path), path);
      }
    });

    test('cuts usernames, collections, plays and filters', () {
      expect(page('/alice'), '/');
      expect(page('/alice+bob?players=4'), '/');
      expect(page('/list/alice?players=4'), '/list');
      expect(page('/random/alice'), '/random');
      expect(page('/gameNight/alice'), '/gameNight');
      expect(page('/shelf-of-shame/alice'), '/shelf-of-shame');
      expect(page('/year-in-review/alice/2026'), '/year-in-review');
      expect(page('/shared-play?p=secret'), '/shared-play');
      expect(page('/game/1?u=alice#alice'), '/game/1');
    });

    test('is the home page at the root', () {
      expect(page('/'), '/');
      expect(page(''), '/');
    });
  });

  group('reportErrorUrl', () {
    test('opens the new issue form with the page and version', () {
      final url = reportErrorUrl(
        location: Uri.parse('https://x.com/list/alice'),
        version: '1.2.3',
      );

      expect(url.host, 'github.com');
      expect(url.path, '/Teqqles/how-many-mobile-meeple/issues/new');
      expect(url.queryParameters['title'], 'Problem on /list');
      expect(url.queryParameters['body'], contains('Page: /list\n'));
      expect(url.queryParameters['body'], contains('Version: 1.2.3'));
      expect(url.toString(), isNot(contains('alice')));
    });

    test('names the guide and its link, and leaves out no version', () {
      final url = reportErrorUrl(
        location: Uri.parse('https://x.com/game/Azul/230802'),
        version: '',
        subject: ReportSubject('rulebook', Uri.parse('https://a.com/r.pdf')),
      );

      expect(
        url.queryParameters['title'],
        'Problem with the rulebook on /game/Azul/230802',
      );
      final body = url.queryParameters['body'];
      expect(body, contains('Link: https://a.com/r.pdf'));
      expect(body, isNot(contains('Version')));
    });
  });

  testWidgets('opens the issue for the page being shown', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportErrorButton(
            openLink: opened.add,
            location: Uri.parse('https://x.com/insights'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Report an error'));

    expect(opened.single.queryParameters['title'], 'Problem on /insights');
    expect(opened.single.queryParameters['body'], contains('Version: 9.8.7'));
  });

  for (final (width, label) in [
    (320.0, 'Report'),
    (360.0, 'Report'),
    (800.0, 'Report an error'),
  ]) {
    testWidgets('the footer fits its button at $width wide', (tester) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(bottomNavigationBar: AppFooter())),
      );
      await tester.pump();

      expect(find.text(label), findsOneWidget);
      expect(find.byType(BGGAttribution), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
