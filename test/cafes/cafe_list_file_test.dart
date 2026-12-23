@Tags(['unit'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe.dart';

/// Guards the published list: `make upload_cafes` runs this first.
void main() {
  test('web/cafes.json is a valid cafe list', () {
    expect(parseCafes(File('web/cafes.json').readAsStringSync()), isNotEmpty);
  });
}
