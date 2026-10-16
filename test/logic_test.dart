import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/core/utils/formatters.dart';
import 'package:huijizhang/data/models/periodic_bill.dart';
import 'package:huijizhang/data/models/savings_plan.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/state/home_controller.dart';

/// 纯 Dart 逻辑测试：不依赖设备、不依赖原生插件，`flutter test` 直接运行。
///
/// 覆盖：金额/日期格式化、主页按日倒序分组与小计、周期账单顺延、
/// 存钱计划进度、模型与分类映射。
Transaction _tx({
  required DateTime billTime,
  double amount = 10,
  int type = TxType.expense,
  String icon = 'restaurant',
  String name = '餐饮',
  String? note,
}) =>
    Transaction(
      amount: amount,
      type: type,
      categoryIcon: icon,
      categoryName: name,
      note: note,
      billTime: billTime,
      accountBookId: 1,
    );

void main() {
  group('Fmt 金额 / 日期格式化', () {
    test('money 千分位与两位小数', () {
      expect(Fmt.money(1234.5), '¥1,234.50');
      expect(Fmt.money(0), '¥0.00');
      expect(Fmt.money(1000000), '¥1,000,000.00');
      expect(Fmt.money(12.5, symbol: false), '12.50');
      expect(Fmt.money(-8), '-¥8.00');
    });

    test('signed 支出带负号、收入带正号、转账无符号', () {
      expect(Fmt.signed(TxType.expense, 12), '-¥12.00');
      expect(Fmt.signed(TxType.income, 12), '+¥12.00');
      expect(Fmt.signed(TxType.transfer, 12), '¥12.00');
    });

    test('month 输出 2026-10 形式', () {
      expect(Fmt.month(DateTime(2026, 10)), '2026-10');
      expect(Fmt.month(DateTime(2026, 1)), '2026-01');
    });

    test('dayLabel 今天 / 昨天 / 同年 / 跨年', () {
      final now = DateTime(2026, 10, 18, 9, 30);
      expect(Fmt.dayLabel(DateTime(2026, 10, 18), now: now), '今天');
      expect(Fmt.dayLabel(DateTime(2026, 10, 17), now: now), '昨天');
      expect(Fmt.dayLabel(DateTime(2026, 10, 14), now: now), '10月14日');
      expect(Fmt.dayLabel(DateTime(2025, 12, 3), now: now), '2025年12月3日');
    });

    test('ymd / hm 补零', () {
      expect(Fmt.ymd(DateTime(2026, 10, 5)), '2026-10-05');
      expect(Fmt.hm(DateTime(2026, 10, 5, 9, 6)), '09:06');
    });
  });

  group('HomeController.groupByDay 主页分组逻辑', () {
    test('按日期倒序分组，日小计只统计支出/收入（转账不计）', () {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final lastWeek = today.subtract(const Duration(days: 7));

      // 输入已按 bill_time 倒序（仓储查询保证）
      final rows = <Transaction>[
        _tx(billTime: today.add(const Duration(hours: 12)), amount: 30),
        _tx(
          billTime: today.add(const Duration(hours: 8)),
          amount: 100,
          type: TxType.income,
          icon: 'salary',
          name: '工资',
        ),
        _tx(billTime: yesterday.add(const Duration(hours: 21)), amount: 20),
        _tx(
          billTime: yesterday.add(const Duration(hours: 9)),
          amount: 55,
          type: TxType.transfer,
          icon: 'transfer',
          name: '转账',
        ),
        _tx(billTime: lastWeek.add(const Duration(hours: 10)), amount: 7.5),
      ];

      final sections = HomeController.groupByDay(rows);

      expect(sections.length, 3);

      // 最近的花费在最上面
      expect(sections[0].label, '今天');
      expect(sections[0].items.length, 2);
      expect(sections[0].expense, 30);
      expect(sections[0].income, 100);
      expect(sections[0].balance, 70);

      expect(sections[1].label, '昨天');
      expect(sections[1].expense, 20);
      expect(sections[1].income, 0, reason: '转账不计入收入');

      expect(sections[2].day, lastWeek);
      expect(sections[2].items.single.amount, 7.5);
    });

    test('空数据返回空列表', () {
      expect(HomeController.groupByDay(const <Transaction>[]), isEmpty);
    });
  });

  group('PeriodicBill.computeNextRunDate 周期顺延', () {
    PeriodicBill plan({
      required DateTime nextRunDate,
      String frequency = 'monthly',
      int intervalCount = 1,
      int? anchorDay,
    }) =>
        PeriodicBill(
          name: '房租',
          amount: 2000,
          categoryIcon: 'home',
          categoryName: '居住',
          accountBookId: 1,
          frequency: frequency,
          intervalCount: intervalCount,
          anchorDay: anchorDay,
          startDate: DateTime(2026, 1, 1),
          nextRunDate: nextRunDate,
        );

    test('每月：锚点 31 号自动收敛到月末', () {
      final bill = plan(
        nextRunDate: DateTime(2026, 1, 31),
        anchorDay: 31,
      );
      expect(bill.computeNextRunDate(), DateTime(2026, 2, 28));
    });

    test('每 2 月：锚点 15 号顺延两个月', () {
      final bill = plan(
        nextRunDate: DateTime(2026, 1, 15),
        intervalCount: 2,
        anchorDay: 15,
      );
      expect(bill.computeNextRunDate(), DateTime(2026, 3, 15));
    });

    test('每 2 周 / 每 3 天 / 每年', () {
      expect(
        plan(frequency: 'weekly', intervalCount: 2, nextRunDate: DateTime(2026, 10, 1))
            .computeNextRunDate(),
        DateTime(2026, 10, 15),
      );
      expect(
        plan(frequency: 'daily', intervalCount: 3, nextRunDate: DateTime(2026, 10, 1))
            .computeNextRunDate(),
        DateTime(2026, 10, 4),
      );
      expect(
        plan(frequency: 'yearly', nextRunDate: DateTime(2024, 6, 1))
            .computeNextRunDate(),
        DateTime(2025, 6, 1),
      );
    });
  });

  group('SavingsPlan 存钱进度', () {
    test('进度 0~1 收敛、剩余金额不为负', () {
      final plan = SavingsPlan(
        name: '买相机',
        targetAmount: 1000,
        savedAmount: 250,
        startDate: DateTime(2026, 1, 1),
      );
      expect(plan.progress, 0.25);
      expect(plan.remaining, 750);
      expect(plan.isAchieved, isFalse);

      final over = SavingsPlan(
        name: '旅行',
        targetAmount: 1000,
        savedAmount: 1500,
        startDate: DateTime(2026, 1, 1),
      );
      expect(over.progress, 1.0);
      expect(over.remaining, 0);
      expect(over.isAchieved, isTrue);
    });
  });

  group('模型与分类映射', () {
    test('Transaction toMap / fromMap 往返一致', () {
      final original = _tx(
        billTime: DateTime(2026, 10, 18, 9, 26),
        amount: 12.5,
        note: '午饭',
      );
      final restored = Transaction.fromMap(original.toMap());
      expect(restored.amount, 12.5);
      expect(restored.type, TxType.expense);
      expect(restored.categoryIcon, 'restaurant');
      expect(restored.categoryName, '餐饮');
      expect(restored.note, '午饭');
      expect(restored.billTime, original.billTime);
      expect(restored.isInstallment, isFalse);
      expect(restored.reimburseStatus, 0);
    });

    test('分类图标 key / 名称解析与兜底', () {
      expect(AppCategories.iconOf('restaurant'), Icons.restaurant_outlined);
      expect(AppCategories.iconOf('不存在的key'), Icons.label_outline_rounded);
      expect(AppCategories.find('salary', null)?.name, '工资');
      expect(AppCategories.find(null, '红包')?.key, 'redpacket');
      expect(AppCategories.of(TxType.income).first.name, '工资');
    });
  });
}
