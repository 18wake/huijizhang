import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/services/hitokoto_service.dart';
import '../../../state/home_controller.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../../common/wheel_date_picker.dart';
import '../../transaction/monthly_stats_sheet.dart';

/// 主页顶部栏：汉堡菜单 | 月份选择器/一言 | 日历 | 统计。
///
/// 月份位置默认显示月份选择；打开应用 5 秒后切换为「一言」语句（与侧边栏同一句），
/// 点一下恢复月份显示与选择，5 秒无操作又恢复语句。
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
          Expanded(child: Center(child: _MonthOrQuote(controller: controller))),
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
            icon: CategoryIcon(name: AppIcons.action['stats']!, size: 22),
            tooltip: '月度统计',
            onPressed: () => showMonthlyStatsSheet(context),
          ),
        ],
      ),
    );
  }
}

/// 月份选择器 ↔ 一言 交替显示区。
class _MonthOrQuote extends StatefulWidget {
  const _MonthOrQuote({required this.controller});

  final HomeController controller;

  @override
  State<_MonthOrQuote> createState() => _MonthOrQuoteState();
}

class _MonthOrQuoteState extends State<_MonthOrQuote> {
  static const Duration _idle = Duration(seconds: 5);
  Timer? _timer;
  bool _showQuote = false;

  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _armTimer() {
    _timer?.cancel();
    _timer = Timer(_idle, () {
      if (mounted) {
        setState(() => _showQuote = true);
      }
    });
  }

  void _onTap() {
    // 一言状态下点一下：恢复月份显示并直接进入选择。
    if (_showQuote) {
      setState(() => _showQuote = false);
    }
    showWheelDatePicker(
      context: context,
      initial: widget.controller.month,
      onPicked: widget.controller.pickMonth,
    );
    _armTimer();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Widget body;
    if (_showQuote) {
      final quote = context.watch<HitokotoService>();
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Text(
          quote.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontStyle: FontStyle.italic,
            height: 1.3,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    } else {
      body = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            Fmt.month(widget.controller.month),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          Icon(Icons.arrow_drop_down, color: scheme.onSurfaceVariant),
        ],
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        child: body,
      ),
    );
  }
}
