import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Plays [source] in an iframe filling the space it is given. YouTube's own
/// controls stay available, including its full-screen button.
Widget buildVideoFrame(Uri source) => HtmlElementView.fromTagName(
  key: ValueKey(source),
  tagName: 'iframe',
  onElementCreated: (element) {
    final frame = element as web.HTMLIFrameElement
      ..src = source.toString()
      ..allow = 'autoplay; encrypted-media; picture-in-picture; fullscreen'
      ..allowFullscreen = true
      // YouTube refuses to play embeds that send no referrer.
      ..referrerPolicy = 'strict-origin-when-cross-origin'
      ..title = 'How-to-play video';
    frame.style
      ..border = 'none'
      ..width = '100%'
      ..height = '100%';
  },
);
