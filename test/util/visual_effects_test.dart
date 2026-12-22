import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';

void main() {
  group('VisualEffects', () {
    test('stays full on a GPU-drawn browser', () {
      final effects = VisualEffects(softwareRendered: () => false)..detect();

      expect(effects.level, EffectsLevel.full);
    });

    test('drops to lite on a software-drawn browser, checking once', () {
      var checks = 0;
      final effects = VisualEffects(softwareRendered: () => ++checks > 0);

      effects
        ..detect()
        ..detect();

      expect(effects.level, EffectsLevel.lite);
      expect(checks, 1);
    });

    test('tells listeners once when it drops', () {
      final effects = VisualEffects(softwareRendered: () => false);
      var notified = 0;
      effects.addListener(() => notified++);

      effects
        ..reduce()
        ..reduce();

      expect(effects.level, EffectsLevel.lite);
      expect(notified, 1);
    });
  });

  group('SlowFrameWatch', () {
    const fast = Duration(milliseconds: 16);
    const slow = Duration(milliseconds: 50);

    test('trips once two thirds of a full window are slow', () {
      final watch = SlowFrameWatch(window: 6);

      final results = [
        for (final frame in [slow, slow, fast, slow, fast, slow])
          watch.add(frame),
      ];

      expect(results, [false, false, false, false, false, true]);
    });

    test('ignores a short stall among smooth frames', () {
      final watch = SlowFrameWatch(window: 6);

      final results = [
        for (final frame in [slow, slow, fast, fast, fast, fast, slow])
          watch.add(frame),
      ];

      expect(results.any((tripped) => tripped), isFalse);
    });

    test('forgets slow frames that slide out of the window', () {
      final watch = SlowFrameWatch(window: 3);
      for (final frame in [slow, slow, fast]) {
        watch.add(frame);
      }

      expect(watch.add(fast), isFalse);
    });

    test('counts a frame on the budget as smooth', () {
      final watch = SlowFrameWatch(window: 1);

      expect(watch.add(const Duration(milliseconds: 34)), isFalse);
    });
  });
}
