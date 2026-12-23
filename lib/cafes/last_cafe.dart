import 'package:shared_preferences/shared_preferences.dart';

/// The last cafe opened, kept on this device to offer a way back to it.
abstract final class LastCafe {
  static const String storageKey = 'last_cafe_id';

  static Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(storageKey);

  static Future<void> remember(String id) async =>
      (await SharedPreferences.getInstance()).setString(storageKey, id);

  static Future<void> forget() async =>
      (await SharedPreferences.getInstance()).remove(storageKey);
}
