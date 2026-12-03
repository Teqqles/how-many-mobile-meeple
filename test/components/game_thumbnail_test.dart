@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/game_thumbnail.dart';
import 'package:how_many_mobile_meeple/components/platform_independent_image.dart';
import 'package:network_image_mock/network_image_mock.dart';

const _placeholderKey = Key('placeholder');
const _placeholder = ColoredBox(key: _placeholderKey, color: Colors.grey);

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  group('GameThumbnail', () {
    testWidgets('shows the casino icon when there is no thumbnail', (
      tester,
    ) async {
      await tester.pumpWidget(_wrap(const GameThumbnail(thumbnail: null)));

      expect(find.byIcon(Icons.casino), findsOneWidget);
    });

    testWidgets('shows a flat placeholder, not a spinner, while loading', (
      tester,
    ) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _wrap(const GameThumbnail(thumbnail: 'http://example.com/t.jpg')),
        );

        expect(find.byType(SpinKitCubeGrid), findsNothing);
        expect(find.byKey(GameThumbnail.placeholderKey), findsOneWidget);
      });
    });

    testWidgets('keeps its size while loading so rows do not shift', (
      tester,
    ) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(
          _wrap(
            const GameThumbnail(
              thumbnail: 'http://example.com/t.jpg',
              size: 44,
            ),
          ),
        );

        expect(tester.getSize(find.byType(GameThumbnail)), const Size(44, 44));
      });
    });
  });

  group('PlatformIndependentImage web image', () {
    Widget webImage({Widget? placeholder}) => _wrap(
      SizedBox(
        width: 44,
        height: 44,
        child: Builder(
          builder: (context) => PlatformIndependentImage(
            imageUrl: 'http://example.com/t.jpg',
            fit: BoxFit.cover,
            placeholder: placeholder,
          ).buildWebImage(context),
        ),
      ),
    );

    testWidgets('shows the placeholder until the first frame arrives', (
      tester,
    ) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(webImage(placeholder: _placeholder));

        expect(find.byKey(_placeholderKey), findsOneWidget);
      });
    });

    group('frame builder', () {
      final image = PlatformIndependentImage(
        imageUrl: 'http://example.com/t.jpg',
        fit: BoxFit.cover,
        placeholder: _placeholder,
      );
      const child = SizedBox(key: Key('image'));

      Widget build(BuildContext context, {int? frame, bool sync = false}) =>
          image.fadeInOverPlaceholder(context, child, frame, sync);

      testWidgets('hides the image over the placeholder before a frame', (
        tester,
      ) async {
        await tester.pumpWidget(_wrap(Builder(builder: build)));

        expect(find.byKey(_placeholderKey), findsOneWidget);
        final opacity = tester.widget<AnimatedOpacity>(
          find.byType(AnimatedOpacity),
        );
        expect(opacity.opacity, 0);
      });

      testWidgets('fades the image in once a frame arrives', (tester) async {
        await tester.pumpWidget(
          _wrap(Builder(builder: (context) => build(context, frame: 0))),
        );

        final opacity = tester.widget<AnimatedOpacity>(
          find.byType(AnimatedOpacity),
        );
        expect(opacity.opacity, 1);
      });

      testWidgets('shows a cached image at once, without the fade', (
        tester,
      ) async {
        await tester.pumpWidget(
          _wrap(
            Builder(builder: (context) => build(context, frame: 0, sync: true)),
          ),
        );

        expect(find.byType(AnimatedOpacity), findsNothing);
        expect(find.byKey(_placeholderKey), findsNothing);
        expect(find.byKey(const Key('image')), findsOneWidget);
      });
    });

    testWidgets('without a placeholder renders the bare image', (tester) async {
      await mockNetworkImagesFor(() async {
        await tester.pumpWidget(webImage());

        expect(find.byType(AnimatedOpacity), findsNothing);
        expect(find.byType(Image), findsOneWidget);
      });
    });
  });
}
