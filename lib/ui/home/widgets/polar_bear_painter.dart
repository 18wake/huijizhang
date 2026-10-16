import 'package:flutter/material.dart';

/// 空状态插画：北极熊坐在冰块上钓鱼（纯 Canvas 手绘风，零图片资源）。
///
/// 淡蓝灰底色 + 水面 + 冰块 + 圆润北极熊 + 鱼竿鱼线 + 小鱼，
/// 明暗主题分别配色，治愈系、轻量。
class PolarBearPainter extends CustomPainter {
  PolarBearPainter({required this.isDark});

  final bool isDark;

  /// 逻辑画布基准尺寸（按宽度等比缩放绘制）
  static const double _baseW = 288;
  static const double _baseH = 196;

  @override
  void paint(Canvas canvas, Size size) {
    // 横向 / 纵向分别按画布实际尺寸缩放，保证插画在任意尺寸下不变形。
    canvas.save();
    canvas.scale(size.width / _baseW, size.height / _baseH);

    _paintBackground(canvas);
    _paintSnow(canvas);
    _paintWater(canvas);
    _paintIce(canvas);
    _paintBear(canvas);
    _paintFishing(canvas);
    _paintFish(canvas);

    canvas.restore();
  }

  // ---------------------------------------------------------------- 颜色
  Color get _bg => isDark ? const Color(0xFF1B2530) : const Color(0xFFE8F1F8);
  Color get _water => isDark ? const Color(0xFF22303C) : const Color(0xFFCFE4F2);
  Color get _waterLine =>
      isDark ? const Color(0xFF33454F) : const Color(0xFFB7D7EA);
  Color get _ice => isDark ? const Color(0xFF38434E) : Colors.white;
  Color get _iceShadow =>
      isDark ? const Color(0xFF2C3640) : const Color(0xFFDCEAF4);
  Color get _fur => isDark ? const Color(0xFFD7DEE5) : const Color(0xFFFDFDFD);
  Color get _furShade =>
      isDark ? const Color(0xFFBFC9D2) : const Color(0xFFEAF0F5);
  Color get _dark => isDark ? const Color(0xFF2A3440) : const Color(0xFF4A5568);
  Color get _pink => isDark ? const Color(0xFFC98D8D) : const Color(0xFFF2C6C2);

  /// 半透明腮红（避免 withOpacity 弃用 API）
  Color get _pinkSoft =>
      isDark ? const Color(0x8CC98D8D) : const Color(0x8CF2C6C2);
  Color get _rod => isDark ? const Color(0xFFB08A5A) : const Color(0xFFB07D4A);
  Color get _fishColor =>
      isDark ? const Color(0xFF4E6B7D) : const Color(0xFF9CC6DE);

  Paint _fill(Color color) => Paint()
    ..style = PaintingStyle.fill
    ..color = color;

  Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..color = color;

