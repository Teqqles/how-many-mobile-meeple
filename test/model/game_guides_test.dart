@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/model/game_guides.dart';

void main() {
  group('GameGuides.fromJson', () {
    test('reads both links', () {
      final guides = GameGuides.fromJson(const {
        'rulebook': {
          'url': 'https://example.com/rules.pdf',
          'source': 'publisher',
          'detail': '2nd edition',
        },
        'how_to_play': {
          'url': 'https://www.youtube.com/watch?v=abc',
          'source': 'Watch It Played',
          'detail': 'How to Play Wingspan',
        },
      });

      expect(guides.rulebook!.url, Uri.parse('https://example.com/rules.pdf'));
      expect(guides.rulebook!.source, 'publisher');
      expect(guides.rulebook!.detail, '2nd edition');
      expect(guides.howToPlay!.url.host, 'www.youtube.com');
      expect(guides.howToPlay!.source, 'Watch It Played');
      expect(guides.isEmpty, isFalse);
    });

    test('is empty when both are null or missing', () {
      expect(
        GameGuides.fromJson(const {'rulebook': null, 'how_to_play': null})
            .isEmpty,
        isTrue,
      );
      expect(GameGuides.fromJson(const {}).isEmpty, isTrue);
    });

    test('is not empty with only one link', () {
      final guides = GameGuides.fromJson(const {
        'rulebook': null,
        'how_to_play': {'url': 'https://youtu.be/abc'},
      });

      expect(guides.rulebook, isNull);
      expect(guides.howToPlay!.source, isNull);
      expect(guides.isEmpty, isFalse);
    });

    for (final url in [
      null,
      42,
      '',
      'not a link',
      'rules.pdf',
      'https://',
      'javascript:alert(1)',
      'http://[bad',
    ]) {
      test('drops a link whose url is $url', () {
        final guides = GameGuides.fromJson({
          'rulebook': {'url': url, 'source': 'publisher'},
        });

        expect(guides.rulebook, isNull);
        expect(guides.isEmpty, isTrue);
      });
    }

    test('treats blank text as missing', () {
      final guides = GameGuides.fromJson(const {
        'rulebook': {
          'url': 'https://example.com/r.pdf',
          'source': '',
          'detail': '  ',
        },
      });

      expect(guides.rulebook!.source, isNull);
      expect(guides.rulebook!.detail, isNull);
    });

    test('reads a play card', () {
      final guides = GameGuides.fromJson(const {
        'rulebook': null,
        'how_to_play': null,
        'play_card': {'goal': 'Win.'},
      });

      expect(guides.playCard!.goal, 'Win.');
      expect(guides.isEmpty, isFalse);
    });

    test('has no play card when it is null or unreadable', () {
      expect(GameGuides.fromJson(const {'play_card': null}).playCard, isNull);
      expect(GameGuides.fromJson(const {'play_card': 'x'}).playCard, isNull);
    });
  });

  group('GuideLink.youTubeId', () {
    for (final (address, id) in [
      ('https://www.youtube.com/watch?v=dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://youtube.com/watch?v=dQw4w9WgXcQ&t=42s', 'dQw4w9WgXcQ'),
      ('https://m.youtube.com/watch?v=dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://youtu.be/dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://youtu.be/dQw4w9WgXcQ?si=abc', 'dQw4w9WgXcQ'),
      ('https://www.youtube.com/embed/dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://www.youtube.com/shorts/dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://www.youtube.com/live/dQw4w9WgXcQ', 'dQw4w9WgXcQ'),
      ('https://a_b-c.youtube.com/watch?v=a_b-C1d2E3f', 'a_b-C1d2E3f'),
    ]) {
      test('finds $id in $address', () {
        expect(GuideLink(url: Uri.parse(address)).youTubeId, id);
      });
    }

    for (final address in [
      'https://vimeo.com/123456789',
      'https://example.com/watch?v=dQw4w9WgXcQ',
      'https://notyoutube.com/watch?v=dQw4w9WgXcQ',
      'https://www.youtube.com/watch?v=short',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ"><script>',
      'https://www.youtube.com/channel/UCabcdefghij',
      'https://www.youtube.com/watch',
      'https://youtu.be/',
      'https://www.youtube.com/playlist?list=PL123',
    ]) {
      test('finds no video id in $address', () {
        expect(GuideLink(url: Uri.parse(address)).youTubeId, isNull);
      });
    }
  });
}
