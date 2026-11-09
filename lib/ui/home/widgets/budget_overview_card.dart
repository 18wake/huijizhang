import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/categories.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/budget.dart';
import '../../../data/repositories/budget_repository.dart';
import '../../../state/books_controller.dart';
import '../../../state/custom_categories.dart';
import '../../../state/home_controller.dart';
import '../../budget/budget_page.dart';
import '../../common/hero_kit.dart';

/// 首页预算概览卡：紧跟在月度收支 Hero 卡下方，视觉语言一致
/// （品牌渐变 + 白色大字 + 动画进度环 + 分类进度条）。
///
/// 展示当前账本当月预算：剩余 / 已用 / 环形进度 / 前 3 个分类预算；
/// 点卡片进入完整预算页（月/年切换、分类增删）。未设置时引导「立即设置」。
class BudgetOverviewCard extends StatefulWidget {
  const BudgetOverviewCard({
    super.key,
    required this.controller,
    this.compact = false,
    this.outerPadding = true,
  });

  final HomeController controller;

  /// 紧凑态（首页堆叠切换用）：隐藏分类明细，缩小环与字号。
  final bool compact;

  /// 是否自带 20 水平外边距（弹层里关掉，由父级控制）。
  final bool outerPadding;

  @override
  State<BudgetOverviewCard> createState() => _BudgetOverviewCardState();
}

class _BudgetOverviewCardState extends State<BudgetOverviewCard> {
  late final BudgetRepository _repo;
  BudgetReport? _report;
  bool _loading = true;
  DateTime _loadedMonth = DateTime.now();
  int? _loadedBookId;

  @override
  void initState() {
    super.initState();
    _repo = context.read<BudgetRepository>();
    widget.controller.addListener(_onHomeChanged);
    _reload();
  }

  @override
  void didUpdateWidget(covariant BudgetOverviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onHomeChanged);
      widget.controller.addListener(_onHomeChanged);
      _reload();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onHomeChanged);
    super.dispose();
  }

  /// 首页月份切换 / 记账刷新后同步重载（loadMonth 会 notify 两次，只在收尾加载）。
  void _onHomeChanged() {
    if (widget.controller.isLoading) {
      return;
    }
    final monthChanged = !_isSameMonth(widget.controller.month, _loadedMonth);
    final bookChanged = widget.controller.bookId != _loadedBookId;
    if (monthChanged || bookChanged || _report == null) {
      _reload();
    }
  }

  bool _isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  int? _resolveBookId() {
    final homeBook = widget.controller.bookId;
    if (homeBook != null) {
      return homeBook;
    }
    final books = context.read<BooksController>();
    for (final b in books.books) {
      if (b.isDefault) {
        return b.id;
      }
    }
    return books.books.isEmpty ? null : books.books.first.id;
  }

  Future<void> _reload() async {
    final bookId = _resolveBookId();
    if (bookId == null) {
      if (mounted) {
        setState(() => _loading = false);
      }
      return;
    }
    final month = widget.controller.month;
    final r = await _repo.report(bookId, BudgetPeriod.month);
    if (!mounted) {
      return;
    }
    setState(() {
      _report = r;
      _loadedMonth = month;
      _loadedBookId = bookId;
      _loading = false;
    });
  }

  Future<void> _openBudgetPage() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const BudgetPage()),
    );
    if (mounted) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    if (_loading && report == null) {
      // 堆叠卡需要稳定高度：首次加载给白色圈占位，不缩成 0。
      final card = HeroCard(
        child: SizedBox(
          height: widget.compact ? 110 : 150,
          child: const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2,
            ),
          ),
        ),
      );
      if (!widget.outerPadding) {
        return card;
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: card,
      );
    }
    final over = report?.overBudget ?? false;
    final card = HeroCard(
      colors: over ? HeroPalette.red : HeroPalette.blue,
      padding: widget.compact
          ? const EdgeInsets.fromLTRB(16, 12, 16, 12)
          : const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: _openBudgetPage,
      child: (report == null || !report.hasBudget)
          ? _emptyBody()
          : _body(report),
    );
    if (!widget.outerPadding) {
      return card;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: card,
    );
  }

  /// 期次标题。
  String get _periodLabel {
    final m = widget.controller.month;
    return '${m.year}年${m.month}月预算';
  }

  /// 未设置预算：引导设置（点卡即进预算页）。
  Widget _emptyBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _headerRow(actionLabel: '去设置'),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Icon(
              Icons.savings_outlined,
              size: 36,
              color: Colors.white.withValues(alpha: 0.85),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    '还没有设置总预算',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '设置后实时掌控$_periodLabel花费进度',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Text(
                '立即设置',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 已设置预算：环 + 剩余大字 + 分类前 3。
  Widget _body(BudgetReport report) {
    final over = report.overBudget;
    final percent = over
        ? (report.usedRatio * 100).clamp(0.0, 999.0)
        : report.surplusPercent;
    final cats = <CategoryBudget>[...report.categoryBudgets]
      ..sort((a, b) =>
          report.usedOf(b.categoryKey).compareTo(report.usedOf(a.categoryKey)));
    final topCats = widget.compact
        ? const <CategoryBudget>[]
        : cats.take(3).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _headerRow(actionLabel: '管理'),
        SizedBox(height: widget.compact ? 10 : 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            Semantics(
              label: over
                  ? '本月预算已超支，已用${percent.toStringAsFixed(0)}%'
                  : '本月预算剩余${percent.toStringAsFixed(0)}%',
              child: SizedBox(
                width: widget.compact ? 64 : 76,
                height: widget.compact ? 64 : 76,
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
                        size: Size(widget.compact ? 64 : 76,
                            widget.compact ? 64 : 76),
                        painter: DonutRingPainter(
                          ratio: value,
                          color: Colors.white,
                          track: Colors.white.withValues(alpha: 0.22),
                          stroke: widget.compact ? 7 : 8,
                        ),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          over ? '已用' : '剩余',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                        Text(
                          '${percent.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    over ? '已超支' : '剩余可用',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      Fmt.money(report.remaining),
                      style: TextStyle(
                        fontSize: widget.compact ? 20 : 24,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '已用 ${Fmt.money(report.totalUsed)} · 预算 '
                    '${Fmt.money(report.totalAmount)}',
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
        if (topCats.isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
          const SizedBox(height: 10),
          for (final cb in topCats)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _categoryRow(report, cb),
            ),
        ],
      ],
    );
  }

  Widget _headerRow({required String actionLabel}) {
    return Row(
      children: <Widget>[
        Text(
          _periodLabel,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.white70,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            actionLabel,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }

  /// 分类进度行（渐变卡上白色条）。
  Widget _categoryRow(BudgetReport report, CategoryBudget cb) {
    final used = report.usedOf(cb.categoryKey);
    final ratio = cb.amount > 0 ? (used / cb.amount) : 0.0;
    final over = cb.amount > 0 && used > cb.amount;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 56,
          child: Text(
            _categoryName(cb.categoryKey),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Colors.white),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AnimatedProgressBar(
            ratio: ratio,
            color: Colors.white,
            track: Colors.white.withValues(alpha: 0.22),
            height: 5,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          over ? '超支' : '${(ratio * 100).toStringAsFixed(0)}%',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: over ? 1.0 : 0.8),
          ),
        ),
      ],
    );
  }

  String _categoryName(String key) {
    final def = AppCategories.find(key, null);
    if (def != null) {
      return def.name;
    }
    final custom = context.read<CustomCategories>();
    for (final d in custom.of(TxType.expense)) {
      if (d.key == key) {
        return d.name;
      }
    }
    return key;
  }
}