  // ---------------------------------------------------------------- 背景
  void _paintBackground(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 0, _baseW, _baseH);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(24)),
      _fill(_bg),
    );
    // 右上角淡淡的暖光（太阳）
    canvas.drawCircle(
      const Offset(236, 42),
      20,
      _fill(isDark ? const Color(0xFF2A3644) : const Color(0xFFFFF3D6)),
    );
  }

  void _paintSnow(Canvas canvas) {
    final paint = _fill(isDark ? Colors.white24 : Colors.white);
    const points = <Offset>[
      Offset(36, 34),
      Offset(64, 22),
      Offset(186, 26),
      Offset(212, 60),
      Offset(30, 92),
      Offset(258, 110),
      Offset(168, 14),
    ];
    for (final point in points) {
      canvas.drawCircle(point, 2.4, paint);
    }
  }

  // ---------------------------------------------------------------- 水面
  void _paintWater(Canvas canvas) {
    const rect = Rect.fromLTWH(0, 150, _baseW, 46);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        rect,
        bottomLeft: const Radius.circular(24),
        bottomRight: const Radius.circular(24),
      ),
      _fill(_water),
    );
    final line = _stroke(_waterLine, 2);
    for (final y in <double>[162, 176]) {
      final path = Path()
        ..moveTo(18, y)
        ..quadraticBezierTo(48, y - 6, 78, y)
        ..quadraticBezierTo(108, y + 6, 138, y);
      canvas.drawPath(path, line);
    }
    final path = Path()
      ..moveTo(170, 168)
      ..quadraticBezierTo(200, 162, 232, 168)
      ..quadraticBezierTo(252, 172, 270, 168);
    canvas.drawPath(path, line);
  }

  // ---------------------------------------------------------------- 冰块
  void _paintIce(Canvas canvas) {
    // 冰块投影
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(72, 138, 150, 22),
        const Radius.circular(10),
      ),
      _fill(_iceShadow),
    );
    // 冰块本体
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(68, 128, 158, 22),
        const Radius.circular(10),
      ),
      _fill(_ice),
    );
    // 冰面高光
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(80, 132, 60, 5),
        const Radius.circular(3),
      ),
      _fill(_iceShadow),
    );
  }

  // ---------------------------------------------------------------- 北极熊
  void _paintBear(Canvas canvas) {
    // 身体
    canvas.save();
    canvas.translate(146, 108);
    canvas.rotate(-0.06);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 86, height: 66),
      _fill(_fur),
    );
    canvas.restore();

    // 肚皮
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(146, 116), width: 52, height: 42),
      _fill(_furShade),
    );

    // 手臂（左臂抬起握鱼竿）
    _limb(canvas, const Offset(110, 104), -0.55, 20, 40);
    _limb(canvas, const Offset(184, 106), 0.5, 20, 38);

    // 脚掌
    for (final cx in <double>[118, 174]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 136), width: 30, height: 16),
        _fill(_fur),
      );
      canvas.drawCircle(Offset(cx, 138), 4.2, _fill(_pink));
    }

    // 耳朵（画在头之前，露出上半部分）
    for (final cx in <double>[120, 172]) {
      canvas.drawCircle(Offset(cx, 40), 11, _fill(_fur));
      canvas.drawCircle(Offset(cx, 41), 5, _fill(_pink));
    }

    // 头
    canvas.drawCircle(const Offset(146, 66), 31, _fill(_fur));

    // 眼睛
    canvas.drawCircle(const Offset(134, 64), 3.4, _fill(_dark));
    canvas.drawCircle(const Offset(158, 64), 3.4, _fill(_dark));
    canvas.drawCircle(const Offset(135, 62.6), 1.1, _fill(Colors.white));
    canvas.drawCircle(const Offset(159, 62.6), 1.1, _fill(Colors.white));

    // 腮红
    canvas.drawCircle(const Offset(124, 76), 6, _fill(_pinkSoft));
    canvas.drawCircle(const Offset(168, 76), 6, _fill(_pinkSoft));

    // 口鼻区
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(146, 80), width: 28, height: 20),
      _fill(_furShade),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(146, 73), width: 9, height: 7),
      _fill(_dark),
    );
    // 微笑
    final smile = _stroke(_dark, 1.8)
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(139, 84)
      ..quadraticBezierTo(146, 90, 153, 84);
    canvas.drawPath(path, smile);
  }

  void _limb(Canvas canvas, Offset center, double angle, double w, double h) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      _fill(_fur),
    );
    canvas.restore();
  }

  // ---------------------------------------------------------------- 鱼竿鱼线
  void _paintFishing(Canvas canvas) {
    // 鱼竿：从左臂伸出
    canvas.drawLine(
      const Offset(104, 92),
      const Offset(48, 40),
      _stroke(_rod, 3.4),
    );
    // 鱼线：垂入水面
    final line = Path()
      ..moveTo(48, 40)
      ..quadraticBezierTo(34, 110, 62, 152);
    canvas.drawPath(line, _stroke(_waterLine, 1.4));
    // 浮漂
    canvas.drawCircle(const Offset(62, 150), 4.6, _fill(const Color(0xFFE5533D)));
    canvas.drawCircle(const Offset(62, 152.4), 3, _fill(Colors.white));
  }

  // ---------------------------------------------------------------- 小鱼
  void _paintFish(Canvas canvas) {
    canvas.save();
    canvas.translate(196, 172);
    canvas.rotate(-0.12);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 26, height: 13),
      _fill(_fishColor),
    );
    final tail = Path()
      ..moveTo(12, 0)
      ..lineTo(24, -8)
      ..lineTo(24, 8)
      ..close();
    canvas.drawPath(tail, _fill(_fishColor));
    canvas.drawCircle(const Offset(-7, -2.4), 1.6, _fill(_dark));
    canvas.restore();

    // 水花
    final splash = _stroke(_waterLine, 1.6);
    final path = Path()
      ..moveTo(150, 158)
      ..quadraticBezierTo(158, 150, 166, 158);
    canvas.drawPath(path, splash);
  }

  @override
  bool shouldRepaint(covariant PolarBearPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
