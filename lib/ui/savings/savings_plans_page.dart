import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/savings_plan.dart';
import '../../data/repositories/savings_plan_repository.dart';
import '../../data/services/image_pick_service.dart';
import '../../state/books_controller.dart';
import '../common/app_toast.dart';
import '../common/floating_block.dart';
import '../common/hero_kit.dart';
import '../common/wheel_date_picker.dart';
import '../home/home_palette.dart';

/// ★ 存钱计划（二期）：目标进度 + 存钱入账 + 计划管理。
///
/// 0.7.x 起入口移至首页顶栏（原扫码记账位置）；所有弹层统一「悬浮块」设计：
/// 列表卡片 / 计划操作 / 详情（备注 + 图片）/ 新建·编辑表单 / 存一笔。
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
    final active = _plans.where((p) => p.status == 1).length;
    final savedSum = _plans.fold<double>(0, (sum, p) => sum + p.savedAmount);
    final targetSum = _plans.fold<double>(0, (sum, p) => sum + p.targetAmount);

    return Scaffold(
      appBar: AppBar(
        title: const Text(''),
        backgroundColor: Colors.transparent,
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
                    '存钱计划',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 14),
                  HeroCard(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          '存钱总览',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            _heroStat('进行中', '$active'),
                            _heroStat('已存', Fmt.money(savedSum)),
                            _heroStat('目标', Fmt.money(targetSum)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SectionHeader(
                    title: '我的计划',
                    count: _plans.length,
                    actionLabel: '新建',
                    onAction: () => _showEditor(context),
                  ),
                  const SizedBox(height: 10),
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
                    for (final plan in _plans) _planCard(context, plan),
                ],
              ),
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

  /// 计划卡片：悬浮块设计（白卡 + 圆角 + 柔和投影）。
  Widget _planCard(BuildContext context, SavingsPlan plan) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
    final images = plan.images;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FloatingBlock(
        onTap: () => _showPlanPopup(context, plan),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: HomePalette.tint(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.savings_outlined,
                    size: 22,
                    color: HomePalette.accent(context),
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
                _badge(statusLabel, statusColor),
              ],
            ),
            const SizedBox(height: 12),
            AnimatedProgressBar(ratio: progress, color: statusColor),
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
            if (plan.deadline != null ||
                (plan.note?.isNotEmpty ?? false) ||
                images.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  if (plan.deadline != null)
                    Text(
                      '${Fmt.month(plan.deadline!)} 截止',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.iconForeground(isDark),
                      ),
                    ),
                  const Spacer(),
                  if (plan.note?.isNotEmpty ?? false)
                    Icon(
                      Icons.notes_rounded,
                      size: 13,
                      color: AppTheme.iconForeground(isDark),
                    ),
                  if (images.isNotEmpty) ...<Widget>[
                    if (plan.note?.isNotEmpty ?? false)
                      const SizedBox(width: 8),
                    Icon(
                      Icons.photo_library_outlined,
                      size: 13,
                      color: AppTheme.iconForeground(isDark),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${images.length}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.iconForeground(isDark),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) => Container(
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

  /// 点按计划：悬浮块操作菜单（含「详情」入口）。
  Future<void> _showPlanPopup(BuildContext context, SavingsPlan plan) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final value = await showFloatingBlock<String>(
      context,
      titleWidget: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              plan.name,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _badge(
            plan.status == 2
                ? '已达成'
                : plan.status == 0
                    ? '已终止'
                    : '进行中',
            plan.status == 2
                ? AppTheme.income(isDark)
                : plan.status == 0
                    ? Colors.grey
                    : AppTheme.primary,
          ),
        ],
      ),
      child: Builder(
        builder: (dialogContext) => Column(
          children: <Widget>[
            _popupRow(
              dialogContext,
              '详情',
              '备注与图片',
              Icons.info_outline_rounded,
              'detail',
            ),
            _popupRow(
              dialogContext,
              '存一笔',
              '记录一次存钱，进度自动累计',
              Icons.add_circle_outline,
              'deposit',
            ),
            _popupRow(
              dialogContext,
              '编辑计划',
              '名称 / 金额 / 备注 / 图片',
              Icons.edit_outlined,
              'edit',
            ),
            _popupRow(
              dialogContext,
              plan.status == 1 ? '终止计划' : '恢复计划',
              plan.status == 1 ? '暂停这个目标' : '继续这个目标',
              plan.status == 1
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline,
              plan.status == 1 ? 'stop' : 'resume',
            ),
            _popupRow(
              dialogContext,
              '删除计划',
              '已生成记录保留，仅删除计划',
              Icons.delete_outline,
              'delete',
              danger: true,
            ),
          ],
        ),
      ),
    );
    if (value == null || !context.mounted) {
      return;
    }
    switch (value) {
      case 'detail':
        if (context.mounted) {
          await _showDetail(context, plan);
        }
      case 'deposit':
        if (context.mounted) {
          await _showDeposit(context, plan);
        }
      case 'edit':
        if (context.mounted) {
          await _showEditor(context, editing: plan);
        }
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
        final confirmed = await showFloatingBlock<bool>(
          context,
          title: '删除「${plan.name}」？',
          child: const Text(
            '删除后计划与进度不可恢复，已生成的账单记录会保留。',
            style: TextStyle(fontSize: 13.5, height: 1.5),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
        if (confirmed == true) {
          for (final path in plan.images) {
            await ImagePickService.deleteImage(path);
          }
          await _repository.softDelete(plan.id!);
          await _load();
        }
    }
  }

  Widget _popupRow(
    BuildContext dialogContext,
    String label,
    String subtitle,
    IconData icon,
    String value, {
    bool danger = false,
  }) {
    final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
    final color = danger
        ? const Color(0xFFE5484D)
        : isDark
            ? Colors.white
            : const Color(0xFF1F2733);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.pop(dialogContext, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 21, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white54 : const Color(0xFF8A94A6),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: isDark ? Colors.white24 : const Color(0xFFD3D9E2),
            ),
          ],
        ),
      ),
    );
  }

  /// 详情悬浮块：进度 + 备注 + 图片。
  Future<void> _showDetail(BuildContext context, SavingsPlan plan) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final images = plan.images;
    final note = plan.note?.trim() ?? '';
    return showFloatingBlock<void>(
      context,
      title: '计划详情',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _detailRow('目标金额', Fmt.money(plan.targetAmount)),
          _detailRow('已存金额', Fmt.money(plan.savedAmount)),
          _detailRow(
              '还差', plan.isAchieved ? '已达成 🎉' : Fmt.money(plan.remaining)),
          _detailRow(
            '存钱方式',
            plan.planType == 'fixed' && plan.monthlyAmount != null
                ? '固定月存 ${Fmt.money(plan.monthlyAmount!)}'
                : '灵活存钱',
          ),
          if (plan.deadline != null)
            _detailRow('截止日期', Fmt.month(plan.deadline!)),
          const SizedBox(height: 10),
          Text(
            '备注',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.iconForeground(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            note.isEmpty ? '没有备注' : note,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.55,
              color: note.isEmpty
                  ? AppTheme.iconForeground(isDark)
                  : isDark
                      ? Colors.white
                      : const Color(0xFF1F2733),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '图片',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.iconForeground(isDark),
            ),
          ),
          const SizedBox(height: 6),
          if (images.isEmpty)
            Text(
              '还没有图片',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.iconForeground(isDark),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final path in images) _imageThumb(context, path),
              ],
            ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 72,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: AppTheme.iconForeground(isDark),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 图片缩略图（点按全屏预览）。
  Widget _imageThumb(BuildContext context, String path,
      {VoidCallback? onRemove}) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _showImagePreview(context, path),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: const Color(0xFFEDEFF2),
                    child: const Icon(Icons.broken_image_outlined, size: 22),
                  ),
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 2,
              right: 2,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xCC1F2733),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 全屏预览图片（点按任意处关闭）。
  void _showImagePreview(BuildContext context, String path) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (previewContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: GestureDetector(
          onTap: () => Navigator.pop(previewContext),
          child: InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.file(
                File(path),
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_outlined,
                  size: 48,
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 存一笔：悬浮块金额输入。
  Future<void> _showDeposit(BuildContext context, SavingsPlan plan) async {
    final controller = TextEditingController();
    final amountText = await showFloatingBlock<String>(
      context,
      title: '存一笔到「${plan.name}」',
      child: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(prefixText: '¥ ', hintText: '金额'),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('存入'),
        ),
      ],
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
      AppToast.show(context, message);
    }
  }

  Future<void> _showEditor(BuildContext context, {SavingsPlan? editing}) {
    return showFloatingBlock<void>(
      context,
      title: editing == null ? '新建存钱计划' : '编辑存钱计划',
      child: _PlanEditor(editing: editing, onSaved: _load),
    );
  }
}

