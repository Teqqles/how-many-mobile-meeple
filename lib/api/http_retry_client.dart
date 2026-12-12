import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/api/bgg_load_progress.dart';

typedef DelayFunction = Future<void> Function(Duration duration);

class HttpRetryClient {
  static const int _initialBackoffSeconds = 2;
  static const int _maxBackoffSeconds = 30;

  /// How long to keep asking while the API gathers a source from BGG: the
  /// biggest histories take over ten minutes.
  static const Duration _retryTimeout = Duration(minutes: 20);

  /// Told of each wait on a 202, for the "still loading" notice.
  static BggLoadProgress progress = BggLoadProgress.instance;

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

  static Future<http.Response> getWithRetry(
    Uri url, {
    Map<String, String>? headers,
    Set<int> retryableStatuses = const {202},
  }) async {
    final deadline = DateTime.now().add(_retryTimeout);
    int backoff = _initialBackoffSeconds;

    final isCorsProxy = url.path.contains('/cors-proxy/');
    final mergedHeaders = {
      if (!isCorsProxy) 'Accept-Encoding': 'gzip',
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
      }
    }
  }
}
