import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/ui/settings/record_log_page.dart';

void main() {
  test('跨年、乱序、同毫秒、多行与文件截断', () {
    final entries = RecordLogEntry.diagnostics(
        '残行\n[12-31 23:59:59.999] 旧\n补充\n[01-01 00:00:00.001] 新\n'
        '[01-01 00:00:00.001] 最新\n[12-31 23:58:00.000] 更早\n',
        now: DateTime(2026, 1, 1));
    expect(entries.map((e) => e.message), ['最新', '新', '旧\n补充', '更早', '残行']);
    expect(entries[2].time, DateTime(2025, 12, 31, 23, 59, 59, 999));
    expect(entries.first.time, DateTime(2026, 1, 1, 0, 0, 0, 1));
    expect(entries.where((e) => e.matches(null, 1438, 1439)).length, 2);
    expect(entries.where((e) => e.matches(DateTime(2026), 0, null)).length, 2);
  });

  testWidgets('跳过记录按事件时间倒序，选分钟、重置、选日期、取消清空', (tester) async {
    final rows = RecordLogEntry.skipped([
      for (final t in [
        DateTime(2026, 1, 1, 9, 5),
        DateTime(2026, 1, 2, 9, 6, 59, 999)
      ])
        {'time': t.millisecondsSinceEpoch, 'reason': '记录${t.day}'}
    ]);
    var cleared = false;
    await tester.pumpWidget(MaterialApp(
        home: RecordLogPage(
            title: '跳过记录',
            entries: rows,
            clear: () async {
              cleared = true;
            },
            hint: '提示')));
    expect(tester.getTopLeft(find.text('记录2')).dy,
        lessThan(tester.getTopLeft(find.text('记录1')).dy));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('选择时间');
    await tap('确定');
    expect(find.text('记录2'), findsOneWidget);
    expect(find.text('记录1'), findsNothing);
    await tap('重置');
    await tap('全部日期');
    await tap('2026-01-01');
    expect(find.text('记录2'), findsNothing);
    expect(find.text('记录1'), findsOneWidget);
    await tester.tap(find.byTooltip('清空全部'));
    await tester.pumpAndSettle();
    await tap('取消');
    expect(cleared, isFalse);
  });
}
