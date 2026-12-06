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
import '../home_palette.dart';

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
    this.strip = false,
  });

  final HomeController controller;

  /// 紧凑态（首页堆叠切换用）：隐藏分类明细，缩小环与字号。
  final bool compact;

  /// 是否自带 20 水平外边距（弹层里关掉，由父级控制）。
  final bool outerPadding;
  final bool strip;

  @override
  State<BudgetOverviewCard> createState() => _BudgetOverviewCardState();
}

class _BudgetOverviewCardState extends State<BudgetOverviewCard> {
  BudgetReport? _report;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;
  DateTime? _loadedMonth;
  int? _loadedBookId;

  @override
  void initState() {
    super.initState();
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
    if (!widget.controller.isLoading) _reload();
  }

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
    final request = ++_request;
    final bookId = _resolveBookId();
    final month = widget.controller.month;
    if (_loadedBookId != bookId ||
        !DateUtils.isSameMonth(_loadedMonth, month)) {
      setState(() {
        _report = null;
        _loading = bookId != null;
        _failed = false;
      });
    }
    BudgetReport? report;
    var failed = false;
    try {
      if (bookId != null) {
        report = await context
            .read<BudgetRepository>()
            .report(bookId, BudgetPeriod.month, now: month);
      }
    } catch (_) {
      failed = true;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _report = report;
      _loadedMonth = month;
      _loadedBookId = bookId;
      _loading = false;
      _failed = failed;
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
    if (widget.strip) return _buildStrip(context, report);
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
      child:
          (report == null || !report.hasBudget) ? _emptyBody() : _body(report),
    );
    if (!widget.outerPadding) {
      return card;
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: card,
    );
  }

  Widget _buildStrip(BuildContext context, BudgetReport? report) {
    final scheme = Theme.of(context).colorScheme;
    final accent = HomePalette.accent(context);
    final hasBudget = report != null && report.hasBudget;
    final caption = _loading
        ? '加载中'
        : _failed
            ? '加载失败，点击重试'
            : hasBudget
                ? '${report.overBudget ? '超支' : '剩余'} ${Fmt.money(report.remaining.abs())}'
                : '设置月度预算';
    if (widget.compact) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      final over = hasBudget && report.overBudget;
      final statusColor = over ? scheme.error : accent;
      return Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? [const Color(0xFF253B65), const Color(0xFF172844)]
                : [const Color(0xFFE0EAFF), const Color(0xFFF1F5FF)],
          ),
        ),
        child: InkWell(
          onTap: _failed ? _reload : _openBudgetPage,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                      child: Text('月度预算',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w600))),
                  Text(_failed ? '重试' : '预算管理',
                      style: TextStyle(color: accent, fontSize: 12)),
                  Icon(Icons.chevron_right, color: accent, size: 18),
                ]),
                const SizedBox(height: 8),
                Expanded(
                  child: Row(children: [
                    Expanded(
                        child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            hasBudget
                                ? (over ? '已超支' : '剩余可用')
                                : (_failed ? '暂时无法获取预算' : '本月预算'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: over
                                    ? scheme.error
                                    : scheme.onSurfaceVariant,
                                fontSize: 12)),
                        const SizedBox(height: 4),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                                hasBudget
                                    ? Fmt.money(report.remaining.abs())
                                    : caption,
                                style: TextStyle(
                                    fontSize: hasBudget ? 29 : 18,
                                    fontWeight: FontWeight.w700,
                                    color: over
                                        ? scheme.error
                                        : scheme.onSurface))),
                      ],
                    )),
                    const SizedBox(width: 12),
                    if (hasBudget)
                      Semantics(
                        label:
                            '预算已用 ${(report.usedRatio * 100).toStringAsFixed(0)}%',
                        child: SizedBox(
                            width: 68,
                            height: 68,
                            child:
                                Stack(alignment: Alignment.center, children: [
                              SizedBox.expand(
                                  child: CircularProgressIndicator(
                                      value: report.usedRatio.clamp(0.0, 1.0),
                                      strokeWidth: 6,
                                      strokeCap: StrokeCap.round,
                                      color: statusColor,
                                      backgroundColor:
                                          statusColor.withValues(alpha: .15))),
                              Text(
                                  '${(report.usedRatio * 100).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                      color: statusColor,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14)),
                            ])),
                      )
                    else
                      Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                              color: accent.withValues(alpha: .12),
                              shape: BoxShape.circle),
                          child: Icon(
                              _failed
                                  ? Icons.refresh_rounded
                                  : Icons.account_balance_wallet_outlined,
                              color: accent,
                              size: 26)),
                  ]),
                ),
                Container(height: 1, color: accent.withValues(alpha: .16)),
                const SizedBox(height: 8),
                if (hasBudget)
                  Row(children: [
                    Expanded(
                        child: Text('已用 ${Fmt.money(report.totalUsed)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: scheme.onSurfaceVariant, fontSize: 12))),
                    const SizedBox(width: 8),
                    Flexible(
                        child: Text('预算 ${Fmt.money(report.totalAmount)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                                color: scheme.onSurfaceVariant, fontSize: 12))),
                  ])
                else
                  Text(
                      _failed
                          ? '点击重试'
                          : (_loading ? '正在获取预算信息' : '设置预算，查看使用进度'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 12)),
              ],
            ),
          ),
        ),
      );
    }
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: HomePalette.border(context)));
    return Material(
      color: HomePalette.surface(context),
      shape: widget.compact ? null : shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _failed ? _reload : _openBudgetPage,
        child: Padding(
          padding: EdgeInsets.all(widget.compact ? 20 : 12),
          child: Row(children: [
            Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: HomePalette.tint(context),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.bar_chart_outlined, size: 20, color: accent)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 3,
                      children: [
                        const Text('月度预算',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text(caption,
                            style: TextStyle(
                                fontSize: 12,
                                color: report?.overBudget == true
                                    ? scheme.error
                                    : scheme.onSurfaceVariant)),
                      ]),
                  if (hasBudget) ...[
                    const SizedBox(height: 5),
                    LinearProgressIndicator(
                        value: report.usedRatio.clamp(0.0, 1.0),
                        color: report.overBudget ? scheme.error : accent,
                        borderRadius: BorderRadius.circular(8),
                        backgroundColor: HomePalette.tint(context),
                        minHeight: 4),
                  ],
                ])),
            const SizedBox(width: 5),
            Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
          ]),
        ),
      ),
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
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
    final cats = <CategoryBudget>[...report.categoryBudgets]..sort((a, b) =>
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
                        size: Size(
                            widget.compact ? 64 : 76, widget.compact ? 64 : 76),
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
