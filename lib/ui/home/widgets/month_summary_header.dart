import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';

class MonthSummaryHeader extends StatelessWidget {
  const MonthSummaryHeader(
      {super.key,
      required this.controller,
      this.padding = const EdgeInsets.symmetric(horizontal: 16)});
  final HomeController controller;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final month = controller.month;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final spend = List<double>.filled(days, 0);
    for (final day in controller.sections) {
      if (day.day.year == month.year && day.day.month == month.month) {
        spend[day.day.day - 1] = day.expense;
      }
    }
    return Padding(
        padding: padding,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          decoration: BoxDecoration(
              color: const Color(0xFF20372D),
              borderRadius: BorderRadius.circular(22)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.north_east_rounded,
                  size: 16, color: Color(0xFFD5EF94)),
              SizedBox(width: 5),
              Text('本月支出',
                  style: TextStyle(color: Color(0xFFE3ECE2), fontSize: 14)),
            ]),
            const SizedBox(height: 5),
            FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(Fmt.money(controller.monthExpense),
                    style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                        fontSize: 38,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.5,
                        color: Colors.white))),
            const SizedBox(height: 13),
            Semantics(
                label: '当月每日支出分布',
                image: true,
                child: SizedBox(
                    width: double.infinity,
                    height: 26,
                    child: CustomPaint(painter: _DailyBars(spend)))),
            const SizedBox(height: 4),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('1日', style: _axis),
              Text('$days日', style: _axis)
            ]),
            const Divider(color: Color(0xFF4B6054), height: 18),
            Row(children: [
              Expanded(child: _Metric('收入', Fmt.money(controller.monthIncome))),
              const SizedBox(width: 16),
              Expanded(
                  child: _Metric('结余', Fmt.money(controller.monthBalance))),
            ]),
          ]),
        ));
  }

  static const _axis = TextStyle(color: Color(0xFFC1CEC1), fontSize: 10);
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(color: Color(0xFFD1DBD0), fontSize: 12)),
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()]))),
      ]);
}

class _DailyBars extends CustomPainter {
  const _DailyBars(this.days);
  final List<double> days;
  @override
  void paint(Canvas canvas, Size size) {
    final peak = days.fold<double>(0, math.max);
    final step = size.width / days.length;
    final paint = Paint();
    for (var i = 0; i < days.length; i++) {
      final height =
          days[i] == 0 ? 1.5 : math.max(3.0, size.height * days[i] / peak);
      paint.color =
          days[i] == 0 ? const Color(0xFF698172) : const Color(0xFFCEE997);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(i * step, size.height - height, step * .72, height),
              const Radius.circular(2)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_DailyBars oldDelegate) =>
      !listEquals(oldDelegate.days, days);
}
