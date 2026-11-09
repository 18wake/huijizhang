import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';

/// 日期分组标题：左侧 `今天 / 昨天 / 10月14日`，右侧当日支出 / 收入小计。
class DayGroupHeader extends StatelessWidget {
  const DayGroupHeader({super.key, required this.section});

  final DaySection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor = isDark ? Colors.white70 : const Color(0xFF5B6472);
    final subColor = isDark ? Colors.white54 : const Color(0xFF98A2B3);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
      child: Row(
        children: <Widget>[
          // 日期（纯文字，无底色）
          Text(
            section.label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: labelColor,
            ),
          ),
          const Spacer(),
          if (section.expense > 0)
            Text(
              '支 ${Fmt.money(section.expense)}',
              style: TextStyle(fontSize: 12, color: subColor),
            ),
          if (section.expense > 0 && section.income > 0)
            const SizedBox(width: 10),
          if (section.income > 0)
            Text(
              '收 ${Fmt.money(section.income)}',
              style: TextStyle(fontSize: 12, color: subColor),
            ),
          if (section.expense == 0 && section.income == 0)
            Text(
              '无收支',
              style: TextStyle(fontSize: 12, color: subColor),
            ),
        ],
      ),
    );
  }
}

/// 列表分割线颜色（明 / 暗）。
const Color kDividerColorLight = Color(0xFFEDF0F4);
const Color kDividerColorDark = Color(0x0FFFFFFF);

/// 卡片底色（明暗适配）。
Color cardColorOf(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? const Color(0xFF1A1F27) : Colors.white;
}

/// 分割线颜色。
Color dividerColorOf(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? kDividerColorDark : kDividerColorLight;
}

/// 分类图标底色（灰色系）。
Color iconBackgroundOf(BuildContext context) =>
    AppTheme.iconBackground(Theme.of(context).brightness == Brightness.dark);
