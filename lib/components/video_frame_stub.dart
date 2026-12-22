import 'package:flutter/widgets.dart';

/// Away from the web there is no iframe to play in, so this shows a blank
/// frame; tests run here.
Widget buildVideoFrame(Uri source) =>
    const ColoredBox(color: Color(0xFF000000), child: SizedBox.expand());
