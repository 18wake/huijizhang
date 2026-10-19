import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

/// 明暗两套主题（设置·关于 里可切换）。
/// 0.6.0 起配色/圆角/表面层级对齐 miuix（HyperOS 风格）。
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
    final m = isDark ? MiuixThemeData.dark() : MiuixThemeData.light();
    final c = m.colors;
    final scheme =
        ColorScheme.fromSeed(seedColor: primary, brightness: brightness)
            .copyWith(
      surface: c.surfaceContainer,
      surfaceContainerHighest: c.surfaceContainerHigh,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        foregroundColor: c.onBackground,
        titleTextStyle: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: c.onBackground,
        ),
      ),
      cardTheme: CardThemeData(
        color: c.surfaceContainer,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? c.surfaceContainerHigh : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? c.surfaceContainerHigh : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: c.dividerLine,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        iconColor: c.onSurfaceVariantActions,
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
