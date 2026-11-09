import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../common/hero_kit.dart';

/// 月度汇总头：品牌渐变 Hero 卡（本月总支出 / 总收入 + 结余）。
///
/// 设计语言与预算页一致：渐变蓝卡 + 白色大字 + 彩点标识收支；
/// 支出绿点 / 收入红点沿用产品色，数字统一白色保证对比度。
/// [compact] 供首页堆叠切换使用（更紧内边距与字号）；
/// [padding] 在弹层里可归零，由父级控制留白。
class MonthSummaryHeader extends StatelessWidget {
  const MonthSummaryHeader({
    super.key,
    required this.controller,
    this.compact = false,
    this.padding = const EdgeInsets.fromLTRB(20, 6, 20, 14),
  });

  final HomeController controller;
  final bool compact;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final balance = controller.monthBalance;
    return Padding(
      padding: padding,
      child: HeroCard(
        padding: compact
            ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
            : const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Text(
                  '本月收支',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white70,
                  ),
                ),
                const Spacer(),
                Text(
                  '${controller.monthCount} 笔',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.66),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 8 : 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _Metric(
                    dot: const Color(0xFF5CD8A5),
                    label: '本月总支出',
                    value: Fmt.money(controller.monthExpense),
                    valueSize: compact ? 20 : 24,
                  ),
                ),
                Container(
                  width: 1,
                  height: compact ? 32 : 36,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  color: Colors.white.withValues(alpha: 0.16),
                ),
                Expanded(
                  child: _Metric(
                    dot: const Color(0xFFFF8178),
                    label: '本月总收入',
                    value: Fmt.money(controller.monthIncome),
                    valueSize: compact ? 20 : 24,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                const DotLabel(
                  label: '本月结余',
                  color: Color(0xFF5CD8A5),
                  textColor: Colors.white70,
                ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    Fmt.money(balance),
                    style: TextStyle(
                      fontSize: compact ? 14 : 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Hero 卡上的收支指标：彩点标签 + 白色大字金额。
class _Metric extends StatelessWidget {
  const _Metric({
    required this.dot,
    required this.label,
    required this.value,
    this.valueSize = 24,
  });

  final Color dot;
  final String label;
  final String value;
  final double valueSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        DotLabel(label: label, color: dot, textColor: Colors.white70),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(
              fontSize: valueSize,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}
