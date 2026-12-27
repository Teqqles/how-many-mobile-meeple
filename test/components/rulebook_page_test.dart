@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/rulebook_page.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';

void main() {
  final rulebook = GuideLink(
    url: Uri.parse('https://example.com/rules.pdf'),
    detail: '2nd edition',
  );
  final source = Uri.parse('https://example.com/rules.pdf#page=9');

  test('frames only direct https PDFs from sites that allow it', () {
    bool frames(String url) => GuideLink(url: Uri.parse(url)).isFrameablePdf;

    expect(frames('https://example.com/rules.pdf'), isTrue);
    expect(frames('https://example.com/Rules.PDF?v=2'), isTrue);
    expect(frames('http://example.com/rules.pdf'), isFalse);
    expect(frames('https://boardgamegeek.com/filepage/1/rules'), isFalse);
    expect(frames('https://www.riograndegames.com/a/rules.pdf'), isFalse);
    expect(frames('https://alderac.com/rules.pdf'), isFalse);
    expect(frames('https://notalderac.com/rules.pdf'), isTrue);
  });

  testWidgets('frames the page asked for, with ways out and to report', (
    tester,
  ) async {
    final opened = <Uri>[];
    final framed = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: RulebookPage(
          rulebook: rulebook,
          source: source,
          openLink: opened.add,
          frameBuilder: (uri) {
            framed.add(uri);
            return const SizedBox.expand();
          },
        ),
      ),
    );

    expect(find.text('Rulebook: 2nd edition'), findsOneWidget);
    expect(framed.toSet(), {source});

    await tester.tap(find.text('Open in new tab'));
    expect(opened.single, source);

    await tester.tap(find.text('Report an error'));
    expect(
      opened.last.queryParameters['body'],
      contains('Link: https://example.com/rules.pdf\n'),
    );
  });
}
