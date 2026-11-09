import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../state/home_controller.dart';

/// 月度统计弹窗：收支概览（四项等分）+ 支出构成交互式环形图（本地计算）。
Future<void> showMonthlyStatsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _MonthlyStatsSheet(),
  );
}

class _MonthlyStatsSheet extends StatelessWidget {
  const _MonthlyStatsSheet();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = context.watch<HomeController>();

    // 环形图数据：前 5 个分类 + 「其他」
    final all = controller.topCategories(limit: 30);
    final slices = <_PieSlice>[];
    if (all.isNotEmpty) {
      for (var i = 0; i < all.length && i < 5; i++) {
        slices.add(_PieSlice(
          label: all[i].name,
          value: all[i].amount,
          color: _palette[i % _palette.length],
        ));
      }
      if (all.length > 5) {
        var rest = 0.0;
        for (var i = 5; i < all.length; i++) {
          rest += all[i].amount;
        }
        if (rest > 0) {
          slices.add(_PieSlice(
            label: '其他',
            value: rest,
            color: isDark ? const Color(0xFF6B7686) : const Color(0xFFB0B8C4),
          ));
        }
      }
    }
    final double total = controller.monthExpense;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171C24) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : const Color(0xFFE6EAF0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${Fmt.monthCN(controller.month)} 统计',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 18),
          // 四项指标：等分全宽，竖线分隔；大数额自动缩放，绝不重叠
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : AppTheme.primary.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
            children: <Widget>[
              _overviewItem(
                context,
                '总支出',
                Fmt.money(controller.monthExpense),
                AppTheme.expense(isDark),
              ),
              _vDivider(isDark),
              _overviewItem(
                context,
                '总收入',
                Fmt.money(controller.monthIncome),
                AppTheme.income(isDark),
              ),
              _vDivider(isDark),
              _overviewItem(
                context,
                '总结余',
                Fmt.money(controller.monthBalance),
                controller.monthBalance >= 0
                    ? AppTheme.income(isDark) // 正数：红色
                    : AppTheme.expense(isDark), // 负数：绿色
              ),
              _vDivider(isDark),
              _overviewItem(
                context,
                '笔数',
                '${controller.monthCount}',
                isDark ? Colors.white : const Color(0xFF3A4353),
              ),
            ],
            ),
          ),
          const SizedBox(height: 22),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : const Color(0xFFEDF0F4),
          ),
          const SizedBox(height: 18),
          // 底部：支出构成交互式环形图
          if (slices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                '本月暂无支出记录，无法生成支出构成图',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
                ),
              ),
            )
          else
            _DonutSection(slices: slices, total: total),
          ],
        ),
      ),
    );
  }

  /// 单个概览指标：等分宽度 + 数值自动缩放（FittedBox）
  Widget _overviewItem(
    BuildContext context,
    String label,
    String value,
    Color color,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
              ),
            ),
            const SizedBox(height: 6),
            // 数额再大也只在本格内等比缩放，不会与相邻格子重叠
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _vDivider(bool isDark) => Container(
        width: 1,
        height: 32,
        color: isDark ? Colors.white10 : const Color(0xFFEDF0F4),
      );

  /// 环形图配色：品牌蓝家族 + 琥珀 / 珊瑚，与全应用主色板同源。
  static const List<Color> _palette = <Color>[
    Color(0xFF2F6BFF), // 品牌蓝
    Color(0xFF8B7CF6), // 蓝紫
    Color(0xFFF5A524), // 琥珀
    Color(0xFFFF7A68), // 珊瑚
    Color(0xFF6E97FF), // 浅蓝
    Color(0xFF38BDF8), // 天蓝
  ];
}

