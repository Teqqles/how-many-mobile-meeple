import 'dart:collection';

import 'package:flutter/widgets.dart';

import 'software_rendering.dart';

/// How much the app can afford to draw: everything, or a lighter version
/// (no live blurs, less confetti, no endless loops) for devices that can't
/// keep up.
enum EffectsLevel { full, lite }

/// The effects level for this visit. Starts full and drops to lite, never
/// back: once a device has shown it struggles, it keeps struggling.
class VisualEffects extends ChangeNotifier {
  static final instance = VisualEffects();

  final bool Function() _softwareRendered;
  EffectsLevel _level = EffectsLevel.full;
  bool _detected = false;

  VisualEffects({bool Function() softwareRendered = isSoftwareRendered})
    : _softwareRendered = softwareRendered;

  EffectsLevel get level => _level;

  /// Checks the browser once, the first time the effects matter.
  void detect() {
    if (_detected) return;
    _detected = true;
    if (_softwareRendered()) reduce();
  }

  void reduce() {
    if (_level == EffectsLevel.lite) return;
    _level = EffectsLevel.lite;
    notifyListeners();
  }
}

/// Gives the widgets under it the [VisualEffects] level, rebuilding them
/// when it drops.
class VisualEffectsScope extends InheritedNotifier<VisualEffects> {
  const VisualEffectsScope({
    super.key,
    required VisualEffects effects,
    required super.child,
  }) : super(notifier: effects);

  /// Whether to draw the light version under [context]. Full without a
  /// scope.
  static bool liteOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<VisualEffectsScope>()
          ?.notifier
          ?.level ==
      EffectsLevel.lite;
}

/// Spots a device that can't keep up: two thirds of the last [window]
/// frames over [budget] (34ms, under 30 frames a second). A sustained run,
/// so a one-off stall (an image decoding) doesn't count.
class SlowFrameWatch {
  final Duration budget;
  final int window;
  final _recent = Queue<bool>();
  int _slow = 0;

  SlowFrameWatch({
    this.budget = const Duration(milliseconds: 34),
    this.window = 60,
  });

  /// Records a frame that took [frame]; true while the device is struggling.
  bool add(Duration frame) {
    final slow = frame > budget;
    _recent.addLast(slow);
    if (slow) _slow++;
    if (_recent.length > window && _recent.removeFirst()) _slow--;
    return _recent.length == window && _slow * 3 >= window * 2;
  }
}
