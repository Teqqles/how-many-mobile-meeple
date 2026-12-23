import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';
import 'package:how_many_mobile_meeple/api/partial_loads.dart';

typedef DelayFunction = Future<void> Function(Duration duration);

class HttpRetryClient {
  static const int _initialBackoffSeconds = 2;
  static const int _maxBackoffSeconds = 30;

  /// The longest wait between asks when taking partial results: the API
  /// serves the first part as soon as BGG has listed the source, so a long
  /// sleep only delays it. These asks are cheap - answered from the cache.
  static const int _maxPartialBackoffSeconds = 5;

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

  /// What [progress] and [partials] know the source at [url] by.
  static String loadingKey(Uri url) => url.path.toLowerCase();

  /// With [acceptPartial], a source the API is still gathering comes back
  /// as soon as part of it is cached (see [PartialLoads.isPartial]), rather
  /// than after the wait: only for callers that come back for the rest.
  /// Without [waitForPending] too, a source the API has nothing of yet comes
  /// back at once as its 202, noted as loading, rather than being waited on.
  static Future<http.Response> getWithRetry(
    Uri url, {
    Map<String, String>? headers,
    Set<int> retryableStatuses = const {202},
    bool acceptPartial = false,
    bool waitForPending = true,
  }) async {
    final deadline = DateTime.now().add(_retryTimeout);
    int backoff = _initialBackoffSeconds;
    final maxBackoff = acceptPartial
        ? _maxPartialBackoffSeconds
        : _maxBackoffSeconds;

    final isCorsProxy = url.path.contains('/cors-proxy/');
    final mergedHeaders = {
      if (!isCorsProxy) 'Accept-Encoding': 'gzip',
      if (acceptPartial) PartialLoads.acceptHeader: 'true',
      ...?headers,
    };

    final key = loadingKey(url);
    http.Response? last;
    try {
      while (true) {
        final client = _testClient ?? http.Client();
        try {
          final response = last = await client.get(url, headers: mergedHeaders);
          if (response.statusCode == 202) unawaited(progress.waiting(key));

          if (!retryableStatuses.contains(response.statusCode) ||
              !waitForPending ||
              DateTime.now().isAfter(deadline)) {
            return response;
          }

          await _delayFn(Duration(seconds: backoff));
          backoff = (backoff * 2).clamp(0, maxBackoff);
        } finally {
          if (_testClient == null) {
            client.close();
          }
        }
      }
    } finally {
      // Still 202 (timed out) or thrown: the API may yet finish, so a later
      // visit should hear it is still loading. Anything else ends the wait.
      // A caller not waiting on a 202 is coming back for it: still waiting.
      switch (last?.statusCode) {
        case null:
          break;
        case 202 when !waitForPending:
          if (acceptPartial) partials.record(key, last!);
        case 202:
          progress.gaveUp(key);
        default:
          unawaited(progress.done(key));
          if (acceptPartial) partials.record(key, last!);
      }
    }
  }
}
