import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The last cafe opened, kept on this device to offer a way back to it.
abstract final class LastCafe {
  static const String storageKey = 'last_cafe_id';

  static final ValueNotifier<int> _opened = ValueNotifier(0);

  /// Tells of each cafe opened, so a page left underneath can keep up.
  static Listenable get changes => _opened;

  static Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(storageKey);

  static Future<void> remember(String id) async {
    await (await SharedPreferences.getInstance()).setString(storageKey, id);
    _opened.value++;
  }

  static Future<void> forget() async =>
      (await SharedPreferences.getInstance()).remove(storageKey);
}
