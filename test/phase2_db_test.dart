import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/account_book.dart';
import 'package:huijizhang/data/models/periodic_bill.dart';
import 'package:huijizhang/data/models/savings_plan.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/periodic_bill_repository.dart';
import 'package:huijizhang/data/repositories/savings_plan_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/state/books_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 二期数据层集成测试：周期账单生成器、存钱计划、账本管理、报销搜索。
void main() {
  late Database db;
  late TransactionRepository txRepo;
  late PeriodicBillRepository periodicRepo;
  late SavingsPlanRepository savingsRepo;
  late AccountBookRepository bookRepo;

  // 每个测试独立建库，避免生成器扫描到别的用例留下的到期计划。
  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys = ON');
    final sql = File('assets/db/schema.sql').readAsStringSync();
    await DatabaseHelper.instance.executeScript(db, sql);
    txRepo = TransactionRepository(db);
    periodicRepo = PeriodicBillRepository(db);
    savingsRepo = SavingsPlanRepository(db);
    bookRepo = AccountBookRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  PeriodicBill plan({
    int? id,
    String name = '房租',
    double amount = 100,
    String frequency = 'monthly',
    int intervalCount = 1,
    int? anchorDay,
    DateTime? startDate,
    DateTime? endDate,
    DateTime? nextRunDate,
    bool isInstallment = false,
    int? totalPeriods,
    int paidPeriods = 0,
    int status = 1,
  }) =>
      PeriodicBill(
        id: id,
        name: name,
        amount: amount,
        categoryIcon: 'home',
        categoryName: '居住',
        accountBookId: 1,
        frequency: frequency,
        intervalCount: intervalCount,
        anchorDay: anchorDay,
        startDate: startDate ?? DateTime(2026, 10, 15),
        endDate: endDate,
        nextRunDate: nextRunDate ?? DateTime(2026, 10, 15),
        isInstallment: isInstallment,
        totalPeriods: totalPeriods,
        paidPeriods: paidPeriods,
        status: status,
      );

  group('周期账单生成器', () {
    test('到期补账：按 next_run_date 逐期生成并顺延（月周期锚点 15 号）', () async {
      final id = await periodicRepo.insert(plan());
      final result =
          await periodicRepo.generateDue(now: DateTime(2026, 11, 20));

      expect(result.count, 2, reason: '10-15 与 11-15 两期到期');
      expect(result.finished, 0);

      final rows = await txRepo.all();
      expect(rows, hasLength(2));
      expect(rows.map((t) => t.billTime.day).toSet(), {15});

      final after = (await periodicRepo.byId(id))!;
      expect(after.nextRunDate, DateTime(2026, 12, 15), reason: '顺延到 12-15');
      expect(after.status, 1, reason: '非分期计划持续进行');
    });

    test('分期计划还清后自动结束（status=0）且账单带期数标记', () async {
      await periodicRepo.insert(
        plan(
          name: '手机分期',
          isInstallment: true,
          totalPeriods: 2,
          nextRunDate: DateTime(2026, 10, 1),
          startDate: DateTime(2026, 10, 1),
          anchorDay: 1,
        ),
      );
      final result =
          await periodicRepo.generateDue(now: DateTime(2026, 12, 20));

      expect(result.count, 2, reason: '只还 2 期，还清即止');
      expect(result.finished, 1);

      final rows = await txRepo.all();
      expect(rows.map((t) => t.installmentNo).toSet(), {'1/2', '2/2'});
      expect(rows.every((t) => t.isInstallment), isTrue);

      final ended = (await periodicRepo.all()).firstWhere(
        (p) => p.name == '手机分期',
      );
      expect(ended.status, 0);
      expect(ended.paidPeriods, 2);
    });

    test('到达截止日期自动结束：越过 endDate 不再生成', () async {
      final id = await periodicRepo.insert(
        plan(
          name: '季度会员',
          endDate: DateTime(2026, 10, 31),
          nextRunDate: DateTime(2026, 10, 15),
          startDate: DateTime(2026, 10, 15),
        ),
      );
      final result =
          await periodicRepo.generateDue(now: DateTime(2026, 11, 20));

      expect(result.count, 1, reason: '11-15 已越过截止日，不再生成');
      expect(result.finished, 1);
      expect((await periodicRepo.byId(id))!.status, 0);
    });

    test('长期未打开 App：单个计划一次最多补 24 期', () async {
      await periodicRepo.insert(
        plan(
          name: '每日记账',
          frequency: 'daily',
          nextRunDate: DateTime(2026, 1, 1),
          startDate: DateTime(2026, 1, 1),
        ),
      );
      final result =
          await periodicRepo.generateDue(now: DateTime(2026, 6, 1));

      expect(result.count, 24);
    });

    test('generateNext 手动立即生成一期：不受到期日限制，账单记在当天', () async {
      final id = await periodicRepo.insert(
        plan(
          name: '宽带',
          nextRunDate: DateTime(2027, 1, 1),
          startDate: DateTime(2027, 1, 1),
          anchorDay: 1,
        ),
      );
      final result = await periodicRepo.generateNext(id);

      expect(result.count, 1);
      expect(result.finished, isFalse);

      // 手动「立即生成一期」的账单日期取当天 DateTime.now()，
      // 这样才会立刻出现在当日 / 当月流水（自动到期生成仍按计划日期记账）。
      final rows = await txRepo.all();
      final now = DateTime.now();
      expect(
        rows.single.billTime.difference(now).inMinutes.abs(),
        lessThan(2),
        reason: '手动立即生成的账单应记在当天',
      );
      expect((await periodicRepo.byId(id))!.nextRunDate, DateTime(2027, 2, 1));
    });
  });

  group('存钱计划', () {
    test('存钱累计，存满自动置为「已达成」', () async {
      final id = await savingsRepo.insert(SavingsPlan(
        name: '新手机',
        targetAmount: 100,
        startDate: DateTime(2026, 10, 1),
      ));

      var plan = (await savingsRepo.deposit(id, 60))!;
      expect(plan.savedAmount, 60);
      expect(plan.status, 1, reason: '未存满仍在进行中');

      plan = (await savingsRepo.deposit(id, 50))!;
      expect(plan.savedAmount, 110);
      expect(plan.status, 2, reason: '存满自动达成');
      expect(plan.isAchieved, isTrue);
    });

    test('存钱金额必须大于 0', () async {
      final id = await savingsRepo.insert(SavingsPlan(
        name: '旅行',
        targetAmount: 1000,
        startDate: DateTime(2026, 10, 1),
      ));
      expect(() => savingsRepo.deposit(id, 0), throwsArgumentError);
      expect(() => savingsRepo.deposit(id, -5), throwsArgumentError);
    });
  });

  group('账本管理（BooksController）', () {
    test('新建 / 切换 / 重命名 / 删除回落', () async {
      final books = BooksController(bookRepo);
      await books.load();
      expect(books.currentBookName, '日常账本');

      final travel = await books.create('旅行');
      await books.select(travel);
      expect(books.currentBookId, travel.id);
      expect(books.currentBookName, '旅行');

      final defaults = await db.query(
        'account_books',
        where: 'is_default = 1 AND deleted_at IS NULL',
      );
      expect(defaults, hasLength(1), reason: '任意时刻只有一个默认账本');

      await books.rename(travel, '旅行基金');
      expect(books.currentBookName, '旅行基金');

      await books.remove(travel);
      expect(books.currentBookName, '日常账本', reason: '删当前账本自动回落');
    });
  });

  group('报销搜索', () {
    test('reimburseStatuses 过滤：只返回可报销 / 已报销', () async {
      await txRepo.insertMany(<Transaction>[
        Transaction(
          amount: 1,
          type: 0,
          categoryIcon: 'restaurant',
          categoryName: '餐饮',
          billTime: DateTime(2026, 10, 1),
          accountBookId: 1,
          reimburseStatus: 0,
        ),
        Transaction(
          amount: 2,
          type: 0,
          categoryIcon: 'bus',
          categoryName: '交通',
          billTime: DateTime(2026, 10, 2),
          accountBookId: 1,
          reimburseStatus: 1,
        ),
        Transaction(
          amount: 3,
          type: 0,
          categoryIcon: 'home',
          categoryName: '居住',
          billTime: DateTime(2026, 10, 3),
          accountBookId: 1,
          reimburseStatus: 2,
        ),
      ]);

      final hit = await txRepo.search(reimburseStatuses: <int>[1, 2]);
      expect(hit, hasLength(2));
      expect(hit.map((t) => t.amount).toSet(), {2, 3});
    });
  });

  group('账本仓储', () {
    test('setDefault 事务内先清后置，绝不出现两个默认账本', () async {
      final a = await bookRepo.insert(AccountBook(name: 'A'));
      final b = await bookRepo.insert(AccountBook(name: 'B'));
      await bookRepo.setDefault(a);
      await bookRepo.setDefault(b);
      final rows = await db.query(
        'account_books',
        where: 'is_default = 1 AND deleted_at IS NULL',
      );
      expect(rows, hasLength(1));
      expect(rows.single['id'], b);
    });
  });
}
