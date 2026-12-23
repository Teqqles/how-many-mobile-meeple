import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:how_many_mobile_meeple/cafes/cafe_directory.dart';

import '../helpers/sync_mock_client.dart';

/// Two cafes; by town, Leeds comes before York.
const List<Map<String, Object>> cafeRecords = [
  {
    'id': 'york-cafe',
    'name': 'York Dice',
    'town': 'York',
    'lat': 53.96,
    'lng': -1.0873,
    'sources': [
      {'type': 'collection', 'id': 'yorkdice'},
    ],
  },
  {
    'id': 'leeds-cafe',
    'name': 'Café Leeds',
    'town': 'Leeds',
    'lat': 53.7997,
    'lng': -1.5492,
    'website': 'https://cafe.example/',
    'sources': [
      {'type': 'geeklist', 'id': '111'},
      {'type': 'geeklist', 'id': '222'},
    ],
  },
];

http.Response cafeListResponse() =>
    http.Response.bytes(utf8.encode(jsonEncode({'cafes': cafeRecords})), 200);

CafeDirectory cafeDirectory() =>
    CafeDirectory(client: SyncMockClient((_) => cafeListResponse()));
