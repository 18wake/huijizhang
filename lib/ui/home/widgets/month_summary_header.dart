import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../transaction/monthly_stats_sheet.dart';

class MonthSummaryHeader extends StatelessWidget {
  const MonthSummaryHeader({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(child: Text('本月支出', style: _label)),
          TextButton.icon(
            onPressed: () => showMonthlyStatsSheet(context),
            style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 4)),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.chevron_right, size: 17),
            label: const Text('月度统计'),
          ),
        ]),
        _Amount(Fmt.money(controller.monthExpense), size: 40),
        const Spacer(),
        const Divider(color: Colors.white30, height: 12),
        Row(children: [
          Expanded(child: _Metric('本月收入', controller.monthIncome)),
          const SizedBox(width: 12),
          Expanded(child: _Metric('本月结余', controller.monthBalance)),
        ]),
      ]),
    );
  }
}

const _label = TextStyle(color: Color(0xFFE0E8FF), fontSize: 12);

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.amount);

  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: _label),
      _Amount(Fmt.money(amount), size: 18),
    ]);
  }
}

class _Amount extends StatelessWidget {
  const _Amount(this.text, {required this.size});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text,
            style: TextStyle(
                color: Colors.white,
                fontSize: size,
                height: 1.1,
                fontWeight: FontWeight.w700,
                letterSpacing: size > 20 ? -1.3 : 0,
                fontFeatures: const [FontFeature.tabularFigures()])),
      );
}
