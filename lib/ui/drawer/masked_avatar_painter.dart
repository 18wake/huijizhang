import 'package:flutter/material.dart';

/// 抽屉用户头像插画：可爱的卡通人物（戴口罩），纯 Canvas 绘制、零图片资源。
class MaskedAvatarPainter extends CustomPainter {
  MaskedAvatarPainter({required this.isDark});

  final bool isDark;

  /// 逻辑画布基准尺寸 100×100
  static const double _base = 100;

  Color get _bg => isDark ? const Color(0xFF24344A) : const Color(0xFFDCEBFF);
  Color get _bgLight =>
      isDark ? const Color(0xFF2E4260) : const Color(0xFFC7DDFB);
  Color get _cloth => isDark ? const Color(0xFF3E5C86) : const Color(0xFF8AB4F8);
  Color get _hair => isDark ? const Color(0xFF2A3440) : const Color(0xFF4A5568);
  Color get _mask => isDark ? const Color(0xFF4E7CC0) : const Color(0xFF7FB2FF);
  Color get _maskLight =>
      isDark ? const Color(0xFF6A97DA) : const Color(0xFFA9CBFF);
  Color get _skin => isDark ? const Color(0xFFE8C0A3) : const Color(0xFFFFD9C2);
  Color get _eye => isDark ? const Color(0xFF1B222C) : const Color(0xFF3A4353);

  /// 半透明腮红（避免 withOpacity 弃用 API）
  Color get _blushSoft =>
      isDark ? const Color(0x80C98D8D) : const Color(0x80F2B8B5);

  Paint _fill(Color color) => Paint()
    ..style = PaintingStyle.fill
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _base, size.height / _base);

    // 背景圆
    canvas.drawCircle(const Offset(50, 50), 50, _fill(_bg));
    canvas.drawCircle(const Offset(72, 26), 18, _fill(_bgLight));

    // 肩膀 / 衣领
    final shoulder = RRect.fromRectAndRadius(
      const Rect.fromLTWH(20, 76, 60, 30),
      const Radius.circular(18),
    );
    canvas.drawRRect(shoulder, _fill(_cloth));

    // 耳朵
    canvas.drawCircle(const Offset(23, 48), 8, _fill(_skin));
    canvas.drawCircle(const Offset(77, 48), 8, _fill(_skin));

    // 头发（后层）
    canvas.drawCircle(const Offset(50, 42), 29, _fill(_hair));

    // 脸
    canvas.drawCircle(const Offset(50, 47), 25, _fill(_skin));

    // 刘海
    final bangs = Path()
      ..moveTo(26, 38)
      ..quadraticBezierTo(34, 18, 50, 18)
      ..quadraticBezierTo(66, 18, 74, 38)
      ..quadraticBezierTo(62, 30, 50, 31)
      ..quadraticBezierTo(38, 30, 26, 38)
      ..close();
    canvas.drawPath(bangs, _fill(_hair));

    // 眉毛
    final brow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = _hair;
    canvas.drawLine(const Offset(34, 38), const Offset(43, 36.5), brow);
    canvas.drawLine(const Offset(57, 36.5), const Offset(66, 38), brow);

    // 眼睛（带高光）
    for (final cx in <double>[39, 61]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 46), width: 5.4, height: 7),
        _fill(_eye),
      );
      canvas.drawCircle(Offset(cx + 1.2, 44.4), 1.3, _fill(Colors.white));
    }

    // 腮红
    canvas.drawCircle(const Offset(32, 52), 4.6, _fill(_blushSoft));
    canvas.drawCircle(const Offset(68, 52), 4.6, _fill(_blushSoft));

    // 口罩
    final maskRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(31, 54, 38, 21),
      const Radius.circular(8),
    );
    canvas.drawRRect(maskRect, _fill(_mask));
    // 口罩褶皱
    final fold = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = _maskLight;
    canvas.drawLine(const Offset(33, 61), const Offset(67, 61), fold);
    canvas.drawLine(const Offset(33, 67), const Offset(67, 67), fold);
    // 耳挂
    final strap = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = _maskLight;
    canvas.drawLine(const Offset(31, 58), const Offset(22, 52), strap);
    canvas.drawLine(const Offset(69, 58), const Offset(78, 52), strap);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MaskedAvatarPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
