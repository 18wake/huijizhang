import 'package:flutter/material.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:provider/provider.dart';

import '../../core/constants/categories.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/budget.dart';
import '../../data/repositories/budget_repository.dart';
import '../../state/books_controller.dart';
import '../../state/custom_categories.dart';
import '../common/app_dialog.dart';
import '../common/hero_kit.dart';

/// 预算页（miuix / HyperOS 风格，组件沉淀在 hero_kit 全应用共用）：
/// 月/年滑动分段切换 → 渐变总预算卡（动画进度环 + 剩余大字 + 三栏统计）
/// → 分类预算明细（图标 + 动画进度条 + 超支红显）→ 空态引导设置。
class BudgetPage extends StatefulWidget {
  const BudgetPage({super.key});
  static const String route = '/budget';

  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  late final BudgetRepository _repo;
  late String _periodType;
  BudgetReport? _report;
  bool _loading = true;
  int? _bookId;

  @override
  void initState() {
    super.initState();
    _periodType = BudgetPeriod.month;
    final books = context.read<BooksController>();
    _bookId = books.currentBookId ?? _defaultBookId(books);
    _repo = context.read<BudgetRepository>();
    _reload();
  }

  int? _defaultBookId(BooksController books) {
    for (final b in books.books) {
      if (b.isDefault) {
        return b.id;
      }
    }
    return books.books.isEmpty ? null : books.books.first.id;
  }

  Future<void> _reload() async {
    if (_bookId == null) {
      return;
    }
    final r = await _repo.report(_bookId!, _periodType);
    if (!mounted) {
      return;
    }
    setState(() {
      _report = r;
      _loading = false;
    });
  }

  Future<void> _editTotal() async {
    final report = _report;
    if (report == null || _bookId == null) {
      return;
    }
    final amount = await _promptAmount(
      title: report.hasBudget ? '修改总预算' : '设置总预算',
      initial: report.totalAmount > 0 ? report.totalAmount.toString() : '',
    );
    if (amount == null || !mounted) {
      return;
    }
    if (report.budget != null) {
      if (amount <= 0) {
        await _repo.remove(report.budget!);
      } else {
        await _repo.updateAmount(report.budget!, amount);
      }
    } else if (amount > 0) {
      await _repo.upsert(_bookId!, _periodType, amount);
    }
    await _reload();
  }

