@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:how_many_mobile_meeple/how_many_meeple_app_bar.dart';
import 'package:how_many_mobile_meeple/model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_analytics.dart';

Widget _buildTestApp({
  bool isHomePage = true,
  bool hasSaveDialog = false,
  String? helpSection,
  String? shareSearchRoute,
  AppModel? model,
  Map<String, WidgetBuilder>? routes,
  Analytics analytics = const NoopAnalytics(),
}) {
  final appModel = model ?? AppModel();
  return MultiProvider(
    providers: [
      Provider<Analytics>.value(value: analytics),
      ChangeNotifierProvider<AppModel>.value(value: appModel),
    ],
    child: MaterialApp(
      routes: routes ?? const {},
      home: Builder(
        builder: (context) => Scaffold(
          appBar: HowManyMeepleAppBar(
            'Test Subtitle',
            context: context,
            isHomePage: isHomePage,
            hasSaveDialog: hasSaveDialog,
            helpSection: helpSection,
            shareSearchRoute: shareSearchRoute,
            model: appModel,
          ),
          endDrawer: const Drawer(child: Text('Settings Drawer')),
          drawer: const Drawer(child: Text('Feature Drawer')),
          body: const Text('Body'),
        ),
      ),
    ),
  );
}

// The app bar navigates with go_router (context.push), so a routed harness is
// needed to observe where Help lands. Help routes record the location reached.
Widget _buildRoutedApp({
  String? helpSection,
  required ValueChanged<String> onHelp,
}) {
  final appModel = AppModel();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          appBar: HowManyMeepleAppBar(
            'Test Subtitle',
            context: context,
            helpSection: helpSection,
            model: appModel,
          ),
          body: const Text('Body'),
        ),
      ),
      GoRoute(
        path: '/help',
        builder: (context, state) {
          onHelp('/help');
          return const Scaffold(body: Text('Help Page'));
        },
      ),
      GoRoute(
        path: '/help/:section',
        builder: (context, state) {
          onHelp('/help/${state.pathParameters['section']}');
          return const Scaffold(body: Text('Help Page'));
        },
      ),
    ],
  );
  return ChangeNotifierProvider<AppModel>.value(
    value: appModel,
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('HowManyMeepleAppBar', () {
    testWidgets('does not show News button', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Board Game News'), findsNothing);
    });

    testWidgets('does not show Quick Pick button', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Quick Pick'), findsNothing);
    });

    testWidgets('shows Favourites button', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Favourites'), findsOneWidget);
    });

    testWidgets('shows Settings button', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Settings'), findsOneWidget);
    });

    testWidgets('shows Help button', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Help'), findsOneWidget);
    });

    testWidgets('Help button navigates to /help without a section', (
      tester,
    ) async {
      var pushedRoute = '';
      await tester.pumpWidget(
        _buildRoutedApp(onHelp: (location) => pushedRoute = location),
      );

      await tester.tap(find.byTooltip('Help'));
      await tester.pumpAndSettle();

      expect(pushedRoute, '/help');
    });

    testWidgets('Help button navigates to page section when set', (
      tester,
    ) async {
      var pushedRoute = '';
      await tester.pumpWidget(
        _buildRoutedApp(
          helpSection: 'list',
          onHelp: (location) => pushedRoute = location,
        ),
      );

      await tester.tap(find.byTooltip('Help'));
      await tester.pumpAndSettle();

      expect(pushedRoute, '/help/list');
    });

    testWidgets('shows Save button when hasSaveDialog is true', (tester) async {
      await tester.pumpWidget(
        _buildTestApp(hasSaveDialog: true, model: AppModel()),
      );

      expect(find.byTooltip('Save Settings'), findsOneWidget);
    });

    testWidgets('does not show Save button when hasSaveDialog is false', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp(hasSaveDialog: false));

      expect(find.byTooltip('Save Settings'), findsNothing);
    });

    testWidgets('hides Share this search by default', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.byTooltip('Share this search'), findsNothing);
    });

    testWidgets('shows Share this search when given a route', (tester) async {
      await tester.pumpWidget(_buildTestApp(shareSearchRoute: '/list'));

      expect(find.byTooltip('Share this search'), findsOneWidget);
    });

    group('Share this search', () {
      const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
      final shareCalls = <MethodCall>[];

      void stubShare(TestWidgetsFlutterBinding binding, {required bool works}) {
        shareCalls.clear();
        binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, (
          call,
        ) async {
          shareCalls.add(call);
          if (!works) throw PlatformException(code: 'unavailable');
          return 'dev.fluttercommunity.plus/share/unavailable';
        });
      }

      tearDown(() {
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, null);
      });

      testWidgets('opens the share sheet with a link to the same page', (
        tester,
      ) async {
        stubShare(tester.binding, works: true);
        final analytics = FakeAnalytics();
        await tester.pumpWidget(
          _buildTestApp(shareSearchRoute: '/list', analytics: analytics),
        );

        await tester.tap(find.byTooltip('Share this search'));
        await tester.pumpAndSettle();

        expect(shareCalls, hasLength(1));
        final uri = Uri.parse(shareCalls.single.arguments['uri'] as String);
        expect(uri.path, startsWith('/list'));
        expect(find.text('Share Link'), findsNothing);
        expect(analytics.events.single.$1, 'search_shared');
        expect(analytics.events.single.$2, {'via': 'share_sheet'});
      });

      testWidgets('falls back to a copy-link dialog without a share sheet', (
        tester,
      ) async {
        stubShare(tester.binding, works: false);
        final analytics = FakeAnalytics();
        await tester.pumpWidget(
          _buildTestApp(shareSearchRoute: '/random', analytics: analytics),
        );

        await tester.tap(find.byTooltip('Share this search'));
        await tester.pumpAndSettle();

        expect(find.text('Share Link'), findsOneWidget);
        final link = tester.widget<SelectableText>(find.byType(SelectableText));
        expect(Uri.parse(link.data!).path, startsWith('/random'));
        expect(analytics.events.single.$1, 'search_shared');
        expect(analytics.events.single.$2, {'via': 'copy_link'});
      });
    });

    testWidgets('shows hamburger menu on home page', (tester) async {
      await tester.pumpWidget(_buildTestApp(isHomePage: true));

      expect(find.byIcon(Icons.menu), findsOneWidget);
    });

    testWidgets('shows both hamburger and back button on sub-pages', (
      tester,
    ) async {
      await tester.pumpWidget(_buildTestApp(isHomePage: false));

      expect(find.byIcon(Icons.menu), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    });

    testWidgets('displays app title', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.text('How Many Meeple?'), findsOneWidget);
    });

    testWidgets('tapping the app title goes home', (tester) async {
      final router = GoRouter(
        initialLocation: '/sub',
        routes: [
          GoRoute(path: '/', builder: (_, _) => const Text('Home Page')),
          GoRoute(
            path: '/sub',
            builder: (context, _) =>
                Scaffold(appBar: HowManyMeepleAppBar('Sub', context: context)),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      await tester.tap(find.text('How Many Meeple?'));
      await tester.pumpAndSettle();

      expect(find.text('Home Page'), findsOneWidget);
    });

    testWidgets('displays subtitle', (tester) async {
      await tester.pumpWidget(_buildTestApp());

      expect(find.text('Test Subtitle'), findsOneWidget);
    });
  });
}
