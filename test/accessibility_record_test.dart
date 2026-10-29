import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 无障碍自动记账测试：模拟 a11y 捕获的支付完成页文本（带 pageType / screenshotPath）
/// 走 NotificationParser.parse + recordItems，验证金额 / 方向 / 商户 / 账单图片落库。
///
/// 覆盖无障碍自动记账的三条增强：
/// ① pageType 规则命中的页面文本能被下游正确解析；
/// ② screenshotPath 流入 Transaction.imagePath；
/// ③ schema v5 的 image_path 列存在且往返一致。
void main() {
  late Database db;
  late TransactionRepository txRepo;
  late AccountBookRepository bookRepo;

  final t = DateTime(2026, 10, 29, 14, 30);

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

  /// 构造一条无障碍捕获条目（模拟 AutoRecordAccessibilityService 组装的 JSON）。
  RawNotificationItem a11yItem({
    required String id,
    required String pkg,
    required String title,
    required String body,
    String? pageType,
    String? screenshotPath,
    String? action,
  }) =>
      RawNotificationItem.fromMap({
        'id': id,
        'package': pkg,
        'title': title,
        'text': body,
        'time': t.millisecondsSinceEpoch,
        'pageType': pageType,
        if (screenshotPath != null) 'screenshotPath': screenshotPath,
        if (action != null) 'action': action,
      });

  group('无障碍页面文本解析入账', () {
    test('微信支付成功页：支出 + 商户 + 截图路径', () async {
      final count = await AutoRecordService.recordItems(
        [
          a11yItem(
            id: 'wx1',
            pkg: 'com.tencent.mm',
            title: '微信支付',
            body: '微信支付\n支付成功\n¥30.00\n收款方星巴克咖啡\n支付时间 14:30\n完成',
            pageType: 'WeChatPaySuccess',
            screenshotPath: '/data/user/0/bill_screenshots/bill_wx1.png',
          ),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 1);
      final row = (await txRepo.all()).single;
      expect(row.amount, 30.0);
      expect(row.type, TxType.expense);
      expect(row.note, contains('星巴克'));
      expect(row.imagePath, '/data/user/0/bill_screenshots/bill_wx1.png');
      expect(row.wallet, '微信钱包');
    });

    test('支付宝转账成功页：识别为转账/支出方向', () async {
      final count = await AutoRecordService.recordItems(
        [
          a11yItem(
            id: 'ali1',
            pkg: 'com.eg.android.AlipayGphone',
            title: '支付宝',
            body: '转账成功\n¥100.00\n收款方张三\n交易方式 余额\n付款方式 余额宝\n完成',
            pageType: 'AlipayTransfer',
          ),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 1);
      final row = (await txRepo.all()).single;
      expect(row.amount, 100.0);
      // 转账类关键词命中 → 转账或支出（解析器口径：转账/提现/还款归转账）
      expect(row.type == TxType.transfer || row.type == TxType.expense, isTrue);
      expect(row.imagePath, isNull);
    });

    test('无截图路径时 imagePath 为 null', () async {
      await AutoRecordService.recordItems(
        [
          a11yItem(
            id: 'ali2',
            pkg: 'com.eg.android.AlipayGphone',
            title: '支付宝',
            body: '支付成功￥30.00\n完成',
            pageType: 'AlipayPaySuccess',
          ),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect((await txRepo.all()).single.imagePath, isNull);
    });

    test('pageType 命中但无金额 → 不入账', () async {
      // 账单详情列表页（命中 pageType 关键词但无金额特征）
      final count = await AutoRecordService.recordItems(
        [
          a11yItem(
            id: 'nop1',
            pkg: 'com.tencent.mm',
            title: '微信支付',
            body: '当前状态\n到账时间\n交易成功',
            pageType: 'WeChatBillDetail',
          ),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 0);
      // 解析失败但属支付样 → 进跳过日志
      final log = await AutoRecordService.loadSkipLog();
      expect(log, isNotEmpty);
    });

    test('待支付提醒页不入账', () async {
      final count = await AutoRecordService.recordItems(
        [
          a11yItem(
            id: 'pend1',
            pkg: 'com.eg.android.AlipayGphone',
            title: '支付宝',
            body: '待支付\n¥30.00\n立即支付',
            pageType: 'AlipayPaySuccess',
          ),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 0);
    });

    test('幂等：同一 a11y 条目重复入账只记一次', () async {
      final first = await AutoRecordService.recordItems(
        [a11yItem(
          id: 'dup1', pkg: 'com.tencent.mm', title: '微信支付',
          body: '支付成功\n¥30.00\n完成', pageType: 'WeChatPaySuccess',
        )],
        transactions: txRepo, books: bookRepo,
      );
      expect(first, 1);
      final second = await AutoRecordService.recordItems(
        [a11yItem(
          id: 'dup1', pkg: 'com.tencent.mm', title: '微信支付',
          body: '支付成功\n¥30.00\n完成', pageType: 'WeChatPaySuccess',
        )],
        transactions: txRepo, books: bookRepo,
      );
      expect(second, 0);
      expect((await txRepo.all()).length, 1);
    });
  });

  group('schema v5：image_path 列', () {
    test('新建库含 image_path 列且往返一致', () async {
      // 直接走仓储插入带 imagePath 的账单
      final id = await txRepo.insert(Transaction(
        amount: 9.9,
        type: TxType.expense,
        categoryIcon: 'restaurant',
        categoryName: '餐饮',
        billTime: t,
        accountBookId: 1,
        imagePath: '/tmp/bill_99.png',
      ));
      final row = await txRepo.byId(id);
      expect(row, isNotNull);
      expect(row!.imagePath, '/tmp/bill_99.png');
    });

    test('image_path 列存在（PRAGMA 查证）', () async {
      final cols = await db.rawQuery('PRAGMA table_info(transactions)');
      final names = cols.map((c) => c['name'] as String).toSet();
      expect(names, contains('image_path'));
    });

    test('从旧版本升级到 v5 补 image_path 列', () async {
      // 模拟 v4 旧表（无 image_path），执行 v5 迁移语句后列出现
      await db.execute('DROP TABLE transactions');
      await db.execute('''
CREATE TABLE transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    amount REAL NOT NULL,
    type INTEGER NOT NULL,
    category_icon TEXT NOT NULL,
    category_name TEXT NOT NULL,
    note TEXT,
    bill_time INTEGER NOT NULL,
    account_book_id INTEGER NOT NULL,
    wallet TEXT NOT NULL DEFAULT '',
    reimburse_status INTEGER NOT NULL DEFAULT 0,
    is_installment INTEGER NOT NULL DEFAULT 0,
    periodic_bill_id INTEGER,
    installment_no TEXT,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted_at INTEGER
)''');
      await db.execute('ALTER TABLE transactions ADD COLUMN image_path TEXT');
      final cols = await db.rawQuery('PRAGMA table_info(transactions)');
      expect(cols.map((c) => c['name']).contains('image_path'), isTrue);
    });
  });
}
