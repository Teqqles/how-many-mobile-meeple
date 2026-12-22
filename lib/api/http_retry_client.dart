import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';

typedef DelayFunction = Future<void> Function(Duration duration);

class HttpRetryClient {
  static const int _initialBackoffSeconds = 2;
  static const int _maxBackoffSeconds = 30;

  /// How long to keep asking while the API gathers a source from BGG: the
  /// biggest histories take over ten minutes.
  static const Duration _retryTimeout = Duration(minutes: 20);

  /// Told of each wait on a 202, for the "still loading" notice.
  static BggLoadProgress progress = BggLoadProgress.instance;

  /// Told of each answer to a request that [acceptPartial]s.
  static PartialLoads partials = PartialLoads.instance;

  static http.Client? _testClient;
  static DelayFunction _delayFn = (d) => Future.delayed(d);

  static void setTestClient(http.Client client) {
    _testClient = client;
  }

  static void resetTestClient() {
    _testClient = null;
  }

  static void setDelayFunction(DelayFunction fn) {
    _delayFn = fn;
  }

  static void resetDelayFunction() {
    _delayFn = (d) => Future.delayed(d);
  }

  /// With [acceptPartial], a source the API is still gathering comes back
  /// as soon as part of it is cached (see [PartialLoads.isPartial]), rather
  /// than after the wait: only for callers that come back for the rest.
  static Future<http.Response> getWithRetry(
    Uri url, {
    Map<String, String>? headers,
    Set<int> retryableStatuses = const {202},
    bool acceptPartial = false,
  }) async {
    final deadline = DateTime.now().add(_retryTimeout);
    int backoff = _initialBackoffSeconds;

    final isCorsProxy = url.path.contains('/cors-proxy/');
    final mergedHeaders = {
      if (!isCorsProxy) 'Accept-Encoding': 'gzip',
      if (acceptPartial) PartialLoads.acceptHeader: 'true',
      ...?headers,
    };

    final key = url.path.toLowerCase();
    http.Response? last;
    try {
      while (true) {
        final client = _testClient ?? http.Client();
        try {
          final response = last = await client.get(url, headers: mergedHeaders);
          if (response.statusCode == 202) unawaited(progress.waiting(key));

          if (!retryableStatuses.contains(response.statusCode) ||
              DateTime.now().isAfter(deadline)) {
            return response;
          }

          await _delayFn(Duration(seconds: backoff));
          backoff = (backoff * 2).clamp(0, _maxBackoffSeconds);
        } finally {
          if (_testClient == null) {
            client.close();
          }
        }
      }
    } finally {
      // Still 202 (timed out) or thrown: the API may yet finish, so a later
      // visit should hear it is still loading. Anything else ends the wait.
      switch (last?.statusCode) {
        case null:
          break;
        case 202:
          progress.gaveUp(key);
        default:
          unawaited(progress.done(key));
          if (acceptPartial) partials.record(key, last!);
      }
    }
  }
}
