@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/last_cafe.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('remembers the latest cafe until told to forget', () async {
    expect(await LastCafe.read(), isNull);
    await LastCafe.remember('york-cafe');
    await LastCafe.remember('leeds-cafe');
    expect(await LastCafe.read(), 'leeds-cafe');
    await LastCafe.forget();
    expect(await LastCafe.read(), isNull);
  });
}
