@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:how_many_mobile_meeple/platform/router.dart' as r;

// A game page links to its expansion, and the expansion page links back to the
// game, so the same location can be pushed twice. Each push must get its own
// page, and popping must walk back through them.
void main() {
  GoRouter buildRouter() => GoRouter(
    routes: [
      GoRoute(
        path: '/',
        pageBuilder: (_, state) =>
            r.Router.page(state, const Scaffold(body: Text('home'))),
      ),
      GoRoute(
        path: '/game/:id',
        pageBuilder: (_, state) => r.Router.page(
          state,
          Scaffold(body: Text('game ${state.pathParameters['id']}')),
        ),
      ),
      GoRoute(
        path: '/expansion/:id',
        pageBuilder: (_, state) => r.Router.page(
          state,
          Scaffold(body: Text('expansion ${state.pathParameters['id']}')),
        ),
      ),
    ],
  );

  testWidgets('pushing a location already on the stack and popping back', (
    tester,
  ) async {
    final router = buildRouter();
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));

    router.push('/game/1');
    await tester.pumpAndSettle();
    router.push('/expansion/2');
    await tester.pumpAndSettle();
    router.push('/game/1');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('game 1'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('expansion 2'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('game 1'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('going to the same path with a new query remounts the page', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/list',
          pageBuilder: (_, state) => r.Router.page(state, const _Counter()),
        ),
      ],
      initialLocation: '/list?a=1',
    );
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    final first = tester.state(find.byType(_Counter));

    router.go('/list?a=2');
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(_Counter)), isNot(same(first)));
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('list'));
}
