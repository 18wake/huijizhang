import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/services/notification_ad_exceptions.dart';
import 'package:huijizhang/data/services/notification_filter_rules.dart';
import 'package:huijizhang/data/services/notification_parser.dart';

/// 通知解析器纯逻辑测试：金额/方向/分类/商户/来源。
void main() {
  final time = DateTime(2026, 10, 16, 14, 30);

  AutoRecordCandidate? parse({
    String pkg = 'com.tencent.mm',
    String title = '微信支付',
    required String body,
  }) =>
      NotificationParser.parse(
        packageName: pkg,
        title: title,
        body: body,
        time: time,
      );

  group('金额与方向', () {
    test('微信付款通知 → 支出 30 元', () {
      final c = parse(body: '你已成功付款¥30.00，收款方星巴克咖啡');
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
      expect(c.type, TxType.expense);
      expect(c.source, '微信支付');
      expect(c.categoryKey, 'restaurant');
      expect(c.merchant, '星巴克咖啡');
      expect(c.note, '微信支付·星巴克咖啡');
    });

    test('支付宝「支付成功」→ 支出', () {
      final c = parse(
        pkg: 'com.eg.android.AlipayGphone',
        title: '支付宝',
        body: '支付成功-30.00元',
      );
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
      expect(c.type, TxType.expense);
      expect(c.source, '支付宝');
    });

    test('千分位金额：¥1,234.56 → 1234.56', () {
      final c = parse(body: '你已成功付款¥1,234.56，收款方苹果专卖店');
      expect(c, isNotNull);
      expect(c!.amount, 1234.56);
      expect(c.type, TxType.expense);
    });

    test('千分位金额：支出1,234.56元，余额千分位不误取', () {
      final c = parse(body: '付款成功，支出1,234.56元，余额10,000.00元');
      expect(c, isNotNull);
      expect(c!.amount, 1234.56);
    });

    test('银行短信：尾号与余额不误判为金额', () {
      final c = parse(
        pkg: 'com.android.mms',
        title: '工商银行',
        body: '您尾号1234的储蓄卡10月16日14:30支出(消费)人民币30.00元，余额123.45元',
      );
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
      expect(c.type, TxType.expense);
    });

    test('余额在前时跳过余额，取实付金额', () {
      final c = parse(body: '付款成功，余额123.45元，实付30.00元');
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
    });

    test('不从数字中间起跳（余额123.45 不取 23.45）', () {
      final c = parse(body: '付款成功，账户余额123.45元');
      // 该文案唯一数字是余额 → 保守不记
      expect(c, isNull);
    });

    test('收款通知 → 收入', () {
      final c = parse(title: '微信支付', body: '你已成功收款30.00元');
      expect(c, isNotNull);
      expect(c!.type, TxType.income);
      expect(c.amount, 30.0);
    });

    test('无金额 → null（保守不记）', () {
      expect(parse(body: '支付成功，商户已接单'), isNull);
    });

    test('无方向关键词 → 默认支出（尽量记录，首次直接记不标待确认）', () {
      final c = parse(body: '账单金额更新30.00元，请及时查看');
      expect(c, isNotNull);
      expect(c!.type, TxType.expense);
      expect(c.needsConfirm, isTrue);
      expect(c.note, isNot(contains('待确认')));
    });

    test('可用余额支付30元 → 取 30（余额排除不误伤）', () {
      final c = parse(body: '可用余额支付30元');
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
    });

    test('代扣/免密支付等新方向词 → 支出', () {
      final c = parse(body: '代扣30.00元成功');
      expect(c, isNotNull);
      expect(c!.type, TxType.expense);
      expect(c.needsConfirm, isFalse);
    });

    test('空通知 → null', () {
      expect(parse(body: ''), isNull);
    });
  });

  group('转账类型与分类', () {
    test('提现 → 转账 + withdraw', () {
      final c = parse(body: '你已提现100.00元至银行卡');
      expect(c, isNotNull);
      expect(c!.type, TxType.transfer);
      expect(c.categoryKey, 'withdraw');
      expect(c.amount, 100.0);
    });

    test('还款 → 转账 + repay', () {
      final c = parse(body: '本期信用卡还款300.00元，还款成功');
      expect(c, isNotNull);
      expect(c!.type, TxType.transfer);
      expect(c.categoryKey, 'repay');
    });

    test('转账 → 转账 + transfer，商户提取对方', () {
      final c = parse(body: '你已向张三转账30.00元');
      expect(c, isNotNull);
      expect(c!.type, TxType.transfer);
      expect(c.categoryKey, 'transfer');
      expect(c.merchant, '张三');
    });

    test('工资收入 → salary', () {
      final c = parse(
        pkg: 'com.eg.android.AlipayGphone',
        title: '支付宝',
        body: '收入(工资)人民币8000.00元',
      );
      expect(c, isNotNull);
      expect(c!.type, TxType.income);
      expect(c.categoryKey, 'salary');
      expect(c.amount, 8000.0);
    });

    test('红包收入 → redpacket', () {
      final c = parse(body: '你收到一个红包，金额5.00元');
      expect(c, isNotNull);
      expect(c!.type, TxType.income);
      expect(c.categoryKey, 'redpacket');
      expect(c.amount, 5.0);
    });

    test('外卖支出 → restaurant', () {
      final c = parse(body: '你已成功付款¥25.50，收款方美团外卖');
      expect(c!.categoryKey, 'restaurant');
    });

    test('无分类关键词 → other_expense 兜底', () {
      final c = parse(body: '你已成功付款¥12.00，收款方某某某商贸');
      expect(c!.categoryKey, 'other_expense');
    });
  });

  group('来源标签', () {
    test('已知包名映射来源', () {
      final c = parse(
        pkg: 'com.tencent.mobileqq',
        title: 'QQ钱包',
        body: '你已成功收款30.00元',
      );
      expect(c!.source, 'QQ钱包');
    });

    test('未知包名取标题前 8 字（去括号）', () {
      final c = parse(
        pkg: 'com.android.mms',
        title: '【招商银行】',
        body: '支出30.00元',
      );
      expect(c, isNotNull);
      expect(c!.source, '招商银行');
    });

    test('时间透传为账单时间', () {
      final c = parse(body: '你已成功付款¥30.00');
      expect(c!.time, time);
    });
  });

  group('广告与待支付过滤（0.6.0）', () {
    test('限时秒杀广告 → 不入账', () {
      expect(
        parse(title: 'XX商城', body: '限时秒杀！全场5折，最高立减100元，点击领取'),
        isNull,
      );
    });

    test('软件推销（额度/贷款广告）→ 不入账', () {
      expect(
        parse(title: 'XX金融', body: '您有50000元额度待领取，点击查看，0元购好礼'),
        isNull,
      );
    });

    test('待支付订单提醒 → 不入账', () {
      expect(
        parse(title: '支付宝', body: '你有一笔待支付订单30.00元，去支付'),
        isNull,
      );
    });

    test('还款提醒 → 不入账', () {
      expect(
        parse(title: '招商银行', body: '本期应还30.00元，最后还款日10月25日'),
        isNull,
      );
    });

    test('真实支付带优惠券 → 正常入账（广告词不误伤）', () {
      final c = parse(
        body: '支付成功30.00元，优惠券已抵扣5元',
      );
      expect(c, isNotNull);
      expect(c!.amount, 30.0);
    });

    test('skipReason 口径', () {
      expect(
        NotificationParser.skipReason('支付成功30元'),
        isNull,
      );
      expect(
        NotificationParser.skipReason(
          '限时抢购，最高立减50元',
        ),
        '广告/推销通知',
      );
      expect(
        NotificationParser.skipReason(
          '你有一笔订单待支付30元',
        ),
        '待支付/还款提醒（未发生交易）',
      );
    });

    test('支付宝积分金额绕过营销词，其他应用和待支付仍过滤', () {
      const text = '积分兑换，限时活动，支付金额¥12.00';
      expect(
        NotificationParser.skipReason(
          text,
          packageName: 'com.eg.android.AlipayGphone',
        ),
        isNull,
      );
      expect(
        NotificationParser.parse(
          packageName: 'com.eg.android.AlipayGphone',
          title: '支付宝',
          body: text,
          time: DateTime(2026, 12, 3),
        ),
        isNotNull,
      );
      expect(
        NotificationParser.skipReason(
          text,
          packageName: 'com.tencent.mm',
        ),
        '广告/推销通知',
      );
      expect(
        NotificationParser.skipReason(
          '积分兑换待支付¥12.00',
          packageName: 'com.eg.android.AlipayGphone',
        ),
        '待支付/还款提醒（未发生交易）',
      );
    });

    test('自定义应用例外只放行指定应用的营销词', () {
      const text = '积分活动，限时福利，金额¥12.00';
      const rules = <String, List<String>>{
        'com.example.wallet': <String>['积分'],
      };
      expect(
        NotificationParser.skipReason(
          text,
          packageName: 'com.example.wallet',
          adExceptions: rules,
        ),
        isNull,
      );
      expect(
        NotificationParser.skipReason(
          text,
          packageName: 'com.tencent.mm',
          adExceptions: rules,
        ),
        '广告/推销通知',
      );
      expect(
        NotificationParser.skipReason(
          '积分兑换待支付¥12.00',
          packageName: 'com.example.wallet',
          adExceptions: rules,
        ),
        '待支付/还款提醒（未发生交易）',
      );
    });

    test('应用例外配置可区分未设置、显式清空与损坏数据', () {
      expect(
        NotificationAdExceptions.decode(null),
        NotificationAdExceptions.defaults,
      );
      expect(NotificationAdExceptions.decode('{}'), isEmpty);
      expect(
        NotificationAdExceptions.decode('{bad json'),
        NotificationAdExceptions.defaults,
      );
    });

    test('共享规则覆盖交易提醒与立即领取，防止两端规则漂移', () {
      final shared = NotificationFilterRules.decode(
        File(NotificationFilterRules.assetPath).readAsStringSync(),
      );
      expect(shared.paymentDoneKeywords, contains('交易提醒'));
      expect(shared.adKeywords, contains('立即领取'));
      expect(NotificationFilterRules.builtIn.adKeywords, shared.adKeywords);
      expect(
        NotificationFilterRules.builtIn.pendingKeywords,
        shared.pendingKeywords,
      );
      expect(
        NotificationFilterRules.builtIn.paymentDoneKeywords,
        shared.paymentDoneKeywords,
      );
      expect(
        parse(title: '交易提醒', body: '红包支付0.01元，点击查看详情'),
        isNotNull,
      );
      expect(
        NotificationParser.skipReason(
          '立即领取30元优惠券',
        ),
        '广告/推销通知',
      );
    });
  });

  group('支付软件来源备注（0.6.0）', () {
    test('微信支付 → 备注含支付软件与商户', () {
      final c = parse(body: '你已成功付款¥30.00，收款方永辉超市');
      expect(c!.note, '微信支付·永辉超市');
    });

    test('银行短信识别银行名为来源', () {
      final c = parse(
        pkg: 'com.android.mms',
        title: '【工商银行】',
        body: '您尾号1234的储蓄卡支出(消费)人民币30.00元',
      );
      expect(c, isNotNull);
      expect(c!.source, '工商银行');
      expect(c.note, contains('工商银行'));
    });

    test('来源为空时兜底「支付通知」，备注仍非空', () {
      final c = parse(pkg: 'com.unknown.app', title: '', body: '支付成功30.00元');
      expect(c, isNotNull);
      expect(c!.source, '支付通知');
      expect(c.note, '支付通知');
    });
  });
}
