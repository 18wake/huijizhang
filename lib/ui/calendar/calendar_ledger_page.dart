import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:intl/intl.dart';
import 'package:lunar/lunar.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../core/constants/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/transaction.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../state/custom_categories.dart';
import '../../state/home_controller.dart';
import '../common/app_menu.dart';
import '../common/hero_kit.dart';
import '../common/wheel_date_picker.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../transaction/transaction_detail_sheet.dart';

/// 日历账本页（主页右上角日历图标进入）。
///
/// 结构：AppBar（返回 / `2026.08 ▾` 月份选择 / 更多菜单）
///      + 白色圆角日历卡片（自定义星期栏、农历/节气、当日结余联动、选中浅蓝高亮）
///      + 底部统计面板（收&支 / 结余 / 收入 / 支出 分段 Tab + 月度数据）
///      + 双悬浮按钮（蓝色「+」记账、白色「今」回到今天）。
///
/// 数据完全来自主 App 的本地账单库（TransactionRepository），
/// 记一笔复用快速记账弹窗，删除走软删除，操作后主页同步刷新。
class CalendarLedgerPage extends StatefulWidget {
  const CalendarLedgerPage({super.key});

  @override
  State<CalendarLedgerPage> createState() => _CalendarLedgerPageState();
}

class _CalendarLedgerPageState extends State<CalendarLedgerPage> {
  static const List<String> _tabs = <String>['收&支', '收入', '支出'];

  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay = DateTime.now();

  /// 当月账单（来自本地库）
  List<Transaction> _records = <Transaction>[];

  /// 当日结余：`yyyy-MM-dd` -> 收入 - 支出
  final Map<String, double> _dayBalance = <String, double>{};

  double _monthIncome = 0;
  double _monthExpense = 0;
  int _tabIndex = 0;

  /// 程序化跳月时递增，强制 TableCalendar 重建到目标月
  int _calendarKey = 0;

  /// 主页数据源：任何账单变化（记一笔/编辑/删除）都会同步刷新本页
  HomeController? _home;

  @override
  void initState() {
    super.initState();
    final home = context.read<HomeController>();
    _home = home;
    home.addListener(_onDataChanged);
    _loadMonth(DateTime.now());
  }

  @override
  void dispose() {
    _home?.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    _loadMonth(_focusedDay);
  }

