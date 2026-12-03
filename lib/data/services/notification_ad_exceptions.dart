import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 按通知来源应用配置的营销词过滤特例。空映射表示用户已清空默认特例。
class NotificationAdExceptions {
  static const key = 'settings.notification_ad_exceptions';
  static const defaults = <String, List<String>>{
    'com.eg.android.AlipayGphone': ['积分'],
  };

  static Map<String, List<String>> decode(String? raw) {
    if (raw == null) return copy(defaults);
    try {
      final value = jsonDecode(raw);
      if (value is! Map<String, dynamic>) return copy(defaults);
      return value.map((packageName, keywords) {
        if (keywords is! List) throw const FormatException('invalid keywords');
        return MapEntry(
          packageName,
          keywords
              .whereType<String>()
              .map((word) => word.trim())
              .where((word) => word.isNotEmpty)
              .toSet()
              .toList(),
        );
      })
        ..removeWhere(
            (packageName, keywords) => packageName.isEmpty || keywords.isEmpty);
    } catch (_) {
      return copy(defaults);
    }
  }

  static Map<String, List<String>> copy(Map<String, List<String>> source) =>
      source.map((key, value) => MapEntry(key, List<String>.from(value)));

  static Future<Map<String, List<String>>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return decode(prefs.getString(key));
  }

  static Future<bool> save(Map<String, List<String>> rules) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.setString(key, jsonEncode(rules));
  }

  static bool matches(
      Map<String, List<String>> rules, String? packageName, String text) {
    if (packageName == null) return false;
    return rules[packageName]?.any(text.contains) ?? false;
  }
}
