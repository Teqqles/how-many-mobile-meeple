import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';

/// Theatre curtains over [child]: drawn shut while [open] is false, so
/// nothing shows before the right player's year has loaded, then pulled
/// apart once it has. Opens at once when the platform asks for reduced
/// motion; in the light effects the story fades in instead, as the panels
/// cost a repaint a frame.
class Curtains extends StatefulWidget {
  final bool open;
  final Widget child;

  /// Shown under the spinner while they're shut.
  final Widget? waiting;

  const Curtains({
    super.key,
    required this.open,
    required this.child,
    this.waiting,
  });

  @override
  State<Curtains> createState() => _CurtainsState();
}

class _CurtainsState extends State<Curtains>
    with SingleTickerProviderStateMixin {
  late final AnimationController _opening = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  /// A beat for the first card to settle behind them, then the pull.
  late final Animation<double> _eased = CurvedAnimation(
    parent: _opening,
    curve: const Interval(0.1, 1, curve: Curves.easeInOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Curtains oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (!widget.open) {
      _opening.value = 0;
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _opening.value = 1;
    } else if (!_opening.isAnimating) {
      _opening.forward();
    }
  }

  @override
  void dispose() {
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lite = VisualEffectsScope.liteOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Nothing behind them until they open: no glimpse of the last
        // player's year, and no story starting off unseen.
        if (widget.open)
          lite
              ? FadeTransition(opacity: _eased, child: widget.child)
              : widget.child,
        AnimatedBuilder(
          animation: _eased,
          builder: (context, _) {
            final t = _eased.value;
            if (t >= 1 || (lite && widget.open)) return const SizedBox.shrink();
            return IgnorePointer(
              ignoring: widget.open,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _panel(t, left: true),
                  _panel(t, left: false),
                  if (!widget.open)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: _gold),
                          if (widget.waiting case final waiting?) ...[
                            const SizedBox(height: 16),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 320),
                              child: waiting,
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  /// One half, sliding off its side and bunching up as it goes.
  Widget _panel(double t, {required bool left}) {
    return FractionallySizedBox(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      widthFactor: 0.5,
      child: FractionalTranslation(
        translation: Offset((left ? -1 : 1) * t, 0),
        child: Transform(
          alignment: left ? Alignment.centerLeft : Alignment.centerRight,
          transform: Matrix4.diagonal3Values(1 - 0.35 * t, 1, 1),
          child: CustomPaint(painter: _CurtainPainter(left: left)),
        ),
      ),
    );
  }
}

const _gold = Color(0xFFE8C468);

/// Velvet: deep red folds, darker toward the middle edge, with a gold
/// fringe along the bottom.
class _CurtainPainter extends CustomPainter {
  final bool left;

  const _CurtainPainter({required this.left});

  static const _folds = 7;
  static const _velvet = Color(0xFF8E1B2B);
  static const _shadow = Color(0xFF3C0610);
  static const _sheen = Color(0xFFB8334A);

  @override
  void paint(Canvas canvas, Size size) {
    final fold = size.width / _folds;
    for (var i = 0; i < _folds; i++) {
      final rect = Rect.fromLTWH(i * fold, 0, fold + 1, size.height);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            colors: [_shadow, _velvet, _sheen, _velvet, _shadow],
            stops: [0, 0.3, 0.5, 0.7, 1],
          ).createShader(rect),
      );
    }
    // Shade toward the meeting edge, where the halves overlap.
    final whole = Offset.zero & size;
    canvas.drawRect(
      whole,
      Paint()
        ..shader = LinearGradient(
          begin: left ? Alignment.centerLeft : Alignment.centerRight,
          end: left ? Alignment.centerRight : Alignment.centerLeft,
          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)],
        ).createShader(whole),
    );
    // Gold fringe.
    final fringeTop = size.height - 18;
    canvas.drawRect(
      Rect.fromLTWH(0, fringeTop, size.width, 6),
      Paint()..color = _gold,
    );
    final tassel = Paint()
      ..color = _gold
      ..strokeWidth = 2;
    for (var x = 3.0; x < size.width; x += 7) {
      final drop = 8 + 4 * math.sin(x / 9);
      canvas.drawLine(
        Offset(x, fringeTop + 6),
        Offset(x, fringeTop + 6 + drop),
        tassel,
      );
    }
  }

  @override
  bool shouldRepaint(_CurtainPainter oldDelegate) => oldDelegate.left != left;
}