  /// 拉取某月账单并重算：每日结余 + 月收入/支出/结余
  Future<void> _loadMonth(DateTime month) async {
    final repo = context.read<TransactionRepository>();
    final rows = await repo.byMonth(month);
    if (!mounted) {
      return;
    }
    var income = 0.0;
    var expense = 0.0;
    final balance = <String, double>{};
    for (final tx in rows) {
      if (tx.isIncome) {
        income += tx.amount;
      } else if (tx.isExpense) {
        expense += tx.amount;
      }
      final net = tx.isIncome
          ? tx.amount
          : (tx.isExpense ? -tx.amount : 0.0);
      if (tx.isIncome || tx.isExpense) {
        final key = Fmt.ymd(tx.billTime);
        balance[key] = (balance[key] ?? 0) + net;
      }
    }
    setState(() {
      _records = rows;
      _dayBalance
        ..clear()
        ..addAll(balance);
      _monthIncome = income;
      _monthExpense = expense;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF101318) : const Color(0xFFF5F6F8),
      appBar: _buildAppBar(context, isDark),
      body: Stack(
        children: <Widget>[
          SafeArea(
            child: Column(
              children: <Widget>[
                _monthHeroCard(isDark),
                const SizedBox(height: 12),
                _calendarCard(isDark),
                const SizedBox(height: 12),
                Expanded(child: _statsCard(isDark)),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 28),
              child: _buildAddButton(),
            ),
          ),
          Positioned(right: 20, bottom: 36, child: _buildTodayButton(isDark)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ AppBar
  PreferredSizeWidget _buildAppBar(BuildContext context, bool isDark) {
    return AppBar(
      backgroundColor:
          isDark ? const Color(0xFF101318) : const Color(0xFFF5F6F8),
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new,
            size: 18,
            color: isDark ? Colors.white : const Color(0xFF3A4353)),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _pickMonth,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              DateFormat('yyyy.MM').format(_focusedDay),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF1F2733),
              ),
            ),
            Icon(Icons.arrow_drop_down,
                color: isDark ? Colors.white54 : const Color(0xFF5B6472)),
          ],
        ),
      ),
      centerTitle: true,
      actions: <Widget>[
        IconButton(
          icon: Icon(Icons.more_horiz,
              color: isDark ? Colors.white54 : const Color(0xFF5B6472)),
          onPressed: () async {
            final action = await showAppActionSheet(
              context,
              actions: const <AppMenuAction>[
                AppMenuAction(
                  value: 'today',
                  label: '回到今日',
                  icon: Icons.today_outlined,
                ),
                AppMenuAction(
                  value: 'detail',
                  label: '当月账单明细',
                  icon: Icons.receipt_long_outlined,
                ),
              ],
            );
            if (action != null) {
              _onMenuSelected(action);
            }
          },
        ),
      ],
    );
  }

  // ------------------------------------------------------------- 日历卡片
  /// 月度概览 Hero 卡：与预算页同一套渐变设计语言。
  Widget _monthHeroCard(bool isDark) {
    final net = _monthIncome - _monthExpense;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: HeroCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    DateFormat('yyyy年M月').format(_focusedDay),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: _pickMonth,
                  child: Text(
                    '切换月份',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              '结余 ${net < 0 ? '-' : ''}¥${net.abs().toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                DotLabel(
                  label: '收入 ¥${_monthIncome.toStringAsFixed(2)}',
                  color: const Color(0xFFFFD5D3),
                ),
                const SizedBox(width: 14),
                DotLabel(
                  label: '支出 ¥${_monthExpense.toStringAsFixed(2)}',
                  color: const Color(0xFFC8F7E4),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _calendarCard(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: MiuixCard(
        cornerRadius: 16,
        insideMargin: const EdgeInsets.fromLTRB(6, 10, 6, 8),
        child: Column(
        children: <Widget>[
          _weekBar(isDark),
          TableCalendar(
            key: ValueKey<int>(_calendarKey),
            firstDay: DateTime(2020, 1, 1),
            lastDay: DateTime(2035, 12, 31),
            focusedDay: _focusedDay,
            calendarFormat: CalendarFormat.month,
            startingDayOfWeek: StartingDayOfWeek.monday,
            headerVisible: false,
            daysOfWeekVisible: false,
            rowHeight: 62,
            availableCalendarFormats: const <CalendarFormat, String>{
              CalendarFormat.month: '月',
            },
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
              _loadMonth(focusedDay);
            },
            calendarStyle: CalendarStyle(
              outsideDaysVisible: false,
              cellAlignment: Alignment.center,
              defaultTextStyle: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white : const Color(0xFF3A4353),
              ),
              weekendTextStyle: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white : const Color(0xFF3A4353),
              ),
              selectedDecoration: const BoxDecoration(),
              todayDecoration: const BoxDecoration(),
            ),
            calendarBuilders: CalendarBuilders(
              defaultBuilder: (context, day, focusedDay) =>
                  _dayCell(day, selected: false, today: false, isDark: isDark),
              todayBuilder: (context, day, focusedDay) =>
                  _dayCell(day, selected: false, today: true, isDark: isDark),
              selectedBuilder: (context, day, focusedDay) => _dayCell(
                day,
                selected: true,
                today: isSameDay(day, DateTime.now()),
                isDark: isDark,
              ),
              outsideBuilder: (context, day, focusedDay) =>
                  const SizedBox.shrink(),
            ),
          ),
        ],
      ),
      ),
    );
  }

  /// 自定义星期栏：一 二 三 四 五 六 日
  Widget _weekBar(bool isDark) {
    const List<String> labels = <String>['一', '二', '三', '四', '五', '六', '日'];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: <Widget>[
          for (final label in labels)
            Expanded(
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: (label == '六' || label == '日')
                        ? (isDark ? Colors.white24 : const Color(0xFFB0B8C4))
                        : (isDark ? Colors.white54 : const Color(0xFF98A2B3)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 日历单元格：公历日期 + 农历/节气 + 当日结余（有账单时）。
  Widget _dayCell(
    DateTime day, {
    required bool selected,
    required bool today,
    required bool isDark,
  }) {
    final double? net = _dayBalance[Fmt.ymd(day)];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      // 固定尺寸：所有日期的高亮背景完全一致（避免按内容宽度缩成椭圆）
      width: double.infinity,
      height: 56,
      decoration: BoxDecoration(
        // 选中日期：浅蓝色背景高亮
        color: selected
            ? (isDark ? const Color(0xFF24425E) : const Color(0xFFD6E7FF))
            : (today
                ? (isDark ? const Color(0xFF1E2A38) : const Color(0xFFEFF5FF))
                : null),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Text(
            '${day.day}',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight:
                  (selected || today) ? FontWeight.w700 : FontWeight.w500,
              color: selected
                  ? (isDark ? Colors.white : const Color(0xFF2F6BFF))
                  : (isDark ? Colors.white : const Color(0xFF3A4353)),
            ),
          ),
          const SizedBox(height: 1),
          Text(
            _lunarText(day),
            style: TextStyle(
              fontSize: 9,
              color: isDark ? Colors.white38 : const Color(0xFFB0B8C4),
            ),
          ),
          if (net != null) ...<Widget>[
            const SizedBox(height: 1),
            Text(
              net > 0
                  ? '+${net.toStringAsFixed(2)}'
                  : (net < 0 ? '-${net.abs().toStringAsFixed(2)}' : '0.00'),
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w600,
                color: net > 0
                    ? const Color(0xFFD64541) // 正数 / 收入方向：红色
                    : (net < 0
                        ? const Color(0xFF1FA971) // 负数 / 支出方向：绿色
                        : (isDark ? Colors.white38 : const Color(0xFF98A2B3))),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 公历 → 农历（或节气）文本，如「初四」「立秋」。
  String _lunarText(DateTime day) {
    try {
      final Lunar lunar = Lunar.fromDate(day);
      final String jieQi = lunar.getJieQi();
      if (jieQi.isNotEmpty) {
        return jieQi;
      }
      return lunar.getDayInChinese();
    } catch (_) {
      return '';
    }
  }

  // --------------------------------------------------------- 底部统计面板
  Widget _statsCard(bool isDark) {
    final DateTime? selected = _selectedDay;
    final double dayNet =
        selected == null ? 0 : (_dayBalance[Fmt.ymd(selected)] ?? 0);
    final List<Transaction> dayRecords = _dayRecords;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: MiuixCard(
        cornerRadius: 16,
        insideMargin: const EdgeInsets.fromLTRB(12, 14, 12, 0),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // 分段式 Tab：收&支 / 收入 / 支出（过滤下方当日账单）
          AnimatedSegmentedControl(
            labels: _tabs,
            index: _tabIndex,
            onChanged: (i) => setState(() => _tabIndex = i),
          ),
          const SizedBox(height: 12),
          // 月度数据：仅「收&支」Tab 显示整行小字
          if (_tabIndex == 0) ...<Widget>[
            Text(
              '月收入:${_monthIncome.toStringAsFixed(2)}, '
              '月支出:${_monthExpense.toStringAsFixed(2)}, '
              '月结余:${(_monthIncome - _monthExpense).toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : const Color(0xFF5B6472),
              ),
            ),
            const SizedBox(height: 10),
            Divider(
              height: 1,
              color: isDark ? Colors.white10 : const Color(0xFFEDF0F4),
            ),
          ],
          // 日期（日总结余写在日期底下，且仅「收&支」Tab 显示）
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  selected == null
                      ? '当日账单'
                      : '${selected.month}月${selected.day}日 当日账单',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : const Color(0xFF3A4353),
                  ),
                ),
                if (_tabIndex == 0) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    '日总结余 ${dayNet > 0 ? '+' : (dayNet < 0 ? '-' : '')}'
                    '${dayNet.abs().toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: dayNet > 0
                          ? const Color(0xFFD64541) // 正数 / 收入方向：红色
                          : (dayNet < 0
                              ? const Color(0xFF1FA971) // 负数 / 支出方向：绿色
                              : (isDark
                                  ? Colors.white38
                                  : const Color(0xFF98A2B3))),
                    ),
                  ),
                ],
              ],
            ),
          ),
          // 当日账单列表（按当前 Tab 过滤）
          Expanded(
            child: dayRecords.isEmpty
                ? Center(
                    child: Text(
                      _emptyDayText,
                      style: TextStyle(
                        fontSize: 13,
                        color:
                            isDark ? Colors.white38 : const Color(0xFF98A2B3),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 120),
                    itemCount: dayRecords.length,
                    separatorBuilder: (context, index) => Divider(
                      height: 1,
                      indent: 50,
                      color:
                          isDark ? Colors.white10 : const Color(0xFFEDF0F4),
                    ),
                    itemBuilder: (context, index) =>
                        _recordTile(dayRecords[index], isDark),
                  ),
          ),
        ],
      ),
      ),
    );
  }

  /// 当日账单（按当前 Tab 过滤：收&支=全部 / 结余=计入收支的 / 收入 / 支出）
  List<Transaction> get _dayRecords {
    final DateTime? selected = _selectedDay;
    if (selected == null) {
      return const <Transaction>[];
    }
    final String key = Fmt.ymd(selected);
    Iterable<Transaction> items =
        _records.where((tx) => Fmt.ymd(tx.billTime) == key);
    switch (_tabIndex) {
      case 1:
        items = items.where((tx) => tx.isIncome);
        break;
      case 2:
        items = items.where((tx) => tx.isExpense);
        break;
    }
    return items.toList();
  }

  String get _emptyDayText {
    switch (_tabIndex) {
      case 1:
        return '当日无收入记录';
      case 2:
        return '当日无支出记录';
      default:
        return '当日暂无账单，点击下方「+」记一笔';
    }
  }

  Widget _recordTile(Transaction tx, bool isDark) {
    return InkWell(
      onTap: () => _openDetail(tx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: CategoryIcon(
                  name: CustomCategories.iconNameOfKey(tx.categoryIcon),
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    tx.categoryName,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color:
                          isDark ? Colors.white : const Color(0xFF1F2733),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tx.note?.isNotEmpty == true
                        ? '${tx.note} · ${Fmt.hm(tx.billTime)}'
                        : Fmt.hm(tx.billTime),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark
                          ? Colors.white38
                          : const Color(0xFF98A2B3),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              Fmt.signed(tx.type, tx.amount),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: tx.isIncome
                    ? AppTheme.income(isDark)
                    : (tx.isExpense
                        ? AppTheme.expense(isDark)
                        : (isDark
                            ? Colors.white
                            : const Color(0xFF1F2733))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 点击当日账单 → 详情弹窗（编辑 / 删除 / 报销打标），返回后自动刷新
  Future<void> _openDetail(Transaction tx) async {
    await showTransactionDetailSheet(context, tx);
    if (mounted) {
      await _loadMonth(_focusedDay);
    }
  }

  // ------------------------------------------------------------- 悬浮按钮
  Widget _buildAddButton() {
    return GestureDetector(
      onTap: _addRecord,
      child: Container(
        width: 62,
        height: 62,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[Color(0xFF4C8DFF), Color(0xFF2F6BFF)],
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Color(0x592F6BFF),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(Icons.add, color: Colors.white, size: 32),
      ),
    );
  }

  Widget _buildTodayButton(bool isDark) {
    return GestureDetector(
      onTap: _goToday,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1A1F27) : Colors.white,
          shape: BoxShape.circle,
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Text(
          '今',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF2F6BFF),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- 交互行为

  /// 标题「2026.08 ▾」→ 年/月/日 滚轮选择（关闭后标题仍显示年月）
  Future<void> _pickMonth() async {
    await showWheelDatePicker(
      context: context,
      initial: _selectedDay ?? _focusedDay,
      onPicked: (date) {
        // 选中具体某天：日历跳到该月并高亮该日
        setState(() {
          _focusedDay = date;
          _selectedDay = date;
          _calendarKey++;
        });
        _loadMonth(date);
      },
    );
  }

  /// 蓝色「+」→ 复用快速记账弹窗（数字键盘 + 分类网格），保存后刷新
  Future<void> _addRecord() async {
    await showQuickEntrySheet(context);
    if (!mounted) {
      return;
    }
    await _loadMonth(_focusedDay);
  }

  /// 白色「今」→ 跳转回今天
  void _goToday() {
    final DateTime now = DateTime.now();
    setState(() {
      _focusedDay = now;
      _selectedDay = now;
      _calendarKey++;
    });
    _loadMonth(now);
  }

  void _onMenuSelected(String value) {
    if (value == 'today') {
      _goToday();
    } else if (value == 'detail') {
      _showMonthDetail();
    }
  }

  /// 当月账单明细（可删除，软删除 + 主页同步刷新）
  void _showMonthDetail() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final List<Transaction> records = List<Transaction>.from(_records);
          return Container(
            height: 430,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    '当月账单明细',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(
                  child: records.isEmpty
                      ? const Center(
                          child: Text(
                            '本月暂无账单',
                            style: TextStyle(color: Color(0xFF98A2B3)),
                          ),
                        )
                      : ListView.separated(
                          itemCount: records.length,
                          separatorBuilder: (context, index) =>
                              const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final Transaction tx = records[index];
                            return ListTile(
                              leading: SizedBox(
                                width: 38,
                                height: 38,
                                child: Center(
                                  child: CategoryIcon(
                                    name: CustomCategories.iconNameOfKey(tx.categoryIcon),
                                    size: 22,
                                  ),
                                ),
                              ),
                              title: Text(tx.categoryName),
                              subtitle: Text(Fmt.ymdhm(tx.billTime)),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    Fmt.signed(tx.type, tx.amount),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: tx.isIncome
                                          ? AppTheme.income(false)
                                          : AppTheme.expense(false),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Color(0xFFB0B8C4),
                                    ),
                                    onPressed: () => _deleteTransaction(
                                      tx,
                                      () => setSheetState(
                                        () => records.remove(tx),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _deleteTransaction(
    Transaction tx,
    VoidCallback onRemoved,
  ) async {
    final int? id = tx.id;
    if (id == null) {
      return;
    }
    final repo = context.read<TransactionRepository>();
    await repo.softDelete(id);
    if (!mounted) {
      return;
    }
    onRemoved();
    await _loadMonth(_focusedDay);
    if (mounted) {
      // 主页列表同步刷新
      context.read<HomeController>().refresh();
    }
  }
}
