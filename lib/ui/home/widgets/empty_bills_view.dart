import 'package:flutter/material.dart';

import 'polar_bear_painter.dart';

/// 空状态：淡雅治愈系手绘插画（北极熊坐在冰块上钓鱼）+
/// 主标题「本月还没有账单哦」+ 副标题（说明如何切换月份）。
class EmptyBillsView extends StatelessWidget {
  const EmptyBillsView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 130),
      children: <Widget>[
        const SizedBox(height: 20),
        Center(
          child: CustomPaint(
            size: const Size(288, 196),
            painter: PolarBearPainter(isDark: isDark),
          ),
        ),
        const SizedBox(height: 30),
        Text(
          '本月还没有账单哦',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF3A4353),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '此页面只显示当前月份的账单\n点击顶部可以切换到其它月份查看',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            height: 1.8,
            color: isDark ? Colors.white54 : const Color(0xFF98A2B3),
          ),
        ),
      ],
    );
  }
}
