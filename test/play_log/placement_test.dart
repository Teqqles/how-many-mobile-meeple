@Tags(['unit'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/play_log/placement.dart';

PlayerOutcome _me({int? score, bool won = false}) =>
    (isSelf: true, won: won, score: score);
PlayerOutcome _other({int? score, bool won = false}) =>
    (isSelf: false, won: won, score: score);

void main() {
  group('placeOf', () {
    test('is null when the user is not in the play', () {
      expect(placeOf(const []), isNull);
      expect(placeOf([_other(won: true)]), isNull);
    });

    test('is first for a win, scores or not', () {
      expect(placeOf([_me(won: true), _other()]), 1);
      expect(placeOf([_me(won: true, score: 3), _other(score: 9)]), 1);
    });

    test('ranks by highest score behind the winner', () {
      final others = [_other(score: 58, won: true), _other(score: 40)];
      expect(placeOf([...others, _me(score: 50)]), 2);
      expect(placeOf([...others, _me(score: 32)]), 3);
      expect(placeOf([...others, _other(score: 35), _me(score: 32)]), 4);
    });

    test('ranks by lowest score when the lowest won', () {
      final others = [_other(score: 5, won: true), _other(score: 20)];
      expect(placeOf([...others, _me(score: 10)]), 2);
      expect(placeOf([...others, _me(score: 30)]), 3);
    });

    test('ties share the better place', () {
      expect(
        placeOf([
          _other(score: 58, won: true),
          _other(score: 32),
          _me(score: 32),
          _other(score: 23),
        ]),
        2,
      );
    });

    test('joint winners take the places above', () {
      expect(
        placeOf([
          _other(score: 9, won: true),
          _other(score: 9, won: true),
          _me(score: 7),
          _other(score: 5),
        ]),
        3,
      );
    });

    test('the only loser needs no scores', () {
      expect(placeOf([_other(won: true), _me()]), 2);
    });

    test('is null when nobody won, as in a lost co-op', () {
      expect(placeOf([_me(), _other()]), isNull);
      expect(placeOf([_me(score: 9), _other(score: 5)]), isNull);
    });

    test('is null when a missing score could change the place', () {
      final winner = _other(score: 58, won: true);
      expect(placeOf([winner, _me(), _other(score: 9)]), isNull);
      expect(placeOf([winner, _me(score: 9), _other()]), isNull);
      expect(
        placeOf([_other(won: true), _me(score: 9), _other(score: 5)]),
        isNull,
        reason: 'no way to tell whether high or low scores win',
      );
    });

    test('is null when the winner has neither the best nor worst score', () {
      expect(
        placeOf([
          _other(score: 10, won: true),
          _me(score: 5),
          _other(score: 15),
        ]),
        isNull,
      );
    });
  });
}
