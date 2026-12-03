import 'package:flutter/material.dart';

import 'package:provider/provider.dart';
import '../../../state/books_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../budget/budget_page.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../savings/savings_plans_page.dart';
import '../../transaction/monthly_stats_sheet.dart';

class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, required this.controller});
  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final book = context.watch<BooksController>().currentBookName;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 10, 12),
      child: Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.book_outlined, size: 15, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Flexible(
                child: Text(book,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: scheme.onSurfaceVariant))),
          ]),
          InkWell(
              onTap: () => showWheelMonthPicker(
                  context: context,
                  initial: controller.month,
                  onPicked: controller.pickMonth),
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                        child: Text(Fmt.monthCN(controller.month),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 25,
                                letterSpacing: -1))),
                    const SizedBox(width: 4),
                    const Icon(Icons.expand_more, size: 20),
                  ]))),
        ])),
        IconButton(
            tooltip: '日历账本',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const CalendarLedgerPage()))),
        PopupMenuButton<String>(
            tooltip: '更多工具',
            icon: const Icon(Icons.more_horiz),
            itemBuilder: (_) => [
                  for (final name in ['月度统计', '预算管理', '存钱计划'])
                    PopupMenuItem(value: name, child: Text(name))
                ],
            onSelected: (name) {
              if (name == '月度统计') {
                showMonthlyStatsSheet(context);
                return;
              }
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => name == '预算管理'
                          ? const BudgetPage()
                          : const SavingsPlansPage()));
            }),
      ]),
    );
  }
}
