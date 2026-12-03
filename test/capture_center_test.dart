import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:huijizhang/data/services/ai_service.dart';
import 'package:huijizhang/state/auto_record_controller.dart';

class _FailingRepository extends TransactionRepository {
  _FailingRepository(super.db);
  @override
  Future<({int id, bool inserted})> insertCaptured(Transaction tx) async =>
      throw StateError('模拟写入失败');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  late Database db;
  late TransactionRepository transactions;
  late AccountBookRepository books;
  final receipts = <Map<Object?, Object?>>[];
  const channel = MethodChannel('com.huijizhang.huiwanji/auto_record');
  RawNotificationItem item(String id,
          {String capture = 'same',
          String pkg = 'com.tencent.mm',
          String text = '支付成功 ¥10.00',
          String? action = 'confirm'}) =>
      RawNotificationItem(
          id: id,
          packageName: pkg,
          title: pkg == 'com.tencent.mm' ? '微信支付' : '支付宝',
          text: text,
          time: DateTime(2026, 12, 1, 10),
          captureId: capture,
          captureAttempt: id,
          action: action);
  Transaction row(String capture) => Transaction(
      amount: 10,
      type: 0,
      categoryIcon: 'shopping',
      categoryName: '购物',
      billTime: DateTime(2026, 12, 1),
      accountBookId: 1,
      captureId: capture);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    receipts.clear();
    await AiService.save(const AiConfig());
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseHelper.instance
        .executeScript(db, await File('assets/db/schema.sql').readAsString());
    transactions = TransactionRepository(db);
    books = AccountBookRepository(db);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'ackCapture') {
        receipts.add(call.arguments as Map<Object?, Object?>);
      }
      if (call.method.startsWith('is')) return false;
      if (call.method == 'getPending') return '[]';
      return null;
    });
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await db.close();
  });
  test('两个并发提交同一交易只插入一行', () async {
    final results = await Future.wait([
      transactions.insertCaptured(row('one')),
      transactions.insertCaptured(row('one'))
    ]);
    expect(results.where((r) => r.inserted).length, 1);
    expect((await transactions.all()).length, 1);
  });
  test('同交易重放不覆盖用户编辑或删除的记录', () async {
    final first = await transactions.insertCaptured(row('one'));
    await db.update('transactions', {'note': '用户修改', 'deleted_at': 1},
        where: 'id = ?', whereArgs: [first.id]);
    final second = await transactions.insertCaptured(row('one'));
    expect(second.inserted, isFalse);
    expect((await transactions.byCaptureId('one'))!.note, '用户修改');
    expect((await transactions.all()), isEmpty);
  });
  test('普通确认也受交易ID幂等保护', () async {
    await AutoRecordService.recordItems([item('a')],
        transactions: transactions, books: books);
    await AutoRecordService.recordItems([item('b', action: 'record')],
        transactions: transactions, books: books);
    expect((await transactions.all()).length, 1);
    expect(receipts.last['outcome'], 'committed');
  });
  test('中心已区分的跨平台同额同分类两笔均入账', () async {
    final count = await AutoRecordService.recordItems([
      item('a', capture: 'wechat'),
      item('b', capture: 'alipay', pkg: 'com.eg.android.AlipayGphone')
    ], transactions: transactions, books: books);
    expect(count, 2);
    expect((await transactions.all()).length, 2);
  });
  test('解析失败释放当前尝试，通知接手相同交易ID仍可保存', () async {
    await AutoRecordService.recordItems([item('a', text: '没有可解析的交易')],
        transactions: transactions, books: books);
    expect(receipts.last['outcome'], 'failed');
    final count = await AutoRecordService.recordItems([item('b')],
        transactions: transactions, books: books);
    expect(count, 1);
    expect(receipts.last['outcome'], 'committed');
  });
  test('写入失败回执retry且不把交易标记为已处理', () async {
    await AutoRecordService.recordItems([item('a')],
        transactions: _FailingRepository(db), books: books);
    expect(receipts.last['outcome'], 'retry');
    expect(await transactions.all(), isEmpty);
    expect(
        await AutoRecordService.recordItems([item('a')],
            transactions: transactions, books: books),
        1);
  });
  test('悬浮窗展示失败的疑似重复交易等待用户决定', () async {
    final review =
        item('capture:review', capture: 'review').withAction('review');
    expect(
        await AutoRecordService.recordItems([review],
            transactions: transactions, books: books),
        0);
    expect(await transactions.all(), isEmpty);
    expect(receipts, isEmpty);
    expect(
        await AutoRecordService.resolvePendingReview(review,
            record: true, transactions: transactions, books: books),
        1);
    expect((await transactions.all()).length, 1);
    expect(receipts.last['outcome'], 'committed');
  });
  test('用户忽略待确认交易才发送跳过回执', () async {
    final review = item('capture:skip', capture: 'skip').withAction('review');
    await AutoRecordService.resolvePendingReview(review,
        record: false, transactions: transactions, books: books);
    expect(await transactions.all(), isEmpty);
    expect(receipts.last['outcome'], 'skipped');
  });
  test('忙碌中收到新事件会继续同步下一批', () async {
    final first = Completer<String>();
    final done = Completer<void>();
    var reads = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method.startsWith('is')) return false;
      if (call.method == 'getPending') {
        reads++;
        if (reads == 1) return first.future;
        if (reads == 2) {
          return jsonEncode([
            {
              'id': 'capture:new',
              'captureId': 'new',
              'captureAttempt': 'n',
              'package': 'com.tencent.mm',
              'title': '微信支付',
              'text': '支付成功 ¥10.00',
              'time': DateTime(2026, 12, 1, 10).millisecondsSinceEpoch,
              'action': 'confirm'
            }
          ]);
        }
        return '[]';
      }
      return null;
    });
    final controller = AutoRecordController(transactions, books);
    controller.afterSync = () async {
      if (!done.isCompleted) done.complete();
    };
    try {
      await controller.syncNow();
      first.complete('[]');
      await done.future.timeout(const Duration(seconds: 10));
      expect(reads, greaterThanOrEqualTo(2));
      expect((await transactions.all()).length, 1);
    } finally {
      controller.dispose();
    }
  });
}
