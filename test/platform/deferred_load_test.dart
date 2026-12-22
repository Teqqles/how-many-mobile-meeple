@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/platform/deferred_load.dart';

/// A loader that fails its first [failures] calls, then succeeds.
class _FlakyLoader {
  final int failures;
  int calls = 0;

  _FlakyLoader(this.failures);

  Future<void> call() async {
    calls++;
    if (calls <= failures) throw Exception('part file failed to load');
  }
}

void main() {
  group('loadDeferred', () {
    test('loads once when the first attempt works', () async {
      final loader = _FlakyLoader(0);
      await loadDeferred(loader.call, retryAfter: Duration.zero);
      expect(loader.calls, 1);
    });

    test('tries once more after a failure', () async {
      final loader = _FlakyLoader(1);
      await loadDeferred(loader.call, retryAfter: Duration.zero);
      expect(loader.calls, 2);
    });

    test('gives up after the second failure', () async {
      final loader = _FlakyLoader(2);
      await expectLater(
        loadDeferred(loader.call, retryAfter: Duration.zero),
        throwsException,
      );
      expect(loader.calls, 2);
    });
  });

  group('DeferredLoadFailed', () {
    testWidgets('offers a reload', (tester) async {
      var reloads = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DeferredLoadFailed(onReload: () => reloads++)),
        ),
      );
      expect(find.text("Couldn't load this part of the app."), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('deferred-load-reload')));
      expect(reloads, 1);
    });
  });

  group('DeferredPage', () {
    Widget page(_FlakyLoader loader) => MaterialApp(
      home: DeferredPage(
        loadLibrary: loader.call,
        builder: () => const Text('Loaded page'),
        retryAfter: Duration.zero,
      ),
    );

    testWidgets('shows the page once its code loads, even on a retry', (
      tester,
    ) async {
      await tester.pumpWidget(page(_FlakyLoader(1)));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Loaded page'), findsOneWidget);
    });

    testWidgets('offers a reload instead of spinning when the code fails', (
      tester,
    ) async {
      await tester.pumpWidget(page(_FlakyLoader(2)));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('deferred-load-failed')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });
}
