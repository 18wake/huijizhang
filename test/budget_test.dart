import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/budget.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/budget_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 预算功能测试：总预算（月/年）CRUD、分类细分预算、周期运算与分类聚合口径。
void main() {
  late Database db;
  late BudgetRepository repo;
  late TransactionRepository txRepo;
  const bookId = 1;

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys = ON');
    final sql = File('assets/db/schema.sql').readAsStringSync();
    await DatabaseHelper.instance.executeScript(db, sql);
    repo = BudgetRepository(db);
    txRepo = TransactionRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addExpense(double amount, DateTime time,
      {String key = 'restaurant', int? book}) async {
    await txRepo.insert(Transaction(
      amount: amount,
      type: TxType.expense,
      categoryIcon: key,
      categoryName: key,
      billTime: time,
      accountBookId: book ?? bookId,
    ));
  }

  group('周期窗口', () {
    test('月预算：当月 1 号 ~ 下月 1 号（半开区间）', () {
      final (start, end) =
          BudgetRepository.periodRange(BudgetPeriod.month, DateTime(2026, 11, 3, 14, 30));
      expect(start, DateTime(2026, 11, 1));
      expect(end, DateTime(2026, 12, 1));
    });

    test('年预算：1 月 1 日 ~ 次年 1 月 1 日', () {
      final (start, end) =
          BudgetRepository.periodRange(BudgetPeriod.year, DateTime(2026, 11, 3));
      expect(start, DateTime(2026, 1, 1));
      expect(end, DateTime(2027, 1, 1));
    });

    test('跨月边界：上月账单不计入本月已用', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 1000);
      await addExpense(300, DateTime(2026, 10, 31, 23, 59));
      await addExpense(200, DateTime(2026, 11, 1, 0, 0));
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 15));
      expect(r.totalUsed, 200.0);
      expect(r.remaining, 800.0);
      expect(r.overBudget, isFalse);
    });

    test('跨年边界：去年账单不计入今年年预算', () async {
      await repo.upsert(bookId, BudgetPeriod.year, 50000);
      await addExpense(40000, DateTime(2025, 12, 31));
      await addExpense(10000, DateTime(2026, 1, 2));
      final r = await repo.report(bookId, BudgetPeriod.year,
          now: DateTime(2026, 11, 3));
      expect(r.totalUsed, 10000.0);
    });
  });

  group('总预算 CRUD', () {
    test('upsert 新增后再改额度走 updateAmount', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 3000);
      final b = await repo.byType(bookId, BudgetPeriod.month);
      expect(b, isNotNull);
      expect(b!.amount, 3000);
      await repo.updateAmount(b, 5000);
      expect((await repo.byType(bookId, BudgetPeriod.month))!.amount, 5000);
    });

    test('remove 软删预算并连带软删分类预算', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 2000);
      final b = (await repo.byType(bookId, BudgetPeriod.month))!;
      await repo.setCategory(bookId, BudgetPeriod.month, 'restaurant', 500);
      await repo.remove(b);
      expect(await repo.byType(bookId, BudgetPeriod.month), isNull);
      expect(await repo.categories(b.id!), isEmpty);
    });
  });

  group('分类预算与分类运算', () {
    test('setCategory 自动建 0 额度总预算（允许只设分类预算）', () async {
      await repo.setCategory(bookId, BudgetPeriod.month, 'bus', 300);
      final b = await repo.byType(bookId, BudgetPeriod.month);
      expect(b, isNotNull);
      expect(b!.amount, 0);
      expect((await repo.categories(b.id!)).single.categoryKey, 'bus');
    });

    test('同分类重复设置 = 更新额度', () async {
      await repo.setCategory(bookId, BudgetPeriod.month, 'bus', 300);
      await repo.setCategory(bookId, BudgetPeriod.month, 'bus', 400);
      final b = (await repo.byType(bookId, BudgetPeriod.month))!;
      expect((await repo.categories(b.id!)).single.amount, 400);
    });

    test('分类已用聚合：按 category_icon 分组且倒序', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 1000);
      await addExpense(120, DateTime(2026, 11, 2), key: 'restaurant');
      await addExpense(80, DateTime(2026, 11, 3), key: 'restaurant');
      await addExpense(50, DateTime(2026, 11, 3), key: 'bus');
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.totalUsed, 250.0);
      expect(r.usedOf('restaurant'), 200.0);
      expect(r.usedOf('bus'), 50.0);
      expect(r.categoryUsage.first.key, 'restaurant'); // 倒序：多的在前
    });

    test('分类进度：超支分类 ratio > 1，占总支出百分比口径正确', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 1000);
      await repo.setCategory(bookId, BudgetPeriod.month, 'restaurant', 100);
      await addExpense(150, DateTime(2026, 11, 2), key: 'restaurant');
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      final used = r.usedOf('restaurant');
      expect(used / 100, 1.5); // 分类超支 150%
      expect(used / r.totalUsed * 100, 100.0); // 只有一笔支出 → 占总支出 100%
    });
  });

  group('超支与收入/转账不占预算', () {
    test('收入与转账不计入已用', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 500);
      await addExpense(300, DateTime(2026, 11, 2));
      await txRepo.insert(Transaction(
        amount: 100,
        type: TxType.income,
        categoryIcon: 'salary',
        categoryName: '工资',
        billTime: DateTime(2026, 11, 2),
        accountBookId: bookId,
      ));
      await txRepo.insert(Transaction(
        amount: 100,
        type: TxType.transfer,
        categoryIcon: 'transfer',
        categoryName: '转账',
        billTime: DateTime(2026, 11, 2),
        accountBookId: bookId,
      ));
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.totalUsed, 300.0);
      expect(r.overBudget, isFalse);
    });

    test('超支：已用 > 预算 → overBudget，剩余为负，剩余百分比钳 0', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 200);
      await addExpense(350, DateTime(2026, 11, 2));
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.overBudget, isTrue);
      expect(r.remaining, -150.0);
      expect(r.surplusPercent, 0);
      expect(r.usedRatio, greaterThan(1));
    });

    test('软删除的账单不计入已用', () async {
      await repo.upsert(bookId, BudgetPeriod.month, 500);
      final id = await txRepo.insert(Transaction(
        amount: 300,
        type: TxType.expense,
        categoryIcon: 'bus',
        categoryName: '交通',
        billTime: DateTime(2026, 11, 2),
        accountBookId: bookId,
      ));
      await txRepo.softDelete(id);
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.totalUsed, 0.0);
    });

    test('其他账本的支出不串账', () async {
      // 外键开启：先建第二个账本
      await db.insert('account_books', <String, Object?>{
        'id': 2,
        'name': '旅行',
        'sort_order': 1,
        'is_default': 0,
        'is_archived': 0,
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      });
      await repo.upsert(bookId, BudgetPeriod.month, 500);
      await addExpense(300, DateTime(2026, 11, 2), book: 2);
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.totalUsed, 0.0);
    });

    test('未设预算时报告仍给出已用（空态展示用）', () async {
      await addExpense(123, DateTime(2026, 11, 2));
      final r = await repo.report(bookId, BudgetPeriod.month,
          now: DateTime(2026, 11, 5));
      expect(r.budget, isNull);
      expect(r.hasBudget, isFalse);
      expect(r.totalUsed, 123.0);
      expect(r.usedRatio, 0);
    });
  });

  test('内置分类 key 与分类预算对齐（restaurant 等）', () {
    expect(AppCategories.find('restaurant', null), isNotNull);
  });
}
