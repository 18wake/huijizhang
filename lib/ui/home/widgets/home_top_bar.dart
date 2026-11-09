import 'package:flutter/material.dart';

import '../../../core/constants/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../budget/budget_page.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../savings/savings_plans_page.dart';
import '../../transaction/monthly_stats_sheet.dart';

/// 主页顶部栏：预算 | 统计 | 月份选择器（居中） | 日历 | 存钱计划。
///
/// 月份位置固定显示当前月份，点击弹出年/月滚轮选择器（一言已移除）。
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: <Widget>[
          // 预算 + 统计在左上角（离边框留一点呼吸感）；月份选择器居中；日历 + 存钱计划在右上角。
          const SizedBox(width: 10),
          IconButton(
            icon: CategoryIcon(name: AppIcons.action['budget']!, size: 22),
            tooltip: '预算管理',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const BudgetPage()),
            ),
          ),
          IconButton(
            icon: CategoryIcon(name: AppIcons.action['stats']!, size: 22),
            tooltip: '月度统计',
            onPressed: () => showMonthlyStatsSheet(context),
          ),
          Expanded(child: Center(child: _MonthButton(controller: controller))),
          IconButton(
            icon: CategoryIcon(name: AppIcons.action['calendar']!, size: 22),
            tooltip: '日历账本',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CalendarLedgerPage(),
              ),
            ),
          ),
          IconButton(
            icon: const CategoryIcon(name: 'pig-face', size: 22),
            tooltip: '存钱计划',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SavingsPlansPage(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 月份按钮：显示当前月份，点按打开年/月滚轮选择器。
class _MonthButton extends StatelessWidget {
  const _MonthButton({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showWheelMonthPicker(
        context: context,
        initial: controller.month,
        onPicked: controller.pickMonth,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              Fmt.month(controller.month),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
