import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Shows the PDF at [source] in an iframe filling the space it is given, in
/// the browser's own PDF viewer. The frame is not sandboxed: browsers won't
/// run their PDF viewer in one that is.
Widget buildDocumentFrame(Uri source) => HtmlElementView.fromTagName(
  key: ValueKey(source),
  tagName: 'iframe',
  onElementCreated: (element) {
    final frame = element as web.HTMLIFrameElement
      ..src = source.toString()
      ..referrerPolicy = 'strict-origin-when-cross-origin'
      ..title = 'Rulebook';
    frame.style
      ..border = 'none'
      ..width = '100%'
      ..height = '100%';
  },
);
