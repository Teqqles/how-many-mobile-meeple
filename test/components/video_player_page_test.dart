@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/video_player_page.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';

void main() {
  test('embeds from the no-cookie domain, starting at once', () {
    final url = youTubeEmbedUrl('dQw4w9WgXcQ');

    expect(url.scheme, 'https');
    expect(url.host, 'www.youtube-nocookie.com');
    expect(url.path, '/embed/dQw4w9WgXcQ');
    expect(url.queryParameters['autoplay'], '1');
    expect(url.queryParameters['rel'], '0');
  });

  Future<List<Uri>> pump(
    WidgetTester tester,
    GuideLink video,
    List<Uri> framed,
  ) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: VideoPlayerPage(
          video: video,
          openLink: opened.add,
          frameBuilder: (source) {
            framed.add(source);
            return const SizedBox.expand(key: ValueKey('frame'));
          },
        ),
      ),
    );
    return opened;
  }

  testWidgets('plays the video at 16:9 under its title', (tester) async {
    final framed = <Uri>[];
    await pump(
      tester,
      GuideLink(
        url: Uri.parse('https://youtu.be/dQw4w9WgXcQ'),
        detail: 'How to Play Wingspan',
      ),
      framed,
    );

    expect(find.text('How to Play Wingspan'), findsOneWidget);
    expect(framed.single, youTubeEmbedUrl('dQw4w9WgXcQ'));
    final size = tester.getSize(find.byKey(const ValueKey('frame')));
    expect(size.width / size.height, closeTo(16 / 9, 0.01));
  });

  testWidgets('falls back to a plain title', (tester) async {
    await pump(
      tester,
      GuideLink(url: Uri.parse('https://youtu.be/dQw4w9WgXcQ')),
      [],
    );

    expect(find.text('How to play'), findsOneWidget);
    expect(find.byTooltip('Watch on YouTube'), findsOneWidget);
  });

  testWidgets('names the channel on the YouTube button', (tester) async {
    await pump(
      tester,
      GuideLink(
        url: Uri.parse('https://youtu.be/dQw4w9WgXcQ'),
        source: 'Watch It Played',
      ),
      [],
    );

    expect(
      find.byTooltip('Watch on YouTube · Watch It Played'),
      findsOneWidget,
    );
  });

  testWidgets('frames nothing for a link that is not YouTube', (tester) async {
    final framed = <Uri>[];
    await pump(
      tester,
      GuideLink(url: Uri.parse('https://vimeo.com/1')),
      framed,
    );

    expect(framed, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a phone held upright', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pump(
      tester,
      GuideLink(url: Uri.parse('https://youtu.be/dQw4w9WgXcQ')),
      [],
    );

    expect(tester.getSize(find.byKey(const ValueKey('frame'))).width, 360);
    expect(tester.takeException(), isNull);
  });
}
