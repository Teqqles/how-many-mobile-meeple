@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/partial_loads.dart';
import 'package:how_many_mobile_meeple/components/partial_load_strip.dart';

void main() {
  test('says how far it has got, with thousands grouped', () {
    expect(
      PartialLoadStrip.messageFor((loaded: 1200, total: 8172)),
      'Still loading from BoardGameGeek: 1,200 of 8,172 games so far',
    );
  });

  test('says more is coming when the total is unknown', () {
    expect(
      PartialLoadStrip.messageFor((loaded: 3, total: null)),
      'Still loading from BoardGameGeek: more games on the way',
    );
  });

  testWidgets('shows only while something is loading', (tester) async {
    final loads = PartialLoads();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PartialLoadStrip(loads: loads)),
      ),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);

    loads.record(
      '/collection/a',
      http.Response(
        '[]',
        200,
        headers: {'bgg-complete': 'false', 'bgg-progress': '1/4'},
      ),
    );
    await tester.pump();

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.25);

    loads.record('/collection/a', http.Response('[]', 200));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('spinner progress shows only while something is loading', (
    tester,
  ) async {
    final loads = PartialLoads();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PartialLoadProgress(loads: loads)),
      ),
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);

    loads.record(
      '/collection/a',
      http.Response(
        '[]',
        200,
        headers: {'bgg-complete': 'false', 'bgg-progress': '1/4'},
      ),
    );
    await tester.pump();

    expect(
      find.text('Still loading from BoardGameGeek: 1 of 4 games so far'),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.25);

    loads.record('/collection/a', http.Response('[]', 200));
    await tester.pump();

    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
