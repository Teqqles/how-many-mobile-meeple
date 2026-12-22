import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

/// Anonymous usage analytics. Widgets record what people do through this
/// interface and never see the vendor behind it.
///
/// Properties must never identify anyone: no BGG usernames, geeklist ids,
/// game names or ids, or free text. Send counts and choices only.
abstract class Analytics {
  /// Records a feature use, e.g. `track('search_shared', {'via': 'sheet'})`.
  void track(String event, [Map<String, Object> properties = const {}]);

  /// Records a screen view by route pattern (`/list/:payload`), never the
  /// concrete location, which carries usernames and filters.
  void screen(String routePattern);

  /// This visitor's variant of feature flag [flag], or null when there is
  /// none to give (no analytics, opted out, flags unavailable). Asking counts
  /// the visitor as exposed to the experiment, so ask only when about to act
  /// on the answer.
  Future<String?> variant(String flag);
}

/// Sends nothing. Used off the web, without a project key, and in tests.
class NoopAnalytics implements Analytics {
  const NoopAnalytics();

  @override
  void track(String event, [Map<String, Object> properties = const {}]) {}

  @override
  void screen(String routePattern) {}

  @override
  Future<String?> variant(String flag) async => null;
}

extension AnalyticsContext on BuildContext {
  /// The app's [Analytics], or a no-op when none is provided (e.g. a widget
  /// test that doesn't care about analytics).
  Analytics get analytics {
    try {
      return Provider.of<Analytics>(this, listen: false);
    } on ProviderNotFoundException {
      return const NoopAnalytics();
    }
  }
}
