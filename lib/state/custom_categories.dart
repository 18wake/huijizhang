import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_icons.dart';
import '../core/constants/categories.dart';

/// 自定义分类（用户自己添加的分类名 + 自选彩色图标）。
///
/// 仅保存在本机 SharedPreferences，按账单类型分组；
/// 条目格式 `名字|图标名`（旧版纯名字数据自动兼容，图标走兜底）；
/// 分类 key 形如 `custom:0:打车`。
class CustomCategories extends ChangeNotifier {
  CustomCategories(this._prefs) {
    _rebuildRegistry();
  }

  static const String _prefix = 'custom_categories.';

  /// custom key → 图标名（全局静态注册表，供账单列表等只知道 key 的场景查图标）。
  static final Map<String, String> _iconByKey = <String, String>{};

  final SharedPreferences _prefs;

  static Future<CustomCategories> load() async =>
      CustomCategories(await SharedPreferences.getInstance());

  /// 某种账单类型下的自定义分类。
  List<CategoryDef> of(int type) {
    final raw = _prefs.getStringList('$_prefix$type') ?? const <String>[];
    return <CategoryDef>[
      for (final entry in raw) customDef(type, entry),
    ];
  }

  /// 解析存储条目（`名字|图标名` 兼容旧版纯名字）。
  static (String, String) _split(String entry) {
    final i = entry.indexOf('|');
    if (i < 0) {
      return (entry, AppIcons.fallback);
    }
    final icon = entry.substring(i + 1);
    return (entry.substring(0, i), icon.isEmpty ? AppIcons.fallback : icon);
  }

  /// 构造一个自定义分类定义（编辑回显也用它）；[entry] 为存储条目。
  static CategoryDef customDef(int type, String entry) {
    final (name, icon) = _split(entry);
    return CategoryDef(
      'custom:$type:$name',
      name,
      Icons.label_outline_rounded,
      type,
      icon,
    );
  }

  /// custom key → 图标名；非自定义 key 走内置分类映射。
  static String iconNameOfKey(String key) {
    if (isCustomKey(key)) {
      return _iconByKey[key] ?? AppIcons.fallback;
    }
    return AppIcons.nameOfCategory(key);
  }

  /// 是否为自定义分类 key。
  static bool isCustomKey(String? key) => (key ?? '').startsWith('custom:');

  /// 新增自定义分类（重名则更新其图标）。
  Future<void> add(int type, String name, [String icon = AppIcons.fallback]) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final key = '$_prefix$type';
    final entries =
        List<String>.from(_prefs.getStringList(key) ?? const <String>[]);
    entries.removeWhere((e) => _split(e).$1 == trimmed);
    entries.add('$trimmed|$icon');
    await _prefs.setStringList(key, entries);
    _rebuildRegistry();
    notifyListeners();
  }

  /// 删除自定义分类。
  Future<void> remove(int type, String name) async {
    final key = '$_prefix$type';
    final entries =
        List<String>.from(_prefs.getStringList(key) ?? const <String>[]);
    final before = entries.length;
    entries.removeWhere((e) => _split(e).$1 == name);
    if (entries.length != before) {
      await _prefs.setStringList(key, entries);
      _rebuildRegistry();
      notifyListeners();
    }
  }

  /// 重建 custom key → 图标名 注册表。
  void _rebuildRegistry() {
    _iconByKey.clear();
    for (final type in const <int>[0, 1, 2]) {
      final entries = _prefs.getStringList('$_prefix$type') ?? const <String>[];
      for (final entry in entries) {
        final (name, icon) = _split(entry);
        _iconByKey['custom:$type:$name'] = icon;
      }
    }
  }
}
