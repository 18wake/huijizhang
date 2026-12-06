import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_icons.dart';
import '../../core/constants/categories.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/periodic_bill.dart';
import '../../data/repositories/periodic_bill_repository.dart';
import '../../data/services/subscription_reminder_service.dart';
import '../../state/books_controller.dart';
import '../../state/custom_categories.dart';
import '../../state/home_controller.dart';
import '../common/app_menu.dart';
import '../common/app_toast.dart';
import '../common/hero_kit.dart';
import '../common/wheel_date_picker.dart';
import '../home/home_palette.dart';

/// ★ 分期·周期（二期）：周期账单 / 分期计划管理 + 到期账单生成器。
class PeriodicBillsPage extends StatefulWidget {
  const PeriodicBillsPage({super.key});

  @override
  State<PeriodicBillsPage> createState() => _PeriodicBillsPageState();
}

class _PeriodicBillsPageState extends State<PeriodicBillsPage> {
  late final PeriodicBillRepository _repository;
  List<PeriodicBill> _plans = <PeriodicBill>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repository = context.read<PeriodicBillRepository>();
    _load();
  }

  Future<void> _load() async {
    final plans = await _repository.all();
    try {
      await SubscriptionReminderService.sync(plans, requestPermission: true);
    } catch (_) {
      if (mounted) {
        AppToast.show(context, '系统提醒暂不可用，请检查通知权限');
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _plans = plans;
      _loading = false;
    });
  }

  Future<void> _generateDue() async {
    final result = await _repository.generateDue();
    await _load();
    if (!mounted) {
      return;
    }
    final message = result.isEmpty
        ? '没有到期的计划'
        : '已生成 ${result.count} 笔账单'
            '${result.finished > 0 ? '，${result.finished} 个计划已结束' : ''}';
    AppToast.show(context, message);
    // 生成的账单会影响主页 / 月度统计
    if (mounted && result.count > 0) {
      await _refreshHome();
    }
  }

  Future<void> _refreshHome() async {
    final home = context.read<HomeController>();
    await home.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final active = _plans.where((p) => p.status == 1).length;
    final due = _plans
        .where((p) => p.status == 1 && !p.nextRunDate.isAfter(now))
        .length;
    final done = _plans.where((p) => p.status == 0).length;
    final subscriptions =
        _plans.where((p) => p.status == 1 && p.isSubscription).toList();
    final monthlySubscriptions = subscriptions.fold<double>(
      0,
      (sum, plan) => sum + _monthlyEquivalent(plan),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(''),
        backgroundColor: Colors.transparent,
        actions: <Widget>[
          IconButton(
            tooltip: '生成到期账单',
            icon: const Icon(Icons.sync),
            onPressed: _generateDue,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                children: <Widget>[
                  Text(
                    '分期 · 周期',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _overviewHero(context, active: active, due: due, done: done),
                  if (subscriptions.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 18),
                    _subscriptionOverview(
                      context,
                      subscriptions,
                      monthlySubscriptions,
                    ),
                  ],
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: '全部计划',
                    count: _plans.length,
                    actionLabel: '新建',
                    onAction: () => _showCreateMenu(context),
                  ),
                  const SizedBox(height: 10),
                  if (_plans.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Column(
                        children: <Widget>[
                          Icon(
                            Icons.event_repeat,
                            size: 48,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '还没有周期 / 分期计划',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final plan in _plans) _planCard(context, isDark, plan),
                ],
              ),
            ),
    );
  }

  double _monthlyEquivalent(PeriodicBill plan) {
    final interval = plan.intervalCount;
    switch (plan.frequency) {
      case 'daily':
        return plan.amount * 365 / (12 * interval);
      case 'weekly':
        return plan.amount * 52 / (12 * interval);
      case 'yearly':
        return plan.amount / (12 * interval);
      case 'monthly':
      default:
        return plan.amount / interval;
    }
  }

  Widget _subscriptionOverview(
    BuildContext context,
    List<PeriodicBill> subscriptions,
    double monthlyTotal,
  ) {
    final next = subscriptions
        .reduce((a, b) => a.nextRunDate.isBefore(b.nextRunDate) ? a : b);
    return HeroCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.autorenew_rounded,
                  color: Colors.white, size: 19),
              const SizedBox(width: 8),
              const Text(
                '订阅与固定支出',
                style:
                    TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text('${subscriptions.length} 项',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 15),
          Text(
            '月均约 ${Fmt.money(monthlyTotal)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '年化约 ${Fmt.money(monthlyTotal * 12)} · 最近扣款 ${Fmt.ymd(next.nextRunDate)}（${next.name}）',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// 计划概览 Hero 卡：与预算页同一套渐变设计语言。
  Widget _overviewHero(
    BuildContext context, {
    required int active,
    required int due,
    required int done,
  }) {
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                '计划概览',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white70,
                ),
              ),
              const Spacer(),
              Text(
                due > 0 ? '$due 笔待生成' : '暂无待生成',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              _heroStat('进行中', '$active'),
              _heroStat('待生成', '$due 笔'),
              _heroStat('已结束', '$done'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.62),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _planCard(BuildContext context, bool isDark, PeriodicBill plan) {
    final isExpense = plan.type == TxType.expense;
    final amountColor = isExpense
        ? AppTheme.expense(isDark)
        : plan.type == TxType.income
            ? AppTheme.income(isDark)
            : null;
    final finished = plan.status == 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: MiuixCard(
        cornerRadius: 20,
        colors: MiuixCardColors(
            color: HomePalette.surface(context),
            contentColor: Theme.of(context).colorScheme.onSurface),
        onPressed: () => _showActions(context, plan),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // 分类图标与账单流水一致：无背景、纯图标
              SizedBox(
                width: 42,
                height: 42,
                child: Center(
                  child: CategoryIcon(
                    name: CustomCategories.iconNameOfKey(plan.categoryIcon),
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            plan.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (plan.isInstallment) ...<Widget>[
                          const SizedBox(width: 6),
                          _badge(context, '分期 ${plan.periodLabel}'),
                        ],
                        if (plan.isSubscription) ...<Widget>[
                          const SizedBox(width: 6),
                          _badge(context, '订阅'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      finished
                          ? '已结束 · ${plan.categoryName}'
                          : '${freqLabel(plan.frequency, plan.intervalCount)} · '
                              '下次 ${Fmt.ymd(plan.nextRunDate)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.iconForeground(isDark),
                      ),
                    ),
                    if (plan.isSubscription) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        '${plan.paymentPlatform.isEmpty ? '未指定扣款平台' : plan.paymentPlatform} · '
                        '${plan.reminderDays == 0 ? '扣款当天提醒' : '提前 ${plan.reminderDays} 天提醒'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.iconForeground(isDark),
                        ),
                      ),
                    ],
                    if (plan.isInstallment &&
                        plan.totalPeriods != null &&
                        plan.totalPeriods! > 0) ...<Widget>[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: plan.paidPeriods / plan.totalPeriods!,
                          minHeight: 5,
                          backgroundColor: AppTheme.iconBackground(isDark),
                          valueColor:
                              const AlwaysStoppedAnimation(AppTheme.primary),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Fmt.signed(plan.type, plan.amount),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: amountColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppTheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            color: AppTheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Future<void> _showActions(BuildContext context, PeriodicBill plan) async {
    final action = await showAppActionSheet(
      context,
      title: plan.name,
      actions: <AppMenuAction>[
        AppMenuAction(
          value: 'generate',
          label: plan.isSubscription ? '确认已扣款并记账' : '立即生成本期账单',
          subtitle: plan.isSubscription ? '确认平台已扣款后记入流水' : '不等到期，马上入账一期',
          icon: Icons.add_circle_outline,
        ),
        const AppMenuAction(
          value: 'edit',
          label: '编辑计划',
          icon: Icons.edit_outlined,
        ),
        AppMenuAction(
          value: plan.status == 1 ? 'finish' : 'resume',
          label: plan.status == 1 ? '结束计划' : '恢复计划',
          icon: plan.status == 1
              ? Icons.pause_circle_outline
              : Icons.play_circle_outline,
        ),
        const AppMenuAction(
          value: 'delete',
          label: '删除计划',
          icon: Icons.delete_outline,
          danger: true,
        ),
      ],
    );
    if (action == null || !context.mounted) {
      return;
    }
    switch (action) {
      case 'generate':
        final result = await _repository.generateNext(plan.id!);
        await _load();
        await _refreshHome();
        if (context.mounted) {
          AppToast.show(
            context,
            result.count > 0
                ? (plan.isSubscription ? '已记录本期订阅扣款' : '已生成 1 笔账单')
                : '该计划已结束，无法继续生成',
          );
        }
      case 'edit':
        if (!context.mounted) {
          return;
        }
        await _showEditor(context, editing: plan);
      case 'finish':
        await _repository.setStatus(plan.id!, 0);
        await _load();
      case 'resume':
        await _repository.setStatus(plan.id!, 1);
        await _load();
      case 'delete':
        if (!context.mounted) {
          return;
        }
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text('删除「${plan.name}」？'),
            content: const Text('已生成的账单会保留，仅删除计划本身。'),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('取消'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('删除', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          await _repository.softDelete(plan.id!);
          await _load();
        }
    }
  }

  Future<void> _showCreateMenu(BuildContext context) async {
    final kind = await showAppActionSheet(
      context,
      title: '新建',
      actions: const [
        AppMenuAction(
            value: 'subscription',
            label: '订阅 / 固定支出',
            subtitle: '管理续费日期，扣款前提醒',
            icon: Icons.autorenew_rounded),
        AppMenuAction(
            value: 'periodic',
            label: '周期账单',
            subtitle: '到期自动记账，如房租、工资',
            icon: Icons.event_repeat),
        AppMenuAction(
            value: 'installment',
            label: '分期付款',
            subtitle: '按期记账，还完自动结束',
            icon: Icons.payments_outlined),
      ],
    );
    if (kind == null || !context.mounted) return;
    await _showEditor(context,
        asSubscription: kind == 'subscription',
        asInstallment: kind == 'installment');
  }

  Future<void> _showEditor(BuildContext context,
      {PeriodicBill? editing,
      bool asSubscription = false,
      bool asInstallment = false}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PlanEditor(
        editing: editing,
        initialSubscription: asSubscription,
        initialInstallment: asInstallment,
        onSaved: () async {
          await _load();
        },
      ),
    );
  }
}

/// 周期文案：每天 / 每周 / 每月 / 每 2 个月 ……
String freqLabel(String frequency, int interval) {
  switch (frequency) {
    case 'daily':
      return interval > 1 ? '每 $interval 天' : '每天';
    case 'weekly':
      return interval > 1 ? '每 $interval 周' : '每周';
    case 'yearly':
      return interval > 1 ? '每 $interval 年' : '每年';
    case 'monthly':
    default:
      return interval > 1 ? '每 $interval 个月' : '每月';
  }
}

/// 新建 / 编辑计划的表单弹窗。
class _PlanEditor extends StatefulWidget {
  const _PlanEditor({
    this.editing,
    this.initialSubscription = false,
    this.initialInstallment = false,
    required this.onSaved,
  });

  final PeriodicBill? editing;
  final bool initialSubscription;
  final bool initialInstallment;
  final Future<void> Function() onSaved;

  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _amount = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _interval = TextEditingController(text: '1');
  final TextEditingController _periods = TextEditingController(text: '6');

  int _type = TxType.expense;
  String _freq = 'monthly';
  late DateTime _start;
  late CategoryDef _category;
  bool _isInstallment = false;
  bool _isSubscription = false;
  String _paymentPlatform = '';
  int _reminderDays = 1;
  late DateTime _nextRun;

  PeriodicBill? get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    final editing = _editing;
    if (editing != null) {
      _name.text = editing.name;
      _amount.text = editing.amount.toStringAsFixed(2);
      _note.text = editing.note ?? '';
      _type = editing.type;
      _freq = editing.frequency;
      _interval.text = '${editing.intervalCount}';
      _start = editing.startDate;
      _nextRun = editing.nextRunDate;
      _isInstallment = editing.isInstallment;
      _isSubscription = editing.isSubscription;
      _paymentPlatform = editing.paymentPlatform;
      _reminderDays = editing.reminderDays;
      if (editing.totalPeriods != null) {
        _periods.text = '${editing.totalPeriods}';
      }
    } else {
      _start = DateTime.now();
      _nextRun = _start;
      _isSubscription = widget.initialSubscription;
      _isInstallment = widget.initialInstallment;
    }
    final list = AppCategories.of(_type);
    final key = editing?.categoryIcon;
    _category = list.firstWhere(
      (c) => c.key == key,
      orElse: () => list.first,
    );
  }

  @override
  void dispose() {
    for (final controller in <TextEditingController>[
      _name,
      _amount,
      _note,
      _interval,
      _periods,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _field(String label, Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label,
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          child,
        ]),
      );

  InputDecoration _decoration([String? hint]) => InputDecoration(
        hintText: hint,
        counterText: '',
        isDense: false,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  @override
  Widget build(BuildContext context) {
    final kind = _isSubscription
        ? '订阅'
        : _isInstallment
            ? '分期付款'
            : '周期账单';
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
            child: Row(children: [
              Expanded(
                  child: Text('${_editing == null ? '新建' : '编辑'}$kind',
                      style: const TextStyle(
                          fontSize: 21, fontWeight: FontWeight.w600))),
              IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close)),
            ]),
          ),
          Expanded(
              child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _field(
                      '名称',
                      TextField(
                          controller: _name,
                          maxLength: 20,
                          decoration: _decoration(
                              _isSubscription ? '例如：音乐会员、云存储' : '例如：房租、花呗分期'))),
                  _field(
                      '每期金额（元）',
                      TextField(
                          controller: _amount,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: _decoration('0.00'))),
                  if (!_isSubscription)
                    _field(
                        '收支类型',
                        DropdownButtonFormField<int>(
                          initialValue: _type == TxType.income ? 1 : 0,
                          isExpanded: true,
                          decoration: _decoration(),
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('支出')),
                            DropdownMenuItem(value: 1, child: Text('收入'))
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() {
                                _type = value;
                                _category = AppCategories.of(value).first;
                              });
                            }
                          },
                        )),
                  _field(
                      '分类',
                      DropdownButtonFormField<String>(
                        key: ValueKey(_type),
                        initialValue: _category.key,
                        isExpanded: true,
                        decoration: _decoration(),
                        items: [
                          for (final cat in AppCategories.of(_type))
                            DropdownMenuItem(
                                value: cat.key, child: Text(cat.name))
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() {
                              _category = AppCategories.of(_type)
                                  .firstWhere((cat) => cat.key == value);
                            });
                          }
                        },
                      )),
                  _field(
                      '扣款 / 记账周期',
                      DropdownButtonFormField<String>(
                        initialValue: _freq,
                        isExpanded: true,
                        decoration: _decoration(),
                        items: const [
                          DropdownMenuItem(value: 'daily', child: Text('每天')),
                          DropdownMenuItem(value: 'weekly', child: Text('每周')),
                          DropdownMenuItem(value: 'monthly', child: Text('每月')),
                          DropdownMenuItem(value: 'yearly', child: Text('每年'))
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _freq = value);
                        },
                      )),
                  _field(
                      '周期间隔',
                      TextField(
                          controller: _interval,
                          keyboardType: TextInputType.number,
                          decoration: _decoration('例如：填 2 表示每两个周期一次'))),
                  _field(
                      _isSubscription ? '下次扣款日期' : '开始日期',
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.all(16),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12))),
                        onPressed: () => showWheelDatePicker(
                            context: context,
                            initial: _isSubscription ? _nextRun : _start,
                            onPicked: (date) => setState(() {
                                  _nextRun = date;
                                  if (!_isSubscription) _start = date;
                                })),
                        child: Row(children: [
                          Expanded(
                              child: Text(Fmt.ymd(
                                  _isSubscription ? _nextRun : _start))),
                          const Icon(Icons.calendar_today_outlined, size: 18)
                        ]),
                      )),
                  if (_isSubscription) ...[
                    _field(
                        '扣款平台',
                        TextFormField(
                            initialValue: _paymentPlatform,
                            decoration: _decoration('例如：微信支付、支付宝、银行卡'),
                            onChanged: (value) =>
                                _paymentPlatform = value.trim())),
                    _field(
                        '扣款提醒',
                        DropdownButtonFormField<int>(
                          initialValue: _reminderDays,
                          isExpanded: true,
                          decoration: _decoration(),
                          items: const [
                            DropdownMenuItem(value: 0, child: Text('扣款当天')),
                            DropdownMenuItem(value: 1, child: Text('提前 1 天')),
                            DropdownMenuItem(value: 3, child: Text('提前 3 天')),
                            DropdownMenuItem(value: 7, child: Text('提前 7 天'))
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _reminderDays = value);
                            }
                          },
                        )),
                    const Padding(
                        padding: EdgeInsets.only(bottom: 18),
                        child: Text('提醒安排在所选日期上午 9 点左右。实际扣款后，可在订阅菜单中确认并记账。',
                            style: TextStyle(fontSize: 12, height: 1.5))),
                  ],
                  if (_isInstallment)
                    _field(
                        '总期数',
                        TextField(
                            controller: _periods,
                            keyboardType: TextInputType.number,
                            decoration: _decoration('例如：12'))),
                  _field(
                      '备注（选填）',
                      TextField(
                          controller: _note,
                          maxLength: 30,
                          decoration: _decoration('补充说明'))),
                ]),
          )),
          SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: FilledButton(
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: _save,
                    child: Text('保存$kind')),
              )),
        ]),
      ),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final amount = double.tryParse(_amount.text.trim()) ?? 0;
    final interval = int.tryParse(_interval.text.trim()) ?? 1;
    final periods = int.tryParse(_periods.text.trim()) ?? 0;
    if (name.isEmpty || amount <= 0 || interval < 1) {
      AppToast.show(context, '请填写名称、金额（大于 0）与合法的间隔');
      return;
    }
    if (_isInstallment && periods < 1) {
      AppToast.show(context, '分期总期数至少为 1');
      return;
    }
    final editing = _editing;
    final isSubscription =
        _isSubscription && !_isInstallment && _type == TxType.expense;
    final bill = PeriodicBill(
      id: editing?.id,
      name: name,
      amount: amount,
      type: _type,
      categoryIcon: _category.key,
      categoryName: _category.name,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      accountBookId: editing?.accountBookId ??
          context.read<BooksController>().currentBookId ??
          1,
      frequency: _freq,
      intervalCount: interval,
      startDate: _start,
      endDate: editing?.endDate,
      // 新计划从开始日开始执行；已存在的计划保持已顺延的下次日期
      nextRunDate: isSubscription ? _nextRun : editing?.nextRunDate ?? _start,
      autoPost: !isSubscription,
      isInstallment: _isInstallment,
      isSubscription: isSubscription,
      paymentPlatform: isSubscription ? _paymentPlatform : '',
      reminderDays: isSubscription ? _reminderDays : 1,
      totalPeriods: _isInstallment ? periods : null,
      paidPeriods: editing?.paidPeriods ?? 0,
      status: editing?.status ?? 1,
    );
    final repository = context.read<PeriodicBillRepository>();
    if (editing == null) {
      await repository.insert(bill);
    } else {
      await repository.update(bill);
    }
    await widget.onSaved();
    if (mounted) {
      Navigator.pop(context);
    }
  }
}
