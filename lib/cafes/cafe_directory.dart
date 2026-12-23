import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'cafe.dart';

/// The cafes we know, from `cafes.json` beside the app. Fetched once per
/// visit; a failed fetch isn't kept, so asking again tries again.
class CafeDirectory {
  static CafeDirectory instance = CafeDirectory();

  final http.Client? _client;
  Future<List<Cafe>>? _cafes;

  CafeDirectory({http.Client? client}) : _client = client;

  static Uri get _url => kIsWeb
      ? Uri.base.resolve('/cafes.json')
      : Uri.parse('https://www.howmanymeeple.com/cafes.json');

  Future<List<Cafe>> cafes() => _cafes ??= _fetch();

  /// The cafe with [id], or null when there is none.
  Future<Cafe?> find(String id) async =>
      (await cafes()).where((cafe) => cafe.id == id).firstOrNull;

  Future<List<Cafe>> _fetch() async {
    try {
      final response = await (_client?.get(_url) ?? http.get(_url));
      if (response.statusCode != 200) {
        throw Exception('Cafe list: HTTP ${response.statusCode}');
      }
      return parseCafes(utf8.decode(response.bodyBytes));
    } catch (_) {
      _cafes = null;
      rethrow;
    }
  }
}
