import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';

/// 月度汇总头：当月【总支出】【总收入】大字金额，极简风格。
class MonthSummaryHeader extends StatelessWidget {
  const MonthSummaryHeader({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
      child: MiuixCard(
        cornerRadius: 18,
        insideMargin: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: <Widget>[
          Expanded(
            child: _SummaryItem(
              label: '本月总支出',
              value: Fmt.money(controller.monthExpense),
              color: AppTheme.expense(isDark),
            ),
          ),
          Container(
            width: 1,
            height: 34,
            margin: const EdgeInsets.symmetric(horizontal: 18),
            color: isDark ? Colors.white12 : const Color(0xFFE6EAF0),
          ),
          Expanded(
            child: _SummaryItem(
              label: '本月总收入',
              value: Fmt.money(controller.monthIncome),
              color: AppTheme.income(isDark),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: 26,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
