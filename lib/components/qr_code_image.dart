import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Draws [data] as a QR code filling the width it is given. Always black on
/// white, even in dark mode: many cameras can't read one the other way round.
class QrCodeImage extends StatelessWidget {
  final QrImage _code;
  final String semanticsLabel;

  QrCodeImage._(this._code, this.semanticsLabel);

  /// Null when [data] is more than a QR code can hold.
  ///
  /// The lowest error correction keeps the squares as large as can be. The rest
  /// is for damaged print, which a screen has no need of.
  static QrCodeImage? tryFrom(
    String data, {
    required String semanticsLabel,
    QrErrorCorrectLevel errorCorrectLevel = QrErrorCorrectLevel.low,
  }) {
    try {
      final code = QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: errorCorrectLevel,
      );
      return QrCodeImage._(QrImage(code), semanticsLabel);
    } on InputTooLongException {
      return null;
    }
  }

  /// The code as a PNG big enough to print. Each square is a whole number of
  /// pixels, so its edges stay sharp.
  Future<Uint8List> toPng() async {
    const pixelsPerSquare = 32;
    final width =
        (_code.moduleCount + 2 * _QrPainter._margin) * pixelsPerSquare;
    final recorder = ui.PictureRecorder();
    _QrPainter(_code).paint(Canvas(recorder), Size.square(width.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, width);
    picture.dispose();
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: semanticsLabel,
    image: true,
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _QrPainter(_code)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  /// The blank border scanners need around a code, in squares.
  static const int _margin = 4;

  final QrImage code;

  _QrPainter(this.code);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width / (code.moduleCount + 2 * _margin);
    final dark = Path();
    for (var row = 0; row < code.moduleCount; row++) {
      for (var column = 0; column < code.moduleCount; column++) {
        if (!code.isDark(row, column)) continue;
        dark.addRect(
          Rect.fromLTWH(
            (column + _margin) * side,
            (row + _margin) * side,
            side,
            side,
          ),
        );
      }
    }
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = Colors.white)
      // One path, as separate squares would show hairline gaps between them.
      ..drawPath(dark, Paint()..color = Colors.black);
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.code != code;
}
