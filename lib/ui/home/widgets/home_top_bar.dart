import 'package:flutter/material.dart';
import 'package:fluid_glass/fluid_glass.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../budget/budget_page.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../savings/savings_plans_page.dart';
import '../../search/search_page.dart';
import '../../settings/screenshot_ai_record_page.dart';
import '../../transaction/monthly_stats_sheet.dart';
import '../home_palette.dart';

class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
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
            IconButton(
              tooltip: '截图 AI 记账',
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                      builder: (_) => const ScreenshotAiRecordPage()),
                );
                if (saved == true && context.mounted) {
                  await controller.refresh();
                }
              },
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
          Row(children: [
            const Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text('账单概览',
                    style:
                        TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: LiquidButton(
                  tooltip: '切换月份',
                  // 此按钮位于底栏的采样层内，使用标题区底色以免自身参与采样。
                  backdrop: ColorBackdrop(HomePalette.background(context)),
                  surfaceColor:
                      HomePalette.tint(context).withValues(alpha: .52),
                  isInteractive: !MediaQuery.disableAnimationsOf(context),
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  onPressed: () => showWheelMonthPicker(
                    context: context,
                    initial: month,
                    onPicked: controller.pickMonth,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(Fmt.monthCN(month),
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14)))),
                    const SizedBox(width: 4),
                    Icon(Icons.keyboard_arrow_down_rounded,
                        size: 18, color: HomePalette.accent(context)),
                  ]),
                ),
              ),
            ),
          ]),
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
