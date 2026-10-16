import 'package:flutter/material.dart';

/// 明暗两套主题（设置·关于 里可切换）。
class AppTheme {
  AppTheme._();

  static const Color primary = Color(0xFF2F6BFF);

  /// 支出 = 绿色（按产品要求）
  static const Color expenseLight = Color(0xFF1FA971);

  /// 收入 = 红色（按产品要求）
  static const Color incomeLight = Color(0xFFD64541);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(seedColor: primary, brightness: brightness);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          isDark ? const Color(0xFF101318) : const Color(0xFFF5F7FA),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: scheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? Colors.white10 : const Color(0xFFEDF0F4),
        thickness: 1,
        space: 1,
      ),
      splashFactory: InkRipple.splashFactory,
    );
  }

  /// 支出金额颜色（绿色；暗黑下提亮，保证对比度）。
  static Color expense(bool isDark) =>
      isDark ? const Color(0xFF5CD8A5) : expenseLight;

  /// 收入金额颜色（红色）。
  static Color income(bool isDark) =>
      isDark ? const Color(0xFFFF8178) : incomeLight;

  /// 分类图标底色（灰色系）。
  static Color iconBackground(bool isDark) =>
      isDark ? const Color(0x0FFFFFFF) : const Color(0xFFF0F2F5);

  /// 分类图标前景（灰色系）。
  static Color iconForeground(bool isDark) =>
      isDark ? Colors.white60 : const Color(0xFF8A94A6);
}
