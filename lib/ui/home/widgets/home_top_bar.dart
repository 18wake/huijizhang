import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../budget/budget_page.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../savings/savings_plans_page.dart';
import '../../search/search_page.dart';
import '../../transaction/monthly_stats_sheet.dart';
import '../home_palette.dart';

class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final month = controller.month;
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            IconButton(
              tooltip: '搜索账单',
              alignment: Alignment.centerLeft,
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.search),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const SearchPage(),
              )),
            ),
            const Spacer(),
            IconButton(
              tooltip: '日历账本',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => CalendarLedgerPage(
                  initialDate: DateUtils.isSameMonth(month, now) ? now : month,
                ),
              )),
            ),
            PopupMenuButton<String>(
              tooltip: '更多工具',
              position: PopupMenuPosition.under,
              offset: const Offset(0, 6),
              color: HomePalette.surface(context),
              surfaceTintColor: Colors.transparent,
              elevation: 8,
              constraints: const BoxConstraints(minWidth: 196, maxWidth: 240),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: HomePalette.border(context)),
              ),
              itemBuilder: (menuContext) => [
                _toolItem(menuContext, '月度统计', Icons.bar_chart_rounded),
                _toolItem(
                    menuContext, '预算管理', Icons.account_balance_wallet_outlined),
                _toolItem(menuContext, '存钱计划', Icons.savings_outlined),
              ],
              onSelected: (name) {
                if (name == '月度统计') {
                  showMonthlyStatsSheet(context);
                } else {
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => name == '预算管理'
                        ? const BudgetPage()
                        : const SavingsPlansPage(),
                  ));
                }
              },
            ),
          ]),
          const SizedBox(height: 5),
          Padding(
            padding: EdgeInsets.zero,
            child: Row(children: [
              const Expanded(
                  child: Text('账单概览',
                      style: TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w700))),
              const SizedBox(width: 6),
              Flexible(
                  child: Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        onPressed: () => showWheelMonthPicker(
                            context: context,
                            initial: month,
                            onPicked: controller.pickMonth),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.onSurface,
                          backgroundColor: HomePalette.surface(context),
                          side: BorderSide(color: HomePalette.border(context)),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                              child: Text(Fmt.monthCN(month),
                                  textAlign: TextAlign.center)),
                          const Icon(Icons.expand_more, size: 17),
                        ]),
                      ))),
            ]),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _toolItem(
      BuildContext context, String name, IconData icon) {
    return PopupMenuItem<String>(
      value: name,
      height: 56,
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: HomePalette.tint(context),
              borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 19, color: HomePalette.accent(context)),
        ),
        const SizedBox(width: 12),
        Expanded(
            child: Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600))),
        Icon(Icons.chevron_right,
            size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ]),
    );
  }
}
