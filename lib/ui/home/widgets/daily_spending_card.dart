import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';
import '../../../state/home_controller.dart';
import '../../calendar/calendar_ledger_page.dart';
import '../home_palette.dart';

class DailySpendingCard extends StatelessWidget {
  const DailySpendingCard({super.key, required this.controller});

  final HomeController controller;

  @override
  Widget build(BuildContext context) {
    final month = controller.month;
    final today = DateUtils.dateOnly(DateTime.now());
    final days = List<double>.filled(
        DateUtils.getDaysInMonth(month.year, month.month), 0);
    for (final section in controller.sections) {
      if (DateUtils.isSameMonth(section.day, month)) {
        days[section.day.day - 1] = section.expense;
      }
    }
    final elapsed = DateTime(month.year, month.month).isAfter(today)
        ? 0
        : (DateUtils.isSameMonth(month, today) ? today.day : days.length);
    final peak = days.fold<double>(0, math.max);
    final latest =
        math.max(elapsed, days.lastIndexWhere((amount) => amount > 0) + 1);
    final scheme = Theme.of(context).colorScheme;
    final label = peak > 0 && latest > 0
        ? '$latest日 ${Fmt.money(days[latest - 1])}'
        : '本月暂无支出';

    return InkWell(
      onTap: () => _showDetails(context, month, days, latest),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
        child: Column(children: [
          Row(children: [
            Expanded(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('每日消费明细',
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)))),
            const SizedBox(width: 5),
            Expanded(
                child: Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        color: HomePalette.accent(context), fontSize: 12))),
            Icon(Icons.chevron_right, size: 17, color: scheme.onSurfaceVariant),
          ]),
          const SizedBox(height: 12),
          Expanded(
              child: Row(children: [
            SizedBox(
                width: 38,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(Fmt.money(peak),
                            style: TextStyle(
                                fontSize: 10, color: scheme.onSurfaceVariant))),
                    Text('¥0',
                        style: TextStyle(
                            fontSize: 10, color: scheme.onSurfaceVariant)),
                  ],
                )),
            const SizedBox(width: 6),
            Expanded(
                child: Semantics(
              label: '当月每日支出柱形图，点击查看明细',
              image: true,
              child: CustomPaint(
                size: Size.infinite,
                painter: _DailyBars(days, latest, peak,
                    HomePalette.accent(context), HomePalette.border(context)),
              ),
            )),
          ])),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: LayoutBuilder(builder: (context, constraints) {
              final compact = constraints.maxWidth <
                  17 * MediaQuery.textScalerOf(context).scale(10);
              final labels = compact
                  ? [1, 10, 20, days.length]
                  : [1, 5, 10, 15, 20, 25, days.length];
              return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final day in labels)
                      Text(day == days.length ? '$day日' : '$day',
                          style: TextStyle(
                              fontSize: 10, color: scheme.onSurfaceVariant)),
                  ]);
            }),
          ),
        ]),
      ),
    );
  }

  Future<void> _showDetails(BuildContext context, DateTime month,
      List<double> days, int lastDay) async {
    final selected = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => Column(children: [
        ListTile(title: const Text('每日消费'), subtitle: Text(Fmt.monthCN(month))),
        Expanded(
            child: lastDay == 0
                ? const Center(child: Text('本月暂无支出'))
                : ListView.builder(
                    itemCount: lastDay,
                    itemBuilder: (context, index) {
                      final day = lastDay - index;
                      return ListTile(
                        title: Text('${month.month}月$day日'),
                        trailing: Text(Fmt.money(days[day - 1])),
                        onTap: () => Navigator.of(sheetContext)
                            .pop(DateTime(month.year, month.month, day)),
                      );
                    },
                  )),
      ]),
    );
    if (selected != null && context.mounted) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CalendarLedgerPage(initialDate: selected),
      ));
    }
  }
}

class _DailyBars extends CustomPainter {
  const _DailyBars(
      this.days, this.latest, this.peak, this.color, this.gridColor);

  final List<double> days;
  final int latest;
  final double peak;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = gridColor;
    for (final y in [0.5, size.height / 2, size.height - .5]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final step = size.width / days.length;
    final bar = Paint();
    for (var i = 0; i < latest; i++) {
      final amount = days[i];
      final height =
          amount == 0 ? 2.0 : math.max(3.0, (size.height - 1) * amount / peak);
      bar.color = amount == 0
          ? gridColor
          : color.withValues(alpha: i + 1 == latest ? 1 : .65);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(i * step + step * .13, size.height - height,
                step * .74, height),
            const Radius.circular(2),
          ),
          bar);
    }
  }

  @override
  bool shouldRepaint(covariant _DailyBars oldDelegate) =>
      latest != oldDelegate.latest ||
      peak != oldDelegate.peak ||
      color != oldDelegate.color ||
      gridColor != oldDelegate.gridColor ||
      !listEquals(days, oldDelegate.days);
}
