import 'package:flutter/widgets.dart';

/// Away from the web there is no iframe to read in, so this shows a blank
/// frame; tests run here.
Widget buildDocumentFrame(Uri source) =>
    const ColoredBox(color: Color(0xFFFFFFFF), child: SizedBox.expand());
