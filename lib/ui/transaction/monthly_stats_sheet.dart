import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../state/home_controller.dart';

/// 月度统计弹窗：收支概览（四项等分）+ 支出构成扇形统计图（本地计算）。
Future<void> showMonthlyStatsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => const _MonthlyStatsSheet(),
  );
}

class _MonthlyStatsSheet extends StatelessWidget {
  const _MonthlyStatsSheet();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = context.watch<HomeController>();

    // 扇形图数据：前 5 个分类 + 「其他」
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
            color: const Color(0xFFB0B8C4),
          ));
        }
      }
    }
    final double total = controller.monthExpense;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF171C24) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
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
          Row(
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
          const SizedBox(height: 22),
          Divider(
            height: 1,
            color: isDark ? Colors.white10 : const Color(0xFFEDF0F4),
          ),
          const SizedBox(height: 18),
          // 底部：扇形统计图 + 图例
          if (slices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                '本月暂无支出记录，无法生成扇形统计图',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
                ),
              ),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                // 扇形统计图
                SizedBox(
                  width: 132,
                  height: 132,
                  child: CustomPaint(
                    painter: _PieChartPainter(
                      slices,
                      total: total,
                      separatorColor:
                          isDark ? const Color(0xFF171C24) : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                // 图例
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final slice in slices)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: <Widget>[
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: slice.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  slice.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF5B6472),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${total <= 0 ? 0 : (slice.value / total * 100).toStringAsFixed(1)}%',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF3A4353),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
        ],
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

  static const List<Color> _palette = <Color>[
    Color(0xFF2F6BFF),
    Color(0xFF1FA971),
    Color(0xFFFF9F43),
    Color(0xFF9B59B6),
    Color(0xFF16A085),
    Color(0xFFE84393),
    Color(0xFF34495E),
    Color(0xFFF1C40F),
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

/// 扇形统计图（纯 Canvas 绘制，零第三方依赖）。
class _PieChartPainter extends CustomPainter {
  _PieChartPainter(
    this.slices, {
    required this.total,
    required this.separatorColor,
  });

  final List<_PieSlice> slices;
  final double total;
  final Color separatorColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double radius =
        math.min(size.width, size.height) / 2 - 2;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final Rect rect = Rect.fromCircle(center: center, radius: radius);
    final double denominator = total <= 0 ? 1 : total;

    double startAngle = -math.pi / 2; // 从 12 点方向开始
    final Paint fill = Paint()..style = PaintingStyle.fill;
    final Paint separator = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = separatorColor;

    for (final slice in slices) {
      final double sweep = slice.value / denominator * 2 * math.pi;
      fill.color = slice.color;
      canvas.drawArc(rect, startAngle, sweep, true, fill);
      canvas.drawArc(rect, startAngle, sweep, true, separator);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) =>
      oldDelegate.slices != slices ||
      oldDelegate.total != total ||
      oldDelegate.separatorColor != separatorColor;
}
