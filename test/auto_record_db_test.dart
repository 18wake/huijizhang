import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/account_book.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 自动记账落库集成测试：RawNotificationItem 解析 + recordItems 入账。
void main() {
  late Database db;
  late TransactionRepository txRepo;
  late AccountBookRepository bookRepo;

  final t = DateTime(2026, 10, 16, 14, 30);

  setUp(() async {
    sqfliteFfiInit();
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('PRAGMA foreign_keys = ON');
    final sql = File('assets/db/schema.sql').readAsStringSync();
    await DatabaseHelper.instance.executeScript(db, sql);
    txRepo = TransactionRepository(db);
    bookRepo = AccountBookRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  RawNotificationItem item({
    String id = 'n1',
    String pkg = 'com.tencent.mm',
    String title = '微信支付',
    String text = '你已成功付款¥30.00，收款方星巴克咖啡',
  }) =>
      RawNotificationItem.fromMap({
        'id': id,
        'package': pkg,
        'title': title,
        'text': text,
        'time': t.millisecondsSinceEpoch,
      });

  test('RawNotificationItem.fromMap 解析字段', () {
    final i = item();
    expect(i.id, 'n1');
    expect(i.packageName, 'com.tencent.mm');
    expect(i.title, '微信支付');
    expect(i.text, '你已成功付款¥30.00，收款方星巴克咖啡');
    expect(i.time, t);
  });

  test('recordItems 命中项解析入账（默认账本）', () async {
    final count = await AutoRecordService.recordItems(
      [
        item(),
        item(
          id: 'n2',
          pkg: 'com.android.mms',
          title: '工商银行',
          text: '您尾号5678的储蓄卡10月16日14:30收入(转入)人民币30.00元，余额123.45元',
        ),
      ],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 2);

    final rows = await txRepo.all();
    expect(rows.length, 2);

    final expense = rows.firstWhere((x) => x.type == TxType.expense);
    expect(expense.amount, 30.0);
    expect(expense.categoryIcon, 'restaurant');
    expect(expense.categoryName, AppCategories.find('restaurant', null)!.name);
    expect(expense.note, '微信支付·星巴克咖啡');
    expect(expense.billTime, t);

    final income = rows.firstWhere((x) => x.type == TxType.income);
    expect(income.amount, 30.0);
    expect(income.categoryIcon, 'other_income');

    // 落入默认账本「日常账本」
    final books = await bookRepo.all();
    final defaultId = books.firstWhere((b) => b.isDefault).id;
    expect(rows.every((x) => x.accountBookId == defaultId), isTrue);
  });

  test('recordItems 跳过无法解析的通知', () async {
    final count = await AutoRecordService.recordItems(
      [item(text: '今天天气不错'), item()],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 1);
    final rows = await txRepo.all();
    expect(rows.length, 1);
    expect(rows.single.amount, 30.0);
  });

  test('recordItems 指定 bookId 落入指定账本', () async {
    final bookId = await bookRepo.insert(AccountBook(name: '旅行'));
    final count = await AutoRecordService.recordItems(
      [item()],
      transactions: txRepo,
      books: bookRepo,
      bookId: bookId,
    );
    expect(count, 1);
    final rows = await txRepo.all();
    expect(rows.single.accountBookId, bookId);
  });

  test('recordItems 空列表返回 0', () async {
    final count = await AutoRecordService.recordItems(
      const [],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 0);
    expect(await txRepo.all(), isEmpty);
  });
}
