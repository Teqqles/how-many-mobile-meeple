import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:how_many_mobile_meeple/util/visual_effects.dart';

/// Story cards are drawn light-on-dark whatever the app theme, over their
/// own gradient, so they read the same on screen and in a shared image.
const Color storyInk = Colors.white;
const Color storyInkSoft = Color(0xBEFFFFFF);

/// Where the story comes from, as printed on its cards.
const String storySite = 'howmanymeeple.com';

/// The frame every Year in Review card sits in: a slowly drifting gradient
/// in two tones of [hue], with an optional [title] over the content. The
/// gradient drifts only while [active], so cards off screen stay still.
class StoryCard extends StatefulWidget {
  final Color hue;
  final bool active;
  final String? title;
  final Widget child;

  /// Painted full-bleed over the gradient, under the content.
  final Widget? backdrop;

  /// Tiles faint celebration shapes over the gradient.
  final bool celebrate;

  /// Signs the card with [storySite] at the bottom, so a shared image says
  /// where it came from. Off for cards that sign themselves.
  final bool signed;

  const StoryCard({
    super.key,
    required this.hue,
    required this.active,
    required this.child,
    this.title,
    this.backdrop,
    this.celebrate = true,
    this.signed = true,
  });

  @override
  State<StoryCard> createState() => _StoryCardState();
}

class _StoryCardState extends State<StoryCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  /// Drifts only on the card in view, and never when the platform asks for
  /// reduced motion or in the light effects (it repaints the whole card).
  void _sync() {
    final drift =
        widget.active &&
        !MediaQuery.disableAnimationsOf(context) &&
        !VisualEffectsScope.liteOf(context);
    if (drift && !_drift.isAnimating) {
      _drift.repeat(reverse: true);
    } else if (!drift) {
      _drift.stop();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hsl = HSLColor.fromColor(widget.hue);
    final deep = hsl.withLightness(0.16).withSaturation(0.6).toColor();
    final glow = hsl
        .withHue((hsl.hue + 40) % 360)
        .withLightness(0.38)
        .withSaturation(0.7)
        .toColor();
    return AnimatedBuilder(
      animation: _drift,
      builder: (context, child) {
        final angle = _drift.value * math.pi / 2;
        // The background moves every frame; the content mustn't repaint
        // with it.
        final content = RepaintBoundary(child: child);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(math.cos(angle), -1),
              end: Alignment(-math.cos(angle), 1),
              colors: [glow, deep, deep],
              stops: const [0, 0.65, 1],
            ),
          ),
          child: widget.celebrate
              ? CustomPaint(
                  painter: _CelebrationPattern(
                    shift: _drift.value,
                    seed: widget.hue.toARGB32(),
                  ),
                  child: content,
                )
              : content,
        );
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ?widget.backdrop,
          _content(context),
          if (widget.signed)
            const Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  storySite,
                  style: TextStyle(
                    color: storyInkSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context) => DefaultTextStyle(
    style: const TextStyle(color: storyInk),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.title case final title?) ...[
            Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: storyInk, fontWeight: FontWeight.w800),
            ).reveal(widget.active),
            const SizedBox(height: 16),
          ],
          Expanded(child: widget.child),
        ],
      ),
    ),
  );
}

/// Faint stars, crowns, bells and friends, tiled in offset rows with a
/// random tilt and size per [seed], sliding down by [shift] of a row.
class _CelebrationPattern extends CustomPainter {
  final double shift;
  final int seed;

  _CelebrationPattern({required this.shift, required this.seed});

  static const double _cell = 68;
  static const Color _ink = Color(0x1CFFFFFF);
  static const _icons = [
    Icons.star_rounded,
    Icons.notifications,
    Icons.celebration,
    Icons.emoji_events,
    Icons.casino,
    Icons.auto_awesome,
  ];

