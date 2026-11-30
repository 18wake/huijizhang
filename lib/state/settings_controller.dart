import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_icons.dart';

/// 本地设置：暗黑模式、密码锁、已使用天数、图标包。
/// 全部只写 SharedPreferences（本机键值），不联网、不上传。
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs) {
    // 启动即恢复上次选定的图标包（全局渲染从第一帧就生效）。
    AppIcons.packNotifier.value = iconPack;
  }

  static const String _keyThemeMode = 'settings.theme_mode';
  static const String _keyLockEnabled = 'settings.lock_enabled';
  static const String _keyLockPin = 'settings.lock_pin';
  static const String _keyFirstOpen = 'settings.first_open_at';
  static const String _keyIconPack = 'settings.icon_pack';

  final SharedPreferences _prefs;

  /// 抽屉用户信息（本机固定值）
  static const String userName = 'langwei';
  static const String bookName = '日常账本';

  /// App 显示版本（v{主}.{次}.{当日迭代}.{月日}）。
  /// 从安装包读取，避免版本展示与实际安装版本不一致。
  static String appVersion = '未知';

  static Future<void> initAppVersion() async {
    appVersion = '未知';
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) appVersion = 'v${info.version}';
    } catch (_) {
      // 读取失败时明确显示未知，不展示过期的固定版本。
    }
  }

  static Future<SettingsController> load() async {
    // 在首帧前读取安装包元数据，设置页、关于页与开源页使用同一实际版本。
    await initAppVersion();
    return SettingsController(await SharedPreferences.getInstance());
  }

  ThemeMode get themeMode {
    switch (_prefs.getString(_keyThemeMode)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  set themeMode(ThemeMode value) {
    final text = value == ThemeMode.light
        ? 'light'
        : (value == ThemeMode.dark ? 'dark' : 'system');
    _prefs.setString(_keyThemeMode, text);
    notifyListeners();
  }

  /// 设置页「暗黑模式」开关。
  bool get isDarkModeOn => themeMode == ThemeMode.dark;

  void toggleDarkMode(bool enabled) =>
      themeMode = enabled ? ThemeMode.dark : ThemeMode.light;

  /// 密码锁
  bool get lockEnabled => _prefs.getBool(_keyLockEnabled) ?? false;

  set lockEnabled(bool value) {
    _prefs.setBool(_keyLockEnabled, value);
    notifyListeners();
  }

  String? get lockPin => _prefs.getString(_keyLockPin);

  Future<void> setLockPin(String pin) async {
    await _prefs.setString(_keyLockPin, pin);
    notifyListeners();
  }

  /// 图标包：彩色经典（fluent）/ 简约浅蓝（material）。默认彩色经典。
  IconPack get iconPack => _prefs.getString(_keyIconPack) == 'material'
      ? IconPack.material
      : IconPack.fluent;

  set iconPack(IconPack value) {
    _prefs.setString(
        _keyIconPack, value == IconPack.material ? 'material' : 'fluent');
    AppIcons.packNotifier.value = value;
    notifyListeners();
  }

  /// 已使用 N 天（抽屉展示「已使用1天」）。首次访问时落盘起始时间。
  int get usedDays {
    final first = _prefs.getInt(_keyFirstOpen);
    if (first == null) {
      _prefs.setInt(_keyFirstOpen, DateTime.now().millisecondsSinceEpoch);
      return 1;
    }
    final start = DateTime.fromMillisecondsSinceEpoch(first);
    final days = DateTime.now()
            .difference(DateTime(start.year, start.month, start.day))
            .inDays +
        1;
    return days < 1 ? 1 : days;
  }
}
