import 'package:how_many_mobile_meeple/analytics/analytics.dart';

/// Records analytics calls so tests can assert on them.
class FakeAnalytics implements Analytics {
  final List<(String, Map<String, Object>)> events = [];
  final List<String> screens = [];

  @override
  void track(String event, [Map<String, Object> properties = const {}]) {
    events.add((event, properties));
  }

  @override
  void screen(String routePattern) {
    screens.add(routePattern);
  }
}
