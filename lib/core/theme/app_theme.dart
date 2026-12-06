import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

/// 明暗两套主题（设置·关于 里可切换）。
/// 0.6.0 起配色/圆角/表面层级对齐 miuix（HyperOS 风格）。
class AppTheme {
  AppTheme._();

  static const Color primary = Color(0xFF2150DD);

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
      surface: isDark ? const Color(0xFF141B28) : Colors.white,
      surfaceContainerHighest: c.surfaceContainerHigh,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          isDark ? const Color(0xFF0D1119) : const Color(0xFFF6F8FC),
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
        color: isDark ? const Color(0xFF141B28) : Colors.white,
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
          borderRadius: BorderRadius.circular(24),
        ),
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: c.onBackground,
        ),
        contentTextStyle: TextStyle(
          fontSize: 14,
          height: 1.5,
          color: c.onBackground,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF4F6F9),
        // 标签永不浮动：浮动会骑在框线上造成「字压框」重叠观感；
        // 字段名一律走 hintText（框内居中占位），label/hint 不再并存。
        floatingLabelBehavior: FloatingLabelBehavior.never,
        hintStyle: const TextStyle(fontSize: 14, color: Color(0xFF98A2B3)),
        labelStyle: const TextStyle(fontSize: 14, color: Color(0xFF98A2B3)),
        floatingLabelStyle: const TextStyle(fontSize: 13, color: primary),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide.none),
        enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
            borderSide: BorderSide.none),
        focusedBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        prefixIconColor: const Color(0xFF98A2B3),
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
