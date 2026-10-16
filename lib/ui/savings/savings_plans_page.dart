import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/savings_plan.dart';
import '../../data/repositories/savings_plan_repository.dart';
import '../../state/books_controller.dart';
import '../common/wheel_date_picker.dart';
import '../home/widgets/day_group_header.dart';

/// ★ 存钱计划（二期）：目标进度 + 存钱入账 + 计划管理。
class SavingsPlansPage extends StatefulWidget {
  const SavingsPlansPage({super.key});

  @override
  State<SavingsPlansPage> createState() => _SavingsPlansPageState();
}

class _SavingsPlansPageState extends State<SavingsPlansPage> {
  late final SavingsPlanRepository _repository;
  List<SavingsPlan> _plans = <SavingsPlan>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repository = context.read<SavingsPlanRepository>();
    _load();
  }

  Future<void> _load() async {
    final plans = await _repository.all();
    if (!mounted) {
      return;
    }
    setState(() {
      _plans = plans;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final active = _plans.where((p) => p.status == 1).length;
    final savedSum = _plans.fold<double>(0, (sum, p) => sum + p.savedAmount);
    final targetSum = _plans.fold<double>(0, (sum, p) => sum + p.targetAmount);

    return Scaffold(
      appBar: AppBar(title: const Text('存钱计划')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('新建计划'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      _stat(isDark, '进行中', '$active'),
                      _stat(isDark, '已存', Fmt.money(savedSum)),
                      _stat(isDark, '目标', Fmt.money(targetSum)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_plans.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 60),
                      child: Column(
                        children: <Widget>[
                          Icon(
                            Icons.savings_outlined,
                            size: 48,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '还没有存钱计划',
                            style: TextStyle(color: Colors.grey),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '定个小目标，比如「换手机」「旅行基金」',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade500,
                            ),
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

  Widget _stat(bool isDark, String label, String value) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: cardColorOf(context),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: <Widget>[
              FittedBox(
                child: Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.iconForeground(isDark),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _planCard(BuildContext context, bool isDark, SavingsPlan plan) {
    final progress = plan.progress.clamp(0.0, 1.0);
    final statusLabel = switch (plan.status) {
      2 => '已达成',
      0 => '已终止',
      _ => '进行中',
    };
    final statusColor = switch (plan.status) {
      2 => AppTheme.income(isDark),
      0 => Colors.grey,
      _ => AppTheme.primary,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColorOf(context),
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showActions(context, plan),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: iconBackgroundOf(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.savings_outlined,
                      size: 22,
                      color: AppTheme.iconForeground(isDark),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          plan.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          plan.planType == 'fixed' && plan.monthlyAmount != null
                              ? '每月建议存 ${Fmt.money(plan.monthlyAmount!)}'
                              : '灵活存钱 · 随时存一笔',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.iconForeground(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _badge(context, statusLabel, statusColor),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppTheme.iconBackground(isDark),
                  valueColor: AlwaysStoppedAnimation(statusColor),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '${Fmt.money(plan.savedAmount)} / ${Fmt.money(plan.targetAmount)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    plan.isAchieved
                        ? '目标达成 🎉'
                        : '还差 ${Fmt.money(plan.remaining)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.iconForeground(isDark),
                    ),
                  ),
                ],
              ),
              if (plan.deadline != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  '${Fmt.month(plan.deadline!)} 截止',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.iconForeground(isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11,
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Future<void> _showActions(BuildContext context, SavingsPlan plan) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('存一笔'),
              subtitle: const Text('记录一次存钱，进度自动累计'),
              onTap: () => Navigator.pop(sheetContext, 'deposit'),
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑计划'),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: Icon(
                plan.status == 1
                    ? Icons.stop_circle_outlined
                    : Icons.play_circle_outline,
              ),
              title: Text(plan.status == 1 ? '终止计划' : '恢复计划'),
              onTap: () => Navigator.pop(
                sheetContext,
                plan.status == 1 ? 'stop' : 'resume',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('删除计划', style: TextStyle(color: Colors.red)),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) {
      return;
    }
    switch (action) {
      case 'deposit':
        if (!context.mounted) {
          return;
        }
        await _showDeposit(context, plan);
      case 'edit':
        if (!context.mounted) {
          return;
        }
        await _showEditor(context, editing: plan);
      case 'stop':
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
            content: const Text('删除后计划与进度不可恢复。'),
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

  Future<void> _showDeposit(BuildContext context, SavingsPlan plan) async {
    final controller = TextEditingController();
    final amountText = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('存一笔到「${plan.name}」'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: '¥ ', hintText: '金额'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('存入'),
          ),
        ],
      ),
    );
    final amount = double.tryParse(amountText?.trim() ?? '') ?? 0;
    controller.dispose();
    if (amount <= 0 || !context.mounted) {
      return;
    }
    final updated = await _repository.deposit(plan.id!, amount);
    await _load();
    if (context.mounted) {
      final message = updated == null
          ? '存入失败'
          : updated.isAchieved
              ? '恭喜！「${plan.name}」目标达成 🎉'
              : '已存入 ${Fmt.money(amount)}，还差 ${Fmt.money(updated.remaining)}';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _showEditor(BuildContext context, {SavingsPlan? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PlanEditor(editing: editing, onSaved: _load),
    );
  }
}

/// 新建 / 编辑存钱计划的表单弹窗。
class _PlanEditor extends StatefulWidget {
  const _PlanEditor({this.editing, required this.onSaved});

  final SavingsPlan? editing;
  final Future<void> Function() onSaved;

  @override
  State<_PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<_PlanEditor> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _target = TextEditingController();
  final TextEditingController _monthly = TextEditingController();

  /// 'flexible' 灵活存 / 'fixed' 固定月存
  String _planType = 'flexible';
  DateTime? _deadline;

  SavingsPlan? get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    final editing = _editing;
    if (editing != null) {
      _name.text = editing.name;
      _target.text = editing.targetAmount.toStringAsFixed(2);
      _planType = editing.planType;
      if (editing.monthlyAmount != null) {
        _monthly.text = editing.monthlyAmount!.toStringAsFixed(2);
      }
      _deadline = editing.deadline;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _monthly.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              _editing == null ? '新建存钱计划' : '编辑存钱计划',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              maxLength: 20,
              decoration: const InputDecoration(
                labelText: '计划名称',
                hintText: '如「换手机」「旅行基金」',
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _target,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: '目标金额'),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment(value: 'flexible', label: Text('灵活存钱')),
                ButtonSegment(value: 'fixed', label: Text('固定月存')),
              ],
              selected: <String>{_planType},
              onSelectionChanged: (selection) =>
                  setState(() => _planType = selection.first),
            ),
            if (_planType == 'fixed') ...<Widget>[
              const SizedBox(height: 10),
              TextField(
                controller: _monthly,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: '每月存入'),
              ),
            ],
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('截止日期（可选）'),
              subtitle: Text(
                _deadline == null ? '不设置' : Fmt.month(_deadline!),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_deadline != null)
                    IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => setState(() => _deadline = null),
                    ),
                  const Icon(Icons.calendar_today_outlined, size: 18),
                ],
              ),
              onTap: () async {
                await showWheelDatePicker(
                  context: context,
                  initial: _deadline ?? DateTime.now(),
                  onPicked: (date) => setState(() => _deadline = date),
                );
              },
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: _save, child: const Text('保存计划')),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final target = double.tryParse(_target.text.trim()) ?? 0;
    final monthly = double.tryParse(_monthly.text.trim()) ?? 0;
    if (name.isEmpty || target <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写计划名称与目标金额（大于 0）')),
      );
      return;
    }
    if (_planType == 'fixed' && monthly <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('固定月存需要填写每月存入金额')));
      return;
    }
    final editing = _editing;
    final now = DateTime.now();
    final plan = SavingsPlan(
      id: editing?.id,
      name: name,
      targetAmount: target,
      savedAmount: editing?.savedAmount ?? 0,
      icon: editing?.icon,
      deadline: _deadline,
      planType: _planType,
      monthlyAmount: _planType == 'fixed' ? monthly : null,
      startDate: editing?.startDate ?? now,
      status: editing?.status ?? 1,
      accountBookId: editing?.accountBookId ??
          context.read<BooksController>().currentBookId ??
          1,
    );
    final repository = context.read<SavingsPlanRepository>();
    if (editing == null) {
      await repository.insert(plan);
    } else {
      await repository.update(plan);
    }
    await widget.onSaved();
    if (mounted) {
      Navigator.pop(context);
    }
  }
}
