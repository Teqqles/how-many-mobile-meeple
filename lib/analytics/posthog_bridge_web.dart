import 'dart:js_interop';

import 'posthog_analytics.dart';

extension type _HmmAnalytics._(JSObject _) implements JSObject {
  external void start(String projectKey);
  external void capture(String event, String propertiesJson);
  external JSPromise<JSString?> variant(String flag, int timeoutMs);
}

@JS('hmmAnalytics')
external _HmmAnalytics? get _hmmAnalytics;

/// The bridge defined by web/analytics.js, or null when that script didn't
/// load (e.g. blocked), in which case the app falls back to no analytics.
PostHogBridge? createPostHogBridge() {
  final js = _hmmAnalytics;
  return js == null ? null : _JsPostHogBridge(js);
}

class _JsPostHogBridge implements PostHogBridge {
  final _HmmAnalytics _js;

  _JsPostHogBridge(this._js);

  @override
  void start(String projectKey) => _js.start(projectKey);

  @override
  void capture(String event, String propertiesJson) =>
      _js.capture(event, propertiesJson);

  @override
  Future<String?> variant(String flag, int timeoutMs) async =>
      (await _js.variant(flag, timeoutMs).toDart)?.toDart;
}
