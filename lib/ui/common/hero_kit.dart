import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// 预算页沉淀的设计语言（miuix / HyperOS 风格），全应用共用：
///
/// - [HeroCard]：渐变 Hero 卡（品牌蓝 / 超支红 / 存钱绿），彩色柔投影；
/// - [AnimatedSegmentedControl]：月/年、收支类型等分段切换（AnimatedAlign 滑块，
///   修复旧实现「切回第一项滑块消失」）；
/// - [AnimatedProgressBar]：入场动画 + 渐变圆头进度条；
/// - [DonutRingPainter]：进度环（270° 起点顺时针，封顶 100%）；
/// - [IconTile]：分类图标灰色底座（列表 / 卡片通用）；
/// - [SectionHeader]：分区标题 + 数量徽章 + 右侧动作；
/// - [DotLabel]：彩色圆点 + 文案（渐变卡上的收支标识）。

/// 品牌渐变色板。
abstract final class HeroPalette {
  /// 品牌蓝（默认 Hero）。
  static const List<Color> blue = <Color>[Color(0xFF2F6BFF), Color(0xFF6E97FF)];

  /// 超支 / 危险红。
  static const List<Color> red = <Color>[Color(0xFFE5484D), Color(0xFFFF7A68)];

  /// 达成 / 存钱绿。
  static const List<Color> green = <Color>[
    Color(0xFF1FA971),
    Color(0xFF4ED4A5)
  ];

  /// 主色投影（配合 HeroCard）。
  static Color shadow(Color base) => base.withValues(alpha: 0.25);
}

/// 渐变 Hero 卡：品牌蓝为默认，可传 [colors] 换红 / 绿。
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    this.colors,
    this.padding = const EdgeInsets.all(20),
    this.radius = 22,
    this.onTap,
    required this.child,
  });

  final List<Color>? colors;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final list = colors ??
        (Theme.of(context).brightness == Brightness.dark
            ? const [Color(0xFF192D65), Color(0xFF253C77)]
            : const [Color(0xFF1944D7), Color(0xFF2451D8)]);
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: list,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: HeroPalette.shadow(list.first),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
    if (onTap == null) {
      return body;
    }
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: body,
    );
  }
}

/// 分段切换：滑块动画 + 选中态正确按索引判断（不与文案比较）。
class AnimatedSegmentedControl extends StatelessWidget {
  const AnimatedSegmentedControl({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.height = 44,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E242E) : const Color(0xFFF0F2F6),
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Stack(
        children: <Widget>[
          AnimatedAlign(
            alignment: labels.length <= 1
                ? Alignment.center
                : Alignment(-1 + 2 * index / (labels.length - 1), 0),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / labels.length,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF2E3742) : Colors.white,
                  borderRadius: BorderRadius.circular(height / 2 - 4),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: <Widget>[
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    onTap: () => onChanged(i),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(i),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: (Theme.of(context).textTheme.bodyMedium ??
                                  const TextStyle())
                              .copyWith(
                            fontSize: 14,
                            fontWeight:
                                i == index ? FontWeight.w600 : FontWeight.w400,
                            color: i == index
                                ? (isDark
                                    ? Colors.white
                                    : const Color(0xFF1F2733))
                                : (isDark
                                    ? Colors.white54
                                    : const Color(0xFF98A2B3)),
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 动画进度条：入场 450ms easeOutCubic，渐变圆头，超支/达成换色。
class AnimatedProgressBar extends StatelessWidget {
  const AnimatedProgressBar({
    super.key,
    required this.ratio,
    this.color,
    this.height = 6,
    this.track,
  });

  /// 0.0 ~ 1.0+（内部钳 0~1）。
  final double ratio;
  final Color? color;
  final double height;
  final Color? track;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = color ?? AppTheme.primary;
    final trackColor = track ??
        (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : const Color(0xFFF0F2F5));
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: ratio.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => Container(
        height: height,
        decoration: BoxDecoration(
          color: trackColor,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: value,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(height / 2),
                gradient: LinearGradient(
                  colors: <Color>[accent, accent.withValues(alpha: 0.72)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 环形进度：底圈 + 前景弧（270° 起点，顺时针），进度封顶 100%。
class DonutRingPainter extends CustomPainter {
  const DonutRingPainter({
    required this.ratio,
    required this.color,
    required this.track,
    this.stroke = 9.0,
  });

  final double ratio;
  final Color color;
  final Color track;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);
    final sweep = 2 * math.pi * ratio.clamp(0.0, 1.0);
    if (sweep > 0) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas.drawArc(rect, -math.pi / 2, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant DonutRingPainter old) =>
      old.ratio != ratio || old.color != color || old.track != track;
}

/// 分类图标灰色底座（圆角方形），列表 / 卡片通用。
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.child,
    this.size = 42,
    this.radius = 12,
  });

  final Widget child;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.iconBackground(isDark),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Center(child: child),
    );
  }
}

/// 分区标题 + 数量徽章 + 右侧动作。
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final int? count;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Row(
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        if (count != null) ...<Widget>[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: primary,
              ),
            ),
          ),
        ],
        const Spacer(),
        if (actionLabel != null)
          Semantics(
            button: true,
            onTap: onAction,
            child: GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(Icons.add_circle_outline, size: 16, color: primary),
                    const SizedBox(width: 4),
                    Text(
                      actionLabel!,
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
      ],
    );
  }
}

/// 彩色圆点 + 文案（渐变卡上的收支标识）。
class DotLabel extends StatelessWidget {
  const DotLabel({
    super.key,
    required this.label,
    required this.color,
    this.textColor,
  });

  final String label;
  final Color color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: textColor ?? Colors.white70),
        ),
      ],
    );
  }
}
