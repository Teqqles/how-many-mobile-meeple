@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/components/qr_code_image.dart';
import 'package:how_many_mobile_meeple/play_log/bg_stats_logging.dart';
import 'package:how_many_mobile_meeple/play_log/play_log_entry.dart';
import 'package:how_many_mobile_meeple/play_log/share_play_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

PlayLogEntry _playWith(int players) => PlayLogEntry(
  id: 'play-1',
  gameId: 266192,
  name: 'Wingspan',
  playedAt: DateTime(2026, 3, 4, 19),
  players: [
    for (var i = 0; i < players; i++)
      PlayerResult(name: 'Player Number $i', won: i == 0, score: 100 + i),
  ],
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BgStatsLogging.instance = BgStatsLogging();
  });
  tearDown(() => BgStatsLogging.instance = BgStatsLogging());

  Future<void> open(WidgetTester tester, PlayLogEntry entry) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => SharePlayDialog.show(context, entry),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'shows a square code on a small phone, and on a computer',
    (tester) async {
      await open(tester, _playWith(8));

      final size = tester.getSize(find.byType(QrCodeImage));
      expect(size.width, size.height);
      expect(size.width, greaterThanOrEqualTo(256));
      expect(find.text('Share link'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  testWidgets('offers only the link when the play is too big for a code', (
    tester,
  ) async {
    await open(tester, _playWith(90));

    expect(find.byType(QrCodeImage), findsNothing);
    expect(find.textContaining('too many players'), findsOneWidget);
    expect(find.text('Share link'), findsOneWidget);
  });

  testWidgets('goes to BG Stats when plays are logged there', (tester) async {
    await open(tester, _playWith(2));
    expect(find.textContaining('their own history'), findsOneWidget);
    expect(find.textContaining('to their BG Stats'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await BgStatsLogging.instance.setEnabled(true);
    await open(tester, _playWith(2));
    expect(find.textContaining('to their BG Stats'), findsOneWidget);
  });

  testWidgets(
    'offers the BG Stats code on any device, without the setting',
    (tester) async {
      await open(tester, _playWith(2));
      await tester.tap(find.text('BG Stats'));
      await tester.pumpAndSettle();

      expect(BgStatsLogging.instance.enabled, isFalse);
      expect(find.byType(QrCodeImage), findsOneWidget);
      expect(find.textContaining('to their BG Stats'), findsOneWidget);

      await tester.tap(find.text('How Many Meeple?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('their own history'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.windows,
    }),
  );

  test('a code holds only so much', () {
    expect(QrCodeImage.tryFrom('a' * 2900, semanticsLabel: ''), isNotNull);
    expect(QrCodeImage.tryFrom('a' * 3000, semanticsLabel: ''), isNull);
  });
}