  /// One laid-out glyph per icon, at 24px; scaled when drawn.
  static final List<TextPainter> _glyphs = [
    for (final icon in _icons)
      TextPainter(
        text: TextSpan(
          text: String.fromCharCode(icon.codePoint),
          style: TextStyle(
            fontFamily: icon.fontFamily,
            package: icon.fontPackage,
            fontSize: 24,
            color: _ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  /// A crown in a 24px box, centred on the origin.
  static final Path _crown = Path()
    ..moveTo(-10, 8)
    ..lineTo(-10, -6)
    ..lineTo(-5, 0)
    ..lineTo(0, -9)
    ..lineTo(5, 0)
    ..lineTo(10, -6)
    ..lineTo(10, 8)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final tiles = _tiles.putIfAbsent((seed, size), () {
      // Few sizes ever show; drop them all rather than track which is old.
      if (_tiles.length >= 8) {
        for (final picture in _tiles.values) {
          picture.dispose();
        }
        _tiles.clear();
      }
      return _record(size);
    });
    canvas
      ..save()
      ..translate(0, shift * _cell)
      ..drawPicture(tiles)
      ..restore();
  }

  /// The pattern for [seed] at [size], drawn once: frames only slide it.
  static final Map<(int, Size), ui.Picture> _tiles = {};

  ui.Picture _record(Size size) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final random = math.Random(seed);
    final crownPaint = Paint()..color = _ink;
    final rows = (size.height / _cell).ceil() + 1;
    final columns = (size.width / _cell).ceil() + 1;
    for (var row = -1; row < rows; row++) {
      for (var column = -1; column < columns; column++) {
        final kind = random.nextInt(_icons.length + 1);
        final angle = (random.nextDouble() - 0.5) * 0.9;
        final scale = 0.7 + random.nextDouble() * 0.5;
        canvas
          ..save()
          ..translate(
            (column + (row.isOdd ? 0.5 : 0) + 0.5) * _cell,
            (row + 0.5) * _cell,
          )
          ..rotate(angle)
          ..scale(scale);
        if (kind == _icons.length) {
          canvas.drawPath(_crown, crownPaint);
        } else {
          _glyphs[kind].paint(canvas, const Offset(-12, -12));
        }
        canvas.restore();
      }
    }
    return recorder.endRecording();
  }

  @override
  bool shouldRepaint(_CelebrationPattern old) =>
      old.shift != shift || old.seed != seed;
}

extension StoryReveal on Widget {
  /// Fades and slides this in when its card becomes [active], after [delay];
  /// back to hidden when the card is left, so it plays again on return.
  Widget reveal(bool active, {Duration delay = Duration.zero}) =>
      animate(target: active ? 1 : 0)
          .fadeIn(delay: delay, duration: 450.ms)
          .slideY(
            begin: 0.15,
            end: 0,
            delay: delay,
            duration: 450.ms,
            curve: Curves.easeOutCubic,
          );

  /// Pops this in with a scale when its card becomes [active].
  Widget pop(bool active, {Duration delay = Duration.zero}) =>
      animate(target: active ? 1 : 0)
          .fadeIn(delay: delay, duration: 300.ms)
          .scaleXY(
            begin: 0.6,
            end: 1,
            delay: delay,
            duration: 500.ms,
            curve: Curves.easeOutBack,
          );
}

/// A number that counts up from zero to [value] when its card is [active].
class CountUp extends StatelessWidget {
  final int value;
  final bool active;
  final TextStyle? style;
  final String Function(int value)? format;

  const CountUp({
    super.key,
    required this.value,
    required this.active,
    this.style,
    this.format,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: active ? value.toDouble() : 0),
      duration: const Duration(milliseconds: 1200),
      curve: Curves.easeOutCubic,
      builder: (context, shown, _) {
        final n = shown.round();
        return Text(format?.call(n) ?? '$n', style: style);
      },
    );
  }
}

/// The big headline figure style on a story card.
TextStyle? storyFigure(BuildContext context, {double size = 72}) =>
    Theme.of(context).textTheme.displayLarge?.copyWith(
      color: storyInk,
      fontSize: size,
      fontWeight: FontWeight.w900,
      height: 1,
    );

/// Supporting text on a story card.
TextStyle? storyBody(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: storyInkSoft, height: 1.3);
