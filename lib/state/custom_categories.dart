import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/categories.dart';

/// 自定义分类（用户自己添加的分类名）。
///
/// 仅保存在本机 SharedPreferences，按账单类型分组；
/// 分类 key 形如 `custom:0:打车`，图标统一走兜底图标。
class CustomCategories extends ChangeNotifier {
  CustomCategories(this._prefs);

  static const String _prefix = 'custom_categories.';

  final SharedPreferences _prefs;

  static Future<CustomCategories> load() async =>
      CustomCategories(await SharedPreferences.getInstance());

  /// 某种账单类型下的自定义分类。
  List<CategoryDef> of(int type) {
    final names = _prefs.getStringList('$_prefix$type') ?? const <String>[];
    return <CategoryDef>[
      for (final name in names) customDef(type, name),
    ];
  }

  /// 构造一个自定义分类定义（编辑回显也用它）。
  static CategoryDef customDef(int type, String name) => CategoryDef(
        'custom:$type:$name',
        name,
        Icons.label_outline_rounded,
        type,
      );

  /// 是否为自定义分类 key。
  static bool isCustomKey(String? key) => (key ?? '').startsWith('custom:');

  /// 新增自定义分类（重名忽略）。
  Future<void> add(int type, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final key = '$_prefix$type';
    final names =
        List<String>.from(_prefs.getStringList(key) ?? const <String>[]);
    if (names.contains(trimmed)) {
      return;
    }
    names.add(trimmed);
    await _prefs.setStringList(key, names);
    notifyListeners();
  }

  /// 删除自定义分类。
  Future<void> remove(int type, String name) async {
    final key = '$_prefix$type';
    final names =
        List<String>.from(_prefs.getStringList(key) ?? const <String>[]);
    if (names.remove(name)) {
      await _prefs.setStringList(key, names);
      notifyListeners();
    }
  }
}
