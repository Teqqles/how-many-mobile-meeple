@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/components/bgg_loading_notice.dart';
import 'package:how_many_mobile_meeple/components/loading_screen.dart';
import 'package:how_many_mobile_meeple/components/more_plays_notice.dart';
import 'package:how_many_mobile_meeple/components/page_loading.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';
import 'package:how_many_mobile_meeple/components/plays_loading_indicator.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _partial = http.Response(
  '',
  200,
  headers: {'bgg-complete': 'false', 'bgg-progress': '12/80'},
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PartialLoads.instance.reset();
  });
  tearDown(PartialLoads.instance.reset);

  /// A page showing [body] while only some of the plays are in, so its foot
  /// has something to say.
  Future<void> showPage(WidgetTester tester, Widget body) async {
    final model = AppModel()
      ..setPlaysForTest(
        playsData: const {},
        collectionGameIds: const {},
        complete: false,
      );
    addTearDown(model.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppModel>.value(
        value: model,
        child: MaterialApp(
          home: Scaffold(
            body: body,
            bottomNavigationBar: const PlaysLoadingIndicator(),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  final foot = find.text(MorePlaysNotice.message);

  testWidgets('the foot speaks when the page has nothing loading', (
    tester,
  ) async {
    await showPage(tester, const Text('Games'));
    expect(foot, findsOneWidget);
  });

  testWidgets('the foot is quiet under a loading screen', (tester) async {
    await showPage(tester, const LoadingScreen());
    expect(find.text(LoadingScreen.findingGames), findsOneWidget);
    expect(foot, findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('the foot takes over once the page has loaded, and back', (
    tester,
  ) async {
    final loading = ValueNotifier(true);
    addTearDown(loading.dispose);
    await showPage(
      tester,
      ValueListenableBuilder(
        valueListenable: loading,
        builder: (_, value, _) =>
            value ? const LoadingSpinner() : const Text('Games'),
      ),
    );
    expect(foot, findsNothing);

    loading.value = false;
    await tester.pump();
    await tester.pump();
    expect(foot, findsOneWidget);

    loading.value = true;
    await tester.pump();
    await tester.pump();
    expect(foot, findsNothing);
  });

  testWidgets('the foot waits for the "more games" strip to go', (
    tester,
  ) async {
    PartialLoads.instance.record('games', _partial);
    await showPage(tester, const Column(children: [PartialLoadStrip()]));
    expect(find.textContaining('12 of 80 games'), findsOneWidget);
    expect(foot, findsNothing);

    PartialLoads.instance.record('games', http.Response('', 200));
    await tester.pump();
    await tester.pump();
    expect(foot, findsOneWidget);
  });

  testWidgets('a page loading underneath does not silence the one on top', (
    tester,
  ) async {
    await showPage(tester, const LoadingSpinner());
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            const Scaffold(body: UnlessPageLoading(child: Text('On top'))),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('On top'), findsOneWidget);
  });

  testWidgets('a loading screen swaps its line rather than adding more', (
    tester,
  ) async {
    await tester.runAsync(() => BggLoadProgress.instance.waiting('games'));
    addTearDown(() => BggLoadProgress.instance.gaveUp('games'));
    await showPage(tester, const LoadingScreen());
    expect(find.byKey(const ValueKey('bgg-loading-notice')), findsOneWidget);
    expect(find.text(LoadingScreen.findingGames), findsNothing);

    PartialLoads.instance.record('games', _partial);
    await tester.pump();
    expect(find.textContaining('12 of 80 games'), findsOneWidget);
    expect(find.byType(BggLoadingNotice), findsNothing);
    expect(foot, findsNothing);
  });
}
