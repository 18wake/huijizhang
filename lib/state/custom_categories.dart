import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_icons.dart';
import '../core/constants/categories.dart';
import '../data/services/category_icon_mirror.dart';
import '../data/services/notification_parser.dart';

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

  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  /// 把分类清单（内置 + 自定义，含图标名）镜像到 filesDir/custom_categories.json，
  /// 并把全部图标栅格化成 PNG 镜像到 filesDir/cat_icons/（支付悬浮窗渲染图标按钮）。
  Future<void> syncMirror() => _syncMirror(const []);

  Future<void> _syncMirror(List<String> importedKeys,
      {bool syncIcons = true}) async {
    try {
      final list = <Map<String, Object>>[];
      for (final def in const <CategoryDef>[
        ...AppCategories.expense,
        ...AppCategories.income,
        ...AppCategories.transfer,
      ]) {
        list.add(<String, Object>{
          'key': def.key,
          'name': def.name,
          'type': def.type,
          'icon': iconNameOfKey(def.key),
        });
      }
      for (final type in const <int>[0, 1, 2]) {
        final entries =
            _prefs.getStringList('$_prefix$type') ?? const <String>[];
        for (final entry in entries) {
          final (name, icon) = _split(entry);
          list.add(<String, Object>{
            'key': 'custom:$type:$name',
            'name': name,
            'type': type,
            'icon': icon,
          });
        }
      }
      await _channel.invokeMethod('syncCustomCategories', <String, Object?>{
        'json': jsonEncode(list),
        'importedKeys': importedKeys
      });
      if (syncIcons) {
        await CategoryIconMirror.sync(list.map((e) => e['icon']! as String));
      }
    } catch (_) {}
  }

  /// 导入支付悬浮窗离线创建的分类。原生侧收到新镜像后才移除待同步条目。
  Future<void> importOverlayCategories() async {
    try {
      final pending =
          await _channel.invokeListMethod<String>('getOverlayCustomCategories');
      if (pending == null || pending.isEmpty) return;
      final imported = <String>[];
      var changed = false;
      for (final type in const [TxType.expense, TxType.income]) {
        final storageKey = '$_prefix$type';
        final entries = [...?_prefs.getStringList(storageKey)];
        final names = entries.map((entry) => _split(entry).$1).toSet();
        final additions = pending
            .map((key) => AppCategories.find(key, null))
            .whereType<CategoryDef>()
            .where((def) =>
                isCustomKey(def.key) &&
                def.type == type &&
                !def.name.contains('|'))
            .toList();
        final originalLength = entries.length;
        for (final def in additions) {
          if (names.add(def.name)) {
            entries.add('${def.name}|${AppIcons.fallback}');
          }
        }
        if (entries.length != originalLength) {
          if (!await _prefs.setStringList(storageKey, entries)) continue;
          changed = true;
        }
        imported.addAll(additions.map((def) => def.key));
      }
      if (changed) {
        _rebuildRegistry();
        notifyListeners();
      }
      if (imported.isNotEmpty) {
        await _syncMirror(imported, syncIcons: false);
      }
    } catch (_) {
      // 原生待同步列表保留，下次回到应用或捕获支付时重试。
    }
  }

  static const String _overridePrefix = 'category_icon_override.';

  /// custom key → 图标名（全局静态注册表，供账单列表等只知道 key 的场景查图标）。
  static final Map<String, String> _iconByKey = <String, String>{};

  /// 任意分类 key（含内置）→ 用户自定义图标名覆盖。
  static final Map<String, String> _overrideByKey = <String, String>{};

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
  /// 任意 key 若有用户图标覆盖则优先。
  static String iconNameOfKey(String key) {
    final override = _overrideByKey[key];
    if (override != null && override.isNotEmpty) {
      return override;
    }
    if (isCustomKey(key)) {
      return _iconByKey[key] ?? AppIcons.fallback;
    }
    return AppIcons.nameOfCategory(key);
  }

  /// 为任意分类（含内置）设置自定义图标。
  Future<void> setIconOverride(String key, String icon) async {
    await _prefs.setString('$_overridePrefix$key', icon);
    _rebuildRegistry();
    notifyListeners();
    await syncMirror();
  }

  /// 清除某分类的自定义图标覆盖（回到默认）。
  Future<void> clearIconOverride(String key) async {
    await _prefs.remove('$_overridePrefix$key');
    _rebuildRegistry();
    notifyListeners();
    await syncMirror();
  }

  /// 是否为自定义分类 key。
  static bool isCustomKey(String? key) => (key ?? '').startsWith('custom:');

  /// 新增自定义分类（重名则更新其图标）。
  Future<void> add(int type, String name,
      [String icon = AppIcons.fallback]) async {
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
    await syncMirror();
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
      await syncMirror();
    }
  }

  /// 重建 custom key → 图标名 注册表与图标覆盖表。
  void _rebuildRegistry() {
    _iconByKey.clear();
    final names = <int, List<(String, String)>>{};
    for (final type in const <int>[0, 1, 2]) {
      final entries = _prefs.getStringList('$_prefix$type') ?? const <String>[];
      final list = <(String, String)>[];
      for (final entry in entries) {
        final (name, icon) = _split(entry);
        final key = customDef(type, entry).key;
        _iconByKey[key] = icon;
        list.add((key, name));
      }
      names[type] = list;
    }
    // 自动记账分类匹配用：用户新建的分类名立即参与文本命中。
    NotificationParser.customCategoryNames
      ..clear()
      ..addAll(names);
    _overrideByKey.clear();
    for (final entry in _prefs.getKeys()) {
      if (entry.startsWith(_overridePrefix)) {
        final icon = _prefs.getString(entry);
        if (icon != null && icon.isNotEmpty) {
          _overrideByKey[entry.substring(_overridePrefix.length)] = icon;
        }
      }
    }
  }
}
