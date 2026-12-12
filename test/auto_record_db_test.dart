import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/account_book.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 自动记账落库集成测试：RawNotificationItem 解析 + recordItems 入账。
void main() {
  late Database db;
  late TransactionRepository txRepo;
  late AccountBookRepository bookRepo;

  final t = DateTime(2026, 10, 16, 14, 30);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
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
    String? action,
    String? category,
  }) =>
      RawNotificationItem.fromMap({
        'id': id,
        'package': pkg,
        'title': title,
        'text': text,
        'time': t.millisecondsSinceEpoch,
        if (action != null) 'action': action,
        if (category != null) 'category': category,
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
      [item(id: 'skip1', text: '今天天气不错'), item(id: 'keep1')],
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

  test('幂等键：同一通知重复入账只记一次', () async {
    final first = await AutoRecordService.recordItems(
      [item()],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(first, 1);
    // 同 id 再来一次（通知重放）→ 0 新增
    final second = await AutoRecordService.recordItems(
      [item()],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(second, 0);
    expect((await txRepo.all()).length, 1);
  });

  test('不同类别：同金额的 App 推送与银行短信保留为不同账单', () async {
    final count = await AutoRecordService.recordItems(
      [
        item(id: 'app_push'),
        item(
          id: 'bank_sms',
          pkg: 'com.android.mms',
          title: '工商银行',
          text: '您尾号5678的储蓄卡10月16日14:31支出(消费)人民币30.00元',
        ),
      ],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 2);
    expect((await txRepo.all()).length, 2);
  });

  test('方向不明默认支出、首次直接入账不标待确认', () async {
    final count = await AutoRecordService.recordItems(
      [item(id: 'c1', text: '账单金额更新30.00元，请及时查看')],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 1);
    final rows = await txRepo.all();
    expect(rows.single.type, TxType.expense);
    expect(rows.single.note, isNot(contains('待确认')));
  });

  test('悬浮窗选分类覆盖解析结果，方向随分类', () async {
    final count = await AutoRecordService.recordItems(
      [item(id: 'cat1', category: 'bus')],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 1);
    final row = (await txRepo.all()).single;
    expect(row.categoryIcon, 'bus');
    expect(row.categoryName, AppCategories.find('bus', null)!.name);
  });

  test('悬浮窗「再记一笔」（action=record）绕过语义去重', () async {
    await AutoRecordService.recordItems(
      [item(id: 'first')],
      transactions: txRepo,
      books: bookRepo,
    );
    final count = await AutoRecordService.recordItems(
      [item(id: 'second', action: 'record')],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 1);
    expect((await txRepo.all()).length, 2);
  });

  test('支付确认选择自定义分类时保留完整名称和方向', () async {
    final count = await AutoRecordService.resolvePendingReview(
      item(id: 'custom-category', action: 'review'),
      record: true,
      selectedCategory: 'custom:1:报销:交通',
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 1);
    final row = (await txRepo.all()).single;
    expect(row.categoryIcon, 'custom:1:报销:交通');
    expect(row.categoryName, '报销:交通');
    expect(row.type, TxType.income);
  });

  test('悬浮窗「跳过」（action=skip）不入账', () async {
    final count = await AutoRecordService.recordItems(
      [item(id: 'skipped', action: 'skip')],
      transactions: txRepo,
      books: bookRepo,
    );
    expect(count, 0);
    expect((await txRepo.all()), isEmpty);
  });

  test('非支付样通知静默忽略，不进跳过日志', () async {
    await AutoRecordService.recordItems(
      [item(id: 'noise1', title: '张三', text: '今天天气不错')],
      transactions: txRepo,
      books: bookRepo,
    );
    final log = await AutoRecordService.loadSkipLog();
    expect(log, isEmpty);
  });

  test('跳过日志：支付样但解析失败与重复通知留档可查', () async {
    await AutoRecordService.recordItems(
      [item(id: 'log1', text: '支付成功，商户已接单')],
      transactions: txRepo,
      books: bookRepo,
    );
    await AutoRecordService.recordItems(
      [item(id: 'log1', text: '支付成功，商户已接单')],
      transactions: txRepo,
      books: bookRepo,
    );
    final log = await AutoRecordService.loadSkipLog();
    expect(log.length, 2);
    expect(log.first['reason'], '重复通知（已处理过）');
    expect(log.last['reason'], '无法解析金额');

    await AutoRecordService.clearSkipLog();
    expect(await AutoRecordService.loadSkipLog(), isEmpty);
  });
}
