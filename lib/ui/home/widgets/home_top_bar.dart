import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../transaction/monthly_stats_sheet.dart';

/// 主页顶部栏：汉堡菜单 | 月份选择器（带下拉箭头）| 日历 | 统计 | 扫码。
class HomeTopBar extends StatelessWidget {
  const HomeTopBar({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: <Widget>[
          IconButton(
            icon: const Icon(Icons.menu),
            tooltip: '菜单',
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
          Expanded(child: Center(child: _MonthButton(controller: controller))),
          IconButton(
            icon: const Icon(Icons.calendar_month_outlined),
            tooltip: '日历账本',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const CalendarLedgerPage(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.pie_chart_outline_rounded),
            tooltip: '月度统计',
            onPressed: () => showMonthlyStatsSheet(context),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: '扫码记账',
            onPressed: () => _showScanTip(context),
          ),
        ],
      ),
    );
  }

  /// 相机/扫码入口：本地 OCR 小票识别（二期），识别过程不上传任何数据。
  void _showScanTip(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('扫码记账：小票 OCR 识别功能规划中，识别将在本机完成、不上传账单数据'),
      ),
    );
  }
}

/// 月份选择器入口（如 `2026-10` + 下拉箭头），点击弹出滚轮日期选择器。
class _MonthButton extends StatelessWidget {
  const _MonthButton({required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showWheelDatePicker(
        context: context,
        initial: controller.month,
        onPicked: controller.pickMonth,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
