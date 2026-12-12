@Tags(['unit'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';
import 'package:how_many_mobile_meeple/api/http_retry_client.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/sync_mock_client.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final visit = DateTime(2026, 12, 12, 10);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('BggLoadProgress', () {
    test('reports nothing until a load is waited on', () {
      expect(BggLoadProgress(now: () => visit).wait, isNull);
    });

    test('a wait begun on this visit is a first load', () async {
      final progress = BggLoadProgress(now: () => visit);
      await progress.waiting('/collection/big');

      expect(progress.wait, (kind: BggWaitKind.firstLoad, since: visit));
    });

    test('a wait begun on an earlier visit is still loading', () async {
      final started = visit.subtract(const Duration(minutes: 6));
      await BggLoadProgress(now: () => started).waiting('/collection/big');

      final revisit = BggLoadProgress(now: () => visit);
      await revisit.waiting('/collection/big');

      expect(revisit.wait, (kind: BggWaitKind.stillLoading, since: started));
    });

    test('forgets a load begun too long ago', () async {
      final started = visit.subtract(BggLoadProgress.forgetAfter * 2);
      await BggLoadProgress(now: () => started).waiting('/collection/big');

      final revisit = BggLoadProgress(now: () => visit);
      await revisit.waiting('/collection/big');

      expect(revisit.wait?.kind, BggWaitKind.firstLoad);
    });

    test('a finished load is neither shown nor remembered', () async {
      final progress = BggLoadProgress(now: () => visit);
      await progress.waiting('/collection/big');
      await progress.done('/collection/big');
      expect(progress.wait, isNull);

      final revisit = BggLoadProgress(now: () => visit);
      await revisit.waiting('/collection/big');
      expect(revisit.wait?.kind, BggWaitKind.firstLoad);
    });

    test('giving up stops showing the wait but remembers it', () async {
      final started = visit.subtract(const Duration(minutes: 20));
      final progress = BggLoadProgress(now: () => started);
      await progress.waiting('/collection/big');
      progress.gaveUp('/collection/big');
      expect(progress.wait, isNull);

      final revisit = BggLoadProgress(now: () => visit);
      await revisit.waiting('/collection/big');
      expect(revisit.wait?.kind, BggWaitKind.stillLoading);
    });
  });

  group('HttpRetryClient progress', () {
    late BggLoadProgress progress;

    setUp(() {
      progress = BggLoadProgress(now: () => visit);
      HttpRetryClient.progress = progress;
      HttpRetryClient.setDelayFunction((_) async {});
    });

    tearDown(() {
      HttpRetryClient.progress = BggLoadProgress.instance;
      HttpRetryClient.resetTestClient();
      HttpRetryClient.resetDelayFunction();
    });

    test('shows the wait through the 202s and ends it on the 200', () async {
      final seen = <BggWait?>[];
      var calls = 0;
      HttpRetryClient.setTestClient(
        SyncMockClient((_) {
          seen.add(progress.wait);
          return http.Response('', calls++ < 2 ? 202 : 200);
        }),
      );

      await HttpRetryClient.getWithRetry(
        Uri.parse('http://api/collection/Big'),
      );
      await pumpEventQueue();

      expect(seen.last?.kind, BggWaitKind.firstLoad);
      expect(progress.wait, isNull);
    });

    group('accepting partial results', () {
      setUp(() => HttpRetryClient.partials = PartialLoads());
      tearDown(() => HttpRetryClient.partials = PartialLoads.instance);

      test('the first part arriving ends the wait for good', () async {
        var calls = 0;
        HttpRetryClient.setTestClient(
          SyncMockClient(
            (_) => calls++ == 0
                ? http.Response('', 202)
                : http.Response(
                    '[]',
                    200,
                    headers: {'bgg-complete': 'false', 'bgg-progress': '1/9'},
                  ),
          ),
        );

        await HttpRetryClient.getWithRetry(
          Uri.parse('http://api/collection/Big'),
          acceptPartial: true,
        );
        await pumpEventQueue();
        expect(progress.wait, isNull);

        final revisit = BggLoadProgress(now: () => visit);
        await revisit.waiting('/collection/big');
        expect(revisit.wait?.kind, BggWaitKind.firstLoad);
      });

      test(
        'a return visit before any part has arrived is still loading',
        () async {
          final started = visit.subtract(const Duration(minutes: 6));
          await BggLoadProgress(now: () => started).waiting('/collection/big');
          final seen = <BggWait?>[];
          var calls = 0;
          HttpRetryClient.setTestClient(
            SyncMockClient((_) {
              seen.add(progress.wait);
              return http.Response('[]', calls++ == 0 ? 202 : 200);
            }),
          );

          await HttpRetryClient.getWithRetry(
            Uri.parse('http://api/collection/Big'),
            acceptPartial: true,
          );

          expect(seen.last, (kind: BggWaitKind.stillLoading, since: started));
        },
      );
    });
  });

  group('BggLoadingNotice', () {
    Future<void> show(WidgetTester tester, BggLoadProgress progress) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BggLoadingNotice(progress: progress, now: () => visit),
            ),
          ),
        );

    testWidgets('says nothing when nothing is loading', (tester) async {
      await show(tester, BggLoadProgress(now: () => visit));

      expect(find.byKey(const ValueKey('bgg-loading-notice')), findsNothing);
    });

    testWidgets('on a first load, says to come back later', (tester) async {
      final progress = BggLoadProgress(now: () => visit);
      await tester.runAsync(() => progress.waiting('/collection/big'));
      await show(tester, progress);

      expect(find.textContaining('up to 20 minutes'), findsOneWidget);
      expect(find.textContaining('come back later'), findsOneWidget);
    });

    testWidgets('on a return visit, says it is still loading', (tester) async {
      final started = visit.subtract(const Duration(minutes: 6));
      await tester.runAsync(
        () => BggLoadProgress(now: () => started).waiting('/collection/big'),
      );
      final revisit = BggLoadProgress(now: () => visit);
      await tester.runAsync(() => revisit.waiting('/collection/big'));
      await show(tester, revisit);

      expect(
        find.textContaining(
          'Still loading from BoardGameGeek, started 6 minutes ago',
        ),
        findsOneWidget,
      );
    });
  });
}
