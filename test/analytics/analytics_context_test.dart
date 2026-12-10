@Tags(['widget'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/analytics/analytics.dart';
import 'package:provider/provider.dart';

import '../helpers/fake_analytics.dart';

void main() {
  testWidgets('context.analytics returns the provided analytics', (
    tester,
  ) async {
    final fake = FakeAnalytics();
    late Analytics found;
    await tester.pumpWidget(
      Provider<Analytics>.value(
        value: fake,
        child: Builder(
          builder: (context) {
            found = context.analytics;
            return const SizedBox();
          },
        ),
      ),
    );

    expect(found, same(fake));
  });

  testWidgets('context.analytics falls back to a no-op', (tester) async {
    late Analytics found;
    await tester.pumpWidget(
      Builder(
        builder: (context) {
          found = context.analytics;
          return const SizedBox();
        },
      ),
    );

    expect(found, isA<NoopAnalytics>());
  });
}
