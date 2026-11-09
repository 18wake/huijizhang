import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:huijizhang/data/services/notification_parser.dart';
import 'package:huijizhang/data/services/record_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 自研通用记账规则层配套测试（REA 优化 9 项）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t = DateTime(2026, 10, 16, 14, 30);

  AutoRecordCandidate? parse(
    String body, {
    String pkg = 'com.tencent.mm',
    String title = '微信支付',
    String? pageType,
    DateTime? time,
  }) =>
      NotificationParser.parse(
        packageName: pkg,
        title: title,
        body: body,
        time: time ?? t,
        pageType: pageType,
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NotificationParser.customCategoryNames.clear();
  });

  group('① 金额候选打分与文本归一', () {
    test('实付优先于标价与余额', () {
      final c = parse('付款成功，余额123.45元，实付30.00元');
      expect(c!.amount, 30.0);
      expect(c.pageKind, PageKind.success);
    });

    test('原价减优惠得到成交金额', () {
      final c = parse('原价100.00元，优惠20.00元');
      expect(c!.amount, 80.0);
      expect(c.originalAmount, 100.0);
      expect(c.discountAmount, 20.0);
    });

    test('全角空格与多种负号归一', () {
      final c = parse('支付成功　－30.00元');
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
    });

    test('千分位与 ¥ 符号', () {
      expect(RecordRules.normalize('￥1,234.56'), '¥1,234.56');
      expect(parse('付款成功¥1,234.56元')!.amount, 1234.56);
    });

    test('时间与卡尾号数字不当作金额', () {
      final c = parse('您尾号1234的储蓄卡10月16日14:30支出人民币30.00元');
      expect(c!.amount, 30.0);
      expect(c.tailDigits, '1234');
    });
  });

  group('② 页面类型路由', () {
    test('密码页 / 待确认页不产生账单', () {
      expect(parse('支付成功￥30.00', pageType: 'WechatPayPassword'), isNull);
      expect(
        parse('转账30.00元，等待对方确认收款', pageType: 'WeChatTransferDetailWaiting'),
        isNull,
      );
    });

    test('支付成功页正常记账', () {
      final c = parse('支付成功￥30.00', pageType: 'AlipayPaySuccess');
      expect(c, isNotNull);
      expect(c!.pageKind, PageKind.success);
    });

    test('账单详情页可作为兜底', () {
      final insight = RecordRules.analyze(
        '账单详情 支付成功￥30.00',
        pageType: 'WeChatBillDetail',
      );
      expect(insight.pageKind, PageKind.detail);
    });
  });

  group('③ 交易状态与方向', () {
    test('已退款 → 收入', () {
      final c = parse('已退款30.00元');
      expect(c, isNotNull);
      expect(c!.status, TxStatus.refunded);
      expect(c.type, TxType.income);
    });

    test('部分退款 → 收入', () {
      expect(parse('部分退款10.00元')!.status, TxStatus.partialRefund);
    });

    test('失败 / 处理中 / 取消 → 不记账', () {
      expect(parse('支付未完成30.00元'), isNull);
      expect(parse('支付结果确认中30.00元'), isNull);
      expect(parse('订单已取消30.00元'), isNull);
    });

    test('先用后付 / 免密 / 自动扣款 → 支出', () {
      expect(parse('免密支付成功30.00元')!.type, TxType.expense);
      expect(parse('自动扣款成功30.00元')!.type, TxType.expense);
    });
  });

  group('④ 账户线索、备注清洗与报销', () {
    test('账户线索与卡尾号提取', () {
      final insight = RecordRules.analyze('付款方式:微信零钱 尾号1234 支付成功30.00元');
      expect(insight.assetHint, isNotEmpty);
      expect(insight.tailDigits, '1234');
    });

    test('OCR 无效行过滤与尾部导航截断', () {
      final remark = RecordRules.cleanRemark(
          '星巴克咖啡\n每日必减\n预计送达\n首页\n我的');
      expect(remark, '星巴克咖啡');
    });

    test('可报销标记', () {
      final c = parse('付款成功30.00元，可报销');
      expect(c!.reimburseStatus, 1);
    });

    test('普通支出不标报销', () {
      expect(parse('付款成功30.00元')!.reimburseStatus, 0);
    });
  });

  group('⑤ 自定义分类参与匹配', () {
    test('用户自建分类名命中', () {
      NotificationParser.customCategoryNames[TxType.expense] = <(String, String)>[
        ('custom:0:打车', '打车'),
      ];
      expect(parse('付款成功30.00元，滴滴打车')!.categoryKey,
          'custom:0:打车');
    });

    test('长名优先于短名', () {
      NotificationParser.customCategoryNames[TxType.expense] = <(String, String)>[
        ('custom:0:打车', '打车'),
        ('custom:0:打车高速费', '打车高速费'),
      ];
      expect(parse('付款成功30.00元，打车高速费')!.categoryKey,
          'custom:0:打车高速费');
    });
  });

  group('⑥ 去重标记', () {
    test('同金额同方向同来源同分钟 → 相同 billMark', () {
      final a = parse('付款成功30.00元')!;
      final b = parse('付款成功30.00元')!;
      expect(a.billMark, b.billMark);
      expect(a.billMark, isNotEmpty);
    });

    test('金额不同 / 分钟不同 → billMark 不同', () {
      final a = parse('付款成功30.00元')!;
      final b = parse('付款成功31.00元')!;
      final c = parse('付款成功30.00元', time: t.add(const Duration(minutes: 1)))!;
      expect(a.billMark, isNot(b.billMark));
      expect(a.billMark, isNot(c.billMark));
    });
  });

  group('⑦ 落库链路（第二道去重 / 报销 / 强制记录）', () {
    late Database db;
    late TransactionRepository txRepo;
    late AccountBookRepository bookRepo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sqfliteFfiInit();
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.execute('PRAGMA foreign_keys = ON');
      await DatabaseHelper.instance.executeScript(
          db, File('assets/db/schema.sql').readAsStringSync());
      txRepo = TransactionRepository(db);
      bookRepo = AccountBookRepository(db);
    });

    tearDown(() async => db.close());

    RawNotificationItem item(
      String id,
      String text,
      DateTime time, {
      String? action,
    }) =>
        RawNotificationItem.fromMap({
          'id': id,
          'package': 'com.tencent.mm',
          'title': '微信支付',
          'text': text,
          'time': time.millisecondsSinceEpoch,
          if (action != null) 'action': action,
        });

    test('第二道去重：同金额同备注但间隔 10 分钟（超出 5 分钟窗口）', () async {
      final first = await AutoRecordService.recordItems(
        [item('n1', '付款成功30.00元，收款方星巴克', t)],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(first, 1);
      final second = await AutoRecordService.recordItems(
        [
          item('n2', '支付成功30.00元，收款方星巴克',
              t.add(const Duration(minutes: 10)))
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(second, 0, reason: '同金额同备注应由第二道去重拦截');
    });

    test('用户明确「再记一笔」绕过全部去重', () async {
      final count = await AutoRecordService.recordItems(
        [
          item('n1', '付款成功30.00元，收款方星巴克', t),
          item('n2', '付款成功30.00元，收款方星巴克', t, action: 'record'),
        ],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 2);
    });

    test('可报销标记写入数据库', () async {
      final count = await AutoRecordService.recordItems(
        [item('n1', '付款成功30.00元，可报销', t)],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(count, 1);
      final rows = await txRepo.all();
      expect(rows.single.reimburseStatus, 1);
    });
  });

  group('⑧ 服务自愈诊断（通道不可用降级）', () {
    test('诊断接口在无平台实现时返回空 Map', () async {
      final diag = await AutoRecordService.getAccessibilityDiagnostics();
      expect(diag, isA<Map<String, dynamic>>());
      expect(diag.isEmpty, isTrue);
    });
  });
}
