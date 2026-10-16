import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 数据库集成测试：用 sqflite_common_ffi 在本机跑真实 SQLite，
/// 验证 assets/db/schema.sql 建表语句与仓储层 SQL（区间查询 / 倒序 / 软删除 / 事务）。
void main() {
  late Database db;
  late TransactionRepository repo;

  setUpAll(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    // 与 DatabaseHelper.onConfigure 一致：开启外键约束
    await db.execute('PRAGMA foreign_keys = ON');
    final sql = File('assets/db/schema.sql').readAsStringSync();
    await DatabaseHelper.instance.executeScript(db, sql);
    repo = TransactionRepository(db);
  });

  tearDownAll(() async {
    await db.close();
  });

  Transaction tx({
    required DateTime billTime,
    double amount = 10,
    int type = TxType.expense,
    String icon = 'restaurant',
    String name = '餐饮',
  }) =>
      Transaction(
        amount: amount,
        type: type,
        categoryIcon: icon,
        categoryName: name,
        billTime: billTime,
        accountBookId: 1,
      );

  test('schema.sql 建表成功，且初始化了默认账本「日常账本」', () async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table'",
    );
    final names = tables.map((row) => row['name']).toSet();
    expect(
      names.containsAll(<String>[
        'transactions',
        'account_books',
        'periodic_bills',
        'savings_plans',
      ]),
      isTrue,
    );

    final books = await db.query('account_books');
    expect(books, hasLength(1));
    expect(books.first['name'], '日常账本');
    expect(books.first['is_default'], 1);
  });

  test('月度查询：半开区间只返回当月，且按 bill_time 倒序', () async {
    await repo.insertMany(<Transaction>[
      tx(billTime: DateTime(2026, 10, 18, 12), amount: 30),
      tx(billTime: DateTime(2026, 10, 2, 9), amount: 5),
      tx(billTime: DateTime(2026, 9, 30, 23, 59), amount: 999),
    ]);

    final rows = await repo.byMonth(DateTime(2026, 10));
    expect(rows, hasLength(2));
    expect(rows.first.amount, 30, reason: '最近的花费在最上面');
    expect(rows.last.amount, 5);
  });

  test('软删除后查询不再返回，但数据仍在库中（可恢复）', () async {
    final id = await repo.insert(
      tx(billTime: DateTime(2026, 10, 20, 8), amount: 7),
    );
    expect(await repo.byId(id), isNotNull);

    await repo.softDelete(id);
    expect(await repo.byId(id), isNull);
    expect(await repo.byMonth(DateTime(2026, 10)), hasLength(2));

    final raw = await db.query('transactions', where: 'id = ?', whereArgs: [id]);
    expect(raw, hasLength(1), reason: '软删除只打时间戳，不物理删除');
    expect(raw.first['deleted_at'], isNotNull);
  });

  test('报销打标 0→1→2 持久化正确', () async {
    final id = await repo.insert(
      tx(billTime: DateTime(2026, 10, 21, 8), amount: 20),
    );
    await repo.setReimburseStatus(id, 1);
    expect((await repo.byId(id))!.reimburseStatus, 1);
    await repo.setReimburseStatus(id, 2);
    expect((await repo.byId(id))!.reimburseStatus, 2);
  });

  test('搜索：关键词 + 类型组合过滤', () async {
    await repo.insert(
      tx(
        billTime: DateTime(2026, 10, 22, 8),
        amount: 12.5,
        name: '交通',
        icon: 'bus',
      ).copyWith(note: '打车去机场'),
    );
    final hit = await repo.search(keyword: '机场', from: DateTime(2026, 10, 1));
    expect(hit, hasLength(1));
    expect(hit.single.note, '打车去机场');

    final income = await repo.search(type: TxType.income);
    expect(income, isEmpty);
  });

  test('外键约束生效：账单不能挂在不存在的账本上', () async {
    await expectLater(
      repo.insert(
        Transaction(
          amount: 1,
          type: TxType.expense,
          categoryIcon: 'restaurant',
          categoryName: '餐饮',
          billTime: DateTime(2026, 10, 23),
          accountBookId: 9999,
        ),
      ),
      throwsA(isA<DatabaseException>()),
    );
  });
}