  Future<void> _editCategoryBudget(CategoryBudget? existing) async {
    final report = _report;
    if (report == null || _bookId == null) {
      return;
    }
    final custom = context.read<CustomCategories>();
    final allDefs = <CategoryDef>[
      ...AppCategories.expense,
      ...custom.of(TxType.expense),
    ];
    final budgetedKeys = report.categoryBudgets
        .map((c) => c.categoryKey)
        .where((k) => k != existing?.categoryKey)
        .toSet();
    final options =
        allDefs.where((d) => !budgetedKeys.contains(d.key)).toList();
    String? selectedKey = existing?.categoryKey;
    final amountCtrl = TextEditingController(
      text: existing == null ? '' : existing.amount.toString(),
    );
    final result = await showAppDialog<(String, double)?>(
      context,
      title: existing == null ? '添加分类预算' : '编辑分类预算',
      subtitle: '选一个分类，单独设额度',
      content: StatefulBuilder(
        builder: (dialogContext, setDialogState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              height: 200,
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.95,
                ),
                itemCount: options.length,
                itemBuilder: (context, i) {
                  final d = options[i];
                  final selected = selectedKey == d.key;
                  return InkWell(
                    onTap: () => setDialogState(() => selectedKey = d.key),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                          width: 1.6,
                        ),
                        color: selected
                            ? Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.08)
                            : (Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF20262F)
                                : const Color(0xFFF4F6F9)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Icon(
                            d.icon,
                            size: 20,
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : (Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white70
                                    : const Color(0xFF3A4353)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            d.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white70
                                      : const Color(0xFF3A4353)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              autofocus: existing != null,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                prefixText: '¥ ',
                hintText: '输入分类预算金额',
                prefixIcon: Icon(Icons.category_outlined, size: 20),
              ),
            ),
          ],
        ),
      ),
      actions: (dialogContext) => [
        if (existing != null)
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(
              (existing.categoryKey, 0.0),
            ),
            child: const Text('删除',
                style: TextStyle(color: Color(0xFFE5484D))),
          ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: selectedKey == null
              ? null
              : () {
                  final v = double.tryParse(amountCtrl.text.trim()) ?? 0;
                  Navigator.of(dialogContext).pop((selectedKey!, v));
                },
          child: const Text('保存'),
        ),
      ],
    );
    if (result == null || !mounted) {
      return;
    }
    final (key, amount) = result;
    if (amount <= 0) {
      if (existing != null) {
        await _repo.removeCategory(existing);
      }
    } else {
      await _repo.setCategory(_bookId!, _periodType, key, amount);
    }
    await _reload();
  }

  Future<double?> _promptAmount({required String title, String initial = ''}) {
    final controller = TextEditingController(text: initial);
    return showAppDialog<double>(
      context,
      title: title,
      subtitle: '仅本账本本期生效，支出会实时占用额度',
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          prefixText: '¥ ',
          hintText: '输入总预算金额',
          prefixIcon: Icon(Icons.savings_outlined, size: 20),
        ),
      ),
      actions: (dialogContext) => [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final v = double.tryParse(controller.text.trim());
            Navigator.of(dialogContext).pop(v);
          },
          child: const Text('保存'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return Scaffold(
      appBar: AppBar(title: const Text('预算')),
      body: _loading || report == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: <Widget>[
                AnimatedSegmentedControl(
                  labels: BudgetPeriod.labels,
                  index: _periodType == BudgetPeriod.year ? 1 : 0,
                  onChanged: (i) {
                    final target =
                        i == 0 ? BudgetPeriod.month : BudgetPeriod.year;
                    if (target == _periodType) {
                      return;
                    }
                    setState(() => _periodType = target);
                    _reload();
                  },
                ),
                const SizedBox(height: 16),
                _heroCard(report),
                const SizedBox(height: 20),
                SectionHeader(
                  title: '分类预算',
                  count: report.categoryBudgets.length,
                  actionLabel: '添加',
                  onAction: () => _editCategoryBudget(null),
                ),
                const SizedBox(height: 10),
                ..._categoryCards(context, report),
              ],
            ),
    );
  }

  // ── 总预算卡（渐变 Hero）─────────────────────────────────────────────

  Widget _heroCard(BudgetReport report) {
    final over = report.overBudget;
    final has = report.hasBudget;
    return HeroCard(
      colors: over ? HeroPalette.red : HeroPalette.blue,
      child: has ? _heroBody(report) : _heroEmpty(report),
    );
  }

  /// 期次标题（如「2026年11月预算」）。
  String _periodLabel(BudgetReport report) {
    return report.periodType == BudgetPeriod.year
        ? '${report.periodStart.year}年预算'
        : '${Fmt.monthCN(report.periodStart)}预算';
  }

  /// 未设置总预算：引导设置。
  Widget _heroEmpty(BudgetReport report) {
    return Center(
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Icon(Icons.savings_outlined,
              size: 40, color: Colors.white.withValues(alpha: 0.85)),
          const SizedBox(height: 12),
          const Text(
            '还没有设置总预算',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '设置${_periodLabel(report)}后，实时掌控花费进度',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            onTap: _editTotal,
            child: GestureDetector(
              onTap: _editTotal,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '立即设置',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  /// 已设置总预算：期次徽章 + 编辑、进度环 + 剩余大字、三栏统计。
  Widget _heroBody(BudgetReport report) {
    final over = report.overBudget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _periodLabel(report),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
            const Spacer(),
            _heroPillAction(report.hasBudget ? '编辑' : '设置预算', _editTotal),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            _heroRing(report),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    over ? '已超支' : '剩余可用',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      Fmt.money(report.remaining),
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    report.hasBudget
                        ? '预算 ${Fmt.money(report.totalAmount)}'
                        : '未设置额度',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.66),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
        const SizedBox(height: 14),
        Row(
          children: <Widget>[
            _heroStat('预算', Fmt.money(report.totalAmount)),
            _heroStat('已支出', Fmt.money(report.totalUsed)),
            _heroStat(
              over ? '超支' : '剩余',
              Fmt.money(report.remaining.abs()),
            ),
          ],
        ),
      ],
    );
  }

  /// 渐变卡右上角白色胶囊按钮。
  Widget _heroPillAction(String label, VoidCallback onTap) {
    return Semantics(
      button: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  /// 进度环：底圈白色半透明 + 前景白色圆头弧，入场动画。
  Widget _heroRing(BudgetReport report) {
    final over = report.overBudget;
    final percent = over
        ? (report.usedRatio * 100).clamp(0.0, 999.0)
        : report.surplusPercent;
    return Semantics(
      label: over
          ? '已超支，已用预算${percent.toStringAsFixed(0)}%'
          : '剩余预算${percent.toStringAsFixed(0)}%',
      child: SizedBox(
        width: 92,
        height: 92,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: 0,
                end: report.usedRatio.clamp(0.0, 1.0),
              ),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => CustomPaint(
                size: const Size(92, 92),
                painter: DonutRingPainter(
                  ratio: value,
                  color: Colors.white,
                  track: Colors.white.withValues(alpha: 0.22),
                ),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  over ? '已用' : '剩余',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${percent.toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 渐变卡底部三栏统计。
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
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── 分类预算 ─────────────────────────────────────────────────────────

  List<Widget> _categoryCards(BuildContext context, BudgetReport report) {
    if (report.categoryBudgets.isEmpty) {
      return <Widget>[_addCategoryCard(context)];
    }
    return <Widget>[
      for (final cb in report.categoryBudgets)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _categoryCard(context, report, cb),
        ),
      _addCategoryCard(context),
    ];
  }

  Widget _categoryCard(
    BuildContext context,
    BudgetReport report,
    CategoryBudget cb,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final def = _categoryDef(cb.categoryKey);
    final used = report.usedOf(cb.categoryKey);
    final ratio = cb.amount > 0 ? (used / cb.amount) : 0.0;
    final over = cb.amount > 0 && used > cb.amount;
    final accent = over ? const Color(0xFFE5484D) : AppTheme.primary;
    return MiuixCard(
      cornerRadius: 16,
      insideMargin: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          IconTile(
            child: Icon(
              def?.icon ?? Icons.label_outline_rounded,
              size: 20,
              color: AppTheme.iconForeground(isDark),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        def?.name ?? cb.categoryKey,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _editCategoryBudget(cb),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 0, 2),
                        child: Text(
                          '编辑',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedProgressBar(ratio: ratio, color: accent),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '已用 ${Fmt.money(used)} / ${Fmt.money(cb.amount)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Text(
                      over
                          ? '超 ${Fmt.money(used - cb.amount)}'
                          : '${(ratio * 100).toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _addCategoryCard(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      onTap: () => _editCategoryBudget(null),
      child: GestureDetector(
        onTap: () => _editCategoryBudget(null),
        behavior: HitTestBehavior.opaque,
        child: MiuixCard(
          cornerRadius: 16,
          insideMargin: const EdgeInsets.symmetric(vertical: 14),
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.add_circle_outline, size: 18, color: primary),
                const SizedBox(width: 6),
                Text(
                  '添加分类预算',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 分类 key → 分类定义（内置 + 自定义），取图标与名称。
  CategoryDef? _categoryDef(String key) {
    final def = AppCategories.find(key, null);
    if (def != null) {
      return def;
    }
    final custom = context.read<CustomCategories>();
    for (final d in custom.of(TxType.expense)) {
      if (d.key == key) {
        return d;
      }
    }
    return null;
  }
}
