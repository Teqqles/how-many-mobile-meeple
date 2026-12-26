import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/util/whole_years.dart';

void main() {
  test('counts a year on its anniversary, not the day before', () {
    final from = DateTime(2024, 6, 15);
    expect(wholeYears(from, DateTime(2026, 6, 14)), 1);
    expect(wholeYears(from, DateTime(2026, 6, 15)), 2);
  });

  test('is zero for a date in the future', () {
    expect(wholeYears(DateTime(2027), DateTime(2026)), 0);
  });
}