/// 新建 / 编辑存钱计划的「悬浮块」表单（名称 / 金额 / 方式 / 截止 / 备注 / 图片）。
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
  final TextEditingController _note = TextEditingController();

  /// 'flexible' 灵活存 / 'fixed' 固定月存
  String _planType = 'flexible';
  DateTime? _deadline;
  List<String> _images = <String>[];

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
      _note.text = editing.note ?? '';
      _images = List<String>.from(editing.images);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _monthly.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        TextField(
          controller: _name,
          maxLength: 20,
          decoration: const InputDecoration(
            hintText: '计划名称，如「换手机」「旅行基金」',
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _target,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(hintText: '目标金额（元）'),
        ),
        const SizedBox(height: 8),
        AnimatedSegmentedControl(
          labels: const <String>['灵活存钱', '固定月存'],
          index: _planType == 'fixed' ? 1 : 0,
          onChanged: (i) =>
              setState(() => _planType = i == 1 ? 'fixed' : 'flexible'),
        ),
        if (_planType == 'fixed') ...<Widget>[
          const SizedBox(height: 8),
          TextField(
            controller: _monthly,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(hintText: '每月存入金额（元）'),
          ),
        ],
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('截止日期（可选）'),
          subtitle: Text(_deadline == null ? '不设置' : Fmt.month(_deadline!)),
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
        const SizedBox(height: 4),
        TextField(
          controller: _note,
          maxLines: 2,
          maxLength: 200,
          decoration: const InputDecoration(
            hintText: '备注（可选），写下这个目标的理由、计划……',
            counterText: '',
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '图片（可选）',
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.iconForeground(isDark),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final path in _images)
              _imageThumb(
                context,
                path,
                onRemove: () async {
                  setState(() => _images.remove(path));
                  await ImagePickService.deleteImage(path);
                },
              ),
            _addImageButton(),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('保存计划')),
      ],
    );
  }

  Widget _addImageButton() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _pickImages,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: AppTheme.iconBackground(isDark),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.add_photo_alternate_outlined,
              size: 22,
              color: AppTheme.iconForeground(isDark),
            ),
            const SizedBox(height: 2),
            Text(
              '添加',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.iconForeground(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickImages() async {
    final picked = await ImagePickService.pickImages();
    if (picked == null || picked.isEmpty || !mounted) {
      return;
    }
    setState(() => _images.addAll(picked));
  }

  /// 图片缩略图（编辑态带删除角标；点按全屏预览）。
  Widget _imageThumb(BuildContext context, String path,
      {VoidCallback? onRemove}) {
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: GestureDetector(
              onTap: () => _showImagePreview(context, path),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: const Color(0xFFEDEFF2),
                    child: const Icon(Icons.broken_image_outlined, size: 22),
                  ),
                ),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 2,
              right: 2,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: Color(0xCC1F2733),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showImagePreview(BuildContext context, String path) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (previewContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: GestureDetector(
          onTap: () => Navigator.pop(previewContext),
          child: InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.file(
                File(path),
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_outlined,
                  size: 48,
                  color: Colors.white54,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final target = double.tryParse(_target.text.trim()) ?? 0;
    final monthly = double.tryParse(_monthly.text.trim()) ?? 0;
    final note = _note.text.trim();
    if (name.isEmpty || target <= 0) {
      AppToast.show(context, '请填写计划名称与目标金额（大于 0）');
      return;
    }
    if (_planType == 'fixed' && monthly <= 0) {
      AppToast.show(context, '固定月存需要填写每月存入金额');
      return;
    }
    // 先捕获依赖，避免 await 之后再用 BuildContext
    final repository = context.read<SavingsPlanRepository>();
    final bookId = context.read<BooksController>().currentBookId ?? 1;
    final editing = _editing;
    final now = DateTime.now();
    // 清理被移除的旧图片文件
    if (editing != null) {
      for (final path in editing.images) {
        if (!_images.contains(path)) {
          await ImagePickService.deleteImage(path);
        }
      }
    }
    final plan = SavingsPlan(
      id: editing?.id,
      name: name,
      targetAmount: target,
      savedAmount: editing?.savedAmount ?? 0,
      icon: editing?.icon,
      deadline: _deadline,
      planType: _planType,
      monthlyAmount: _planType == 'fixed' ? monthly : null,
      note: note.isEmpty ? null : note,
      imagePaths: _images.isEmpty ? null : _images.join('\n'),
      startDate: editing?.startDate ?? now,
      status: editing?.status ?? 1,
      accountBookId: editing?.accountBookId ?? bookId,
    );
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
