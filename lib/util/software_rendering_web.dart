import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// WEBGL_debug_renderer_info's UNMASKED_RENDERER_WEBGL.
const _unmaskedRenderer = 0x9246;

/// What browsers call their CPU renderers.
final _softwareRenderer = RegExp(
  'swiftshader|llvmpipe|softpipe|software|basic render',
  caseSensitive: false,
);

/// Whether the browser is drawing without a GPU (hardware acceleration off,
/// or a blocklisted driver), where live blurs and confetti stutter.
///
/// Asks for a WebGL context that refuses a "major performance caveat",
/// which browsers deny when they would fall back to software; failing that
/// test, looks for a software renderer by name. Never throws: a browser
/// that can't be asked is assumed to cope.
bool isSoftwareRendered() {
  try {
    final context = web.HTMLCanvasElement().getContext(
      'webgl',
      {'failIfMajorPerformanceCaveat': true}.jsify(),
    );
    if (context == null) return true;
    final gl = context as web.WebGLRenderingContext;
    try {
      if (gl.getExtension('WEBGL_debug_renderer_info') == null) return false;
      final renderer = gl.getParameter(_unmaskedRenderer).dartify();
      return renderer is String && _softwareRenderer.hasMatch(renderer);
    } finally {
      // Browsers cap live WebGL contexts: give this one back now.
      (gl.getExtension('WEBGL_lose_context') as web.WEBGL_lose_context?)
          ?.loseContext();
    }
  } catch (_) {
    return false;
  }
}