class _PieSlice {
  const _PieSlice({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

/// 环形图描边宽度（绘制与命中检测共用）。
const double _kDonutStroke = 19.0;

/// 支出构成环形图：渐进入场 + 圆头分段留缝 + 点选高亮 + 中心读数。
class _DonutSection extends StatefulWidget {
  const _DonutSection({required this.slices, required this.total});

  final List<_PieSlice> slices;
  final double total;

  @override
  State<_DonutSection> createState() => _DonutSectionState();
}

class _DonutSectionState extends State<_DonutSection> {
  static const double _chartSize = 168;

  /// 命中检测基准框（必须是 GestureDetector 自身，State.context 拿到的是
  /// 整个「图表+图例」区块，坐标基准会错位）。
  final GlobalKey _chartKey = GlobalKey();

  /// 当前选中的分段（null = 总览态，中心显示本月支出合计）。
  int? _selected;

  double get _denominator => widget.total <= 0 ? 1 : widget.total;

  void _toggle(int index) {
    setState(() {
      _selected = _selected == index ? null : index;
    });
  }

  /// 命中检测：角度 + 半径环带 → 分段下标；点空白处取消选中。
  void _onTapUp(TapUpDetails details) {
    final box = _chartKey.currentContext!.findRenderObject()! as RenderBox;
    final size = box.size;
    final local = details.localPosition;
    final dx = local.dx - size.width / 2;
    final dy = local.dy - size.height / 2;
    final r = math.sqrt(dx * dx + dy * dy);
    final ringR = (math.min(size.width, size.height) - _kDonutStroke) / 2 - 2;
    const band = _kDonutStroke / 2 + 6;
    int? hit;
    if (r >= ringR - band && r <= ringR + band) {
      var angle = math.atan2(dy, dx) + math.pi / 2;
      while (angle < 0) {
        angle += 2 * math.pi;
      }
      var acc = 0.0;
      for (var i = 0; i < widget.slices.length; i++) {
        final sweep =
            widget.slices[i].value / _denominator * 2 * math.pi;
        if (angle >= acc && angle < acc + sweep) {
          hit = i;
          break;
        }
        acc += sweep;
      }
    }
    if (hit == null || _selected == hit) {
      setState(() => _selected = null);
    } else {
      setState(() => _selected = hit);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final trackColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF0F2F6);
    final mutedColor = isDark ? Colors.white54 : const Color(0xFF98A2B3);
    final primaryText = isDark ? Colors.white : const Color(0xFF1F2733);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 750),
      curve: Curves.easeOutCubic,
      builder: (context, progress, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Center(
            child: SizedBox(
              width: _chartSize,
              height: _chartSize,
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: GestureDetector(
                      key: _chartKey,
                      behavior: HitTestBehavior.opaque,
                      onTapUp: _onTapUp,
                      child: CustomPaint(
                        painter: _DonutPainter(
                          widget.slices,
                          total: _denominator,
                          progress: progress,
                          selected: _selected,
                          trackColor: trackColor,
                        ),
                      ),
                    ),
                  ),
                  // 中心读数：总览态显示合计，选中态显示该分类明细
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          _selected == null
                              ? '本月支出'
                              : widget.slices[_selected!].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: _selected == null
                                ? mutedColor
                                : widget.slices[_selected!].color,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            Fmt.money(
                              _selected == null
                                  ? widget.total
                                  : widget.slices[_selected!].value,
                            ),
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _centerPercent(),
                          style: TextStyle(fontSize: 11, color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 图例：点行同 segmented 联动，行内带迷你占比条
          for (var i = 0; i < widget.slices.length; i++)
            _legendRow(context, i, isDark, trackColor),
        ],
      ),
    );
  }

  String _centerPercent() {
    if (_selected == null) {
      return '${widget.slices.length} 个分类';
    }
    final slice = widget.slices[_selected!];
    final pct = slice.value / _denominator * 100;
    return '占支出 ${pct.toStringAsFixed(1)}%';
  }

  Widget _legendRow(
    BuildContext context,
    int index,
    bool isDark,
    Color trackColor,
  ) {
    final slice = widget.slices[index];
    final selected = _selected == index;
    final dimmed = _selected != null && !selected;
    final nameColor = isDark ? Colors.white70 : const Color(0xFF5B6472);
    final pct = (slice.value / _denominator).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _toggle(index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primary.withValues(alpha: isDark ? 0.12 : 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: <Widget>[
              Opacity(
                opacity: dimmed ? 0.45 : 1,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: slice.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                flex: 5,
                child: Text(
                  slice.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: dimmed
                        ? nameColor.withValues(alpha: 0.55)
                        : nameColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 4,
                child: Opacity(
                  opacity: dimmed ? 0.45 : 1,
                  child: Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: trackColor,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: math.max(pct, 0.02),
                      child: Container(
                        decoration: BoxDecoration(
                          color: slice.color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 42,
                child: Text(
                  '${(pct * 100).toStringAsFixed(1)}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: dimmed
                        ? nameColor.withValues(alpha: 0.55)
                        : (isDark ? Colors.white : const Color(0xFF3A4353)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 环形图绘制：底轨 + 顺序渐入的圆头分段（选中段加粗，未选中段减淡）。
class _DonutPainter extends CustomPainter {
  _DonutPainter(
    this.slices, {
    required this.total,
    required this.progress,
    required this.selected,
    required this.trackColor,
  });

  final List<_PieSlice> slices;
  final double total;
  final double progress;
  final int? selected;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final radius =
        (math.min(size.width, size.height) - _kDonutStroke) / 2 - 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 底轨：分段间的留缝露出圆头底轨，现代分段环观感
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _kDonutStroke
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    final sweepLimit = progress * 2 * math.pi;
    var drawn = 0.0;
    var startAngle = -math.pi / 2;
    for (var i = 0; i < slices.length; i++) {
      final full = slices[i].value / total * 2 * math.pi;
      final visible = (sweepLimit - drawn).clamp(0.0, full);
      if (visible > 0.001) {
        // 分段间留缝；极小分段不缝，避免小分类消失
        final gap = full >= 0.10 ? 0.05 : 0.0;
        final capGap = math.min(gap, visible / 2);
        final dimmed = selected != null && selected != i;
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = selected == i ? _kDonutStroke + 4 : _kDonutStroke
          ..color =
              slices[i].color.withValues(alpha: dimmed ? 0.30 : 1.0);
        canvas.drawArc(rect, startAngle + capGap / 2,
            math.max(visible - capGap, 0.0001), false, paint);
      }
      drawn += full;
      startAngle += full;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.total != total ||
      oldDelegate.progress != progress ||
      oldDelegate.selected != selected ||
      oldDelegate.trackColor != trackColor;
}
