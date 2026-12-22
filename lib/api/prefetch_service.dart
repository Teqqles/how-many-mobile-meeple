import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/app_common.dart';
import 'package:how_many_mobile_meeple/model/item.dart';

class PrefetchService {
  static final Set<String> _warmed = {};
  static http.Client? _testClient;

  static void setTestClient(http.Client client) => _testClient = client;
  static void resetTestClient() {
    _testClient = null;
    _warmed.clear();
  }

  static Future<void> warmCache(Item item) =>
      warm(item.itemType.name, item.name);

  /// Asks the API to load [username]'s plays and collection ahead of the
  /// requests for them. A big history can't be fetched within one request:
  /// prefetched, the collection request answers "still loading" (retried)
  /// rather than timing out.
  static Future<void> warmPlayer(String username) async {
    await (warm('plays', username), warm('collection', username)).wait;
  }

  /// Asks the API to prefetch [sourceType] [sourceId], once a visit.
  static Future<void> warm(String sourceType, String sourceId) async {
    final key = '$sourceType:$sourceId';
    if (!_warmed.add(key)) return;
    final client = _testClient ?? http.Client();
    try {
      await client.post(
        Uri.parse('${AppCommon.boardGameGeekProxyUrl}/prefetch'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'source_type': sourceType, 'source_id': sourceId}),
      );
    } catch (_) {
      _warmed.remove(key);
    } finally {
      if (_testClient == null) client.close();
    }
  }
}
