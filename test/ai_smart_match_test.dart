import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/services/ai_match_service.dart';
import 'package:huijizhang/data/services/ai_prompts.dart';
import 'package:huijizhang/data/services/ai_service.dart';
import 'package:huijizhang/data/services/notification_parser.dart';
import 'package:huijizhang/data/services/record_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// AI 智能匹配测试：本地优先决策 + 置信度阈值 + 安全约束 + 失败回退。
/// 用本机 HTTP server 模拟 OpenAI 兼容接口，不联网。
void main() {
  final t = DateTime(2026, 10, 16, 14, 30);
  late HttpServer server;
  String reply = '';
  int requests = 0;
  Map<String, dynamic>? lastPayload;

  AutoRecordCandidate parse(String body, {String? pageType}) =>
      NotificationParser.parse(
        packageName: 'com.tencent.mm',
        title: '微信支付',
        body: body,
        time: t,
        pageType: pageType,
      )!;

  Future<void> configureAi() async {
    await AiService.save(AiConfig(
      enabled: true,
      baseUrl: 'http://127.0.0.1:${server.port}/v1',
      token: 'test-token',
      model: 'test-model',
    ));
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    NotificationParser.customCategoryNames.clear();
    reply = '';
    requests = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // AiService 有静态配置缓存，每个用例显式重置为「未启用」，避免串味。
    await AiService.save(const AiConfig());
    await AiMatchService.setEnabled(true);
    server.listen((req) async {
      requests++;
      lastPayload = jsonDecode(await utf8.decoder.bind(req).join())
          as Map<String, dynamic>;
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(<String, Object>{
        'choices': <Object>[
          <String, Object>{
            'message': <String, Object>{'content': reply},
          }
        ],
      }));
      await req.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  group('① 文本相似度', () {
    test('完全相同 / 包含 / 无关', () {
      expect(TextSimilarity.score('打车', '打车'), 1.0);
      expect(TextSimilarity.score('滴滴打车', '打车'), 0.85);
      expect(TextSimilarity.score('星巴克咖啡', '地铁'), lessThan(0.5));
    });

    test('低于阈值不命中，加分项可抬高', () {
      const candidates = <String, String>{'a': '星巴克', 'b': '咖啡'};
      expect(TextSimilarity.bestMatch(candidates, '无关文本'), isNull);
      // 两者原本同为包含关系 0.85，给 b 加分后应由 b 胜出。
      final hit = TextSimilarity.bestMatch(
        candidates,
        '星巴克咖啡',
        bonuses: const <String, double>{'b': 0.1},
      );
      expect(hit?.key, 'b');
      expect(hit!.score, greaterThan(0.9));
    });
  });

  group('② 本地置信度与跳过决策', () {
    test('高置信支付成功页 → 本地置信度 1.0', () {
      final c = parse('你已成功付款¥30.00，收款方星巴克咖啡', pageType: 'WeChatPaySuccess');
      final insight = RecordRules.analyze('微信支付\n你已成功付款¥30.00，收款方星巴克咖啡',
          pageType: 'WeChatPaySuccess');
      expect(AiMatchService.localConfidence(c, insight), 1.0);
    });

    test('信息不足页 → 置信度低', () {
      final c = parse('账单金额更新30.00元，请及时查看');
      final insight = RecordRules.analyze('微信支付\n账单金额更新30.00元，请及时查看');
      expect(AiMatchService.localConfidence(c, insight), lessThan(0.8));
    });

    test('本地高置信 → 跳过 AI，不发请求', () async {
      await configureAi();
      final c = parse('你已成功付款¥30.00，收款方星巴克咖啡', pageType: 'WeChatPaySuccess');
      final outcome = await AiMatchService.run(
        fallback: c,
        title: '微信支付',
        pageText: '你已成功付款¥30.00，收款方星巴克咖啡',
        pageType: 'WeChatPaySuccess',
      );
      expect(outcome.stage, 'local');
      expect(outcome.applied, isFalse);
      expect(outcome.reason, contains('已足够'));
      expect(requests, 0);
    });

    test('AI 增强未开启 / 开关关闭 / 用户已选分类 → 均跳过', () async {
      final c = parse('账单金额更新30.00元，请及时查看');
      final args = <String, Object>{
        'fallback': c,
        'title': '微信支付',
        'pageText': '账单金额更新30.00元，请及时查看',
      };
      // 未开启 AI 增强
      var o = await AiMatchService.run(
        fallback: c,
        title: '微信支付',
        pageText: '账单金额更新30.00元，请及时查看',
      );
      expect(o.reason, 'AI 增强未开启');
      await configureAi();
      // 关闭智能匹配
      await AiMatchService.setEnabled(false);
      o = await AiMatchService.run(
        fallback: c,
        title: '微信支付',
        pageText: '账单金额更新30.00元，请及时查看',
      );
      expect(o.reason, '智能匹配已关闭');
      await AiMatchService.setEnabled(true);
      // 用户已选分类
      o = await AiMatchService.run(
        fallback: c,
        title: '微信支付',
        pageText: '账单金额更新30.00元，请及时查看',
        userChoseCategory: true,
      );
      expect(o.reason, '用户已选分类');
      expect(requests, 0);
      expect(args, isNotEmpty); // 参数构造无误
    });
  });

  group('③ 大模型结果采纳与拒绝', () {
    setUp(() async {
      await configureAi();
      await AiMatchService.setEnabled(true);
    });

    Future<AiMatchOutcome> runLow() => AiMatchService.run(
          fallback: parse('账单金额更新30.00元，请及时查看'),
          title: '微信支付',
          pageText: '账单金额更新30.00元，请及时查看',
        );

    test('模型判定未支付时阻止入账', () async {
      reply = '{"amount":30,"type":"expense","category":"shopping",'
          '"confidence":0.95,"should_record":false,"status":"pending"}';
      final outcome = await runLow();
      expect(outcome.shouldRecord, isFalse);
      expect(outcome.stage, 'blocked');
    });

    test('置信度超出范围不能采纳', () async {
      reply = '{"amount":30,"type":"expense","category":"shopping",'
          '"confidence":12}';
      expect((await runLow()).applied, isFalse);
    });

    test('类型不可通过包含字符串绕过校验', () async {
      reply = '{"amount":30,"type":"fake_income","category":"shopping",'
          '"confidence":0.95}';
      expect((await runLow()).applied, isFalse);
    });

    test('页面特征与分类账户进入提示词', () {
      final prompt = AiPrompts.smartMatch(
          title: '美团',
          pageText: '费用申诉 车辆报修 骑行12分30秒',
          local: '金额=3.5',
          localConfidence: 0.4,
          pageType: 'MeiTuanBikeOrderDetail',
          categories: ['bus'],
          wallets: ['交通卡']);
      expect(prompt, contains('MeiTuanBikeOrderDetail'));
      expect(prompt, contains('交通卡'));
      expect(prompt, contains('should_record'));
      expect(prompt, contains('汇记账业务场景'));
    });

    test('未完成交易不需要先猜一个金额', () async {
      reply = '{"should_record":false,"status":"pending","confidence":0.95}';
      final outcome = await runLow();
      expect(outcome.shouldRecord, isFalse);
    });

    test('专用系统指令通过独立消息发送', () async {
      reply = '{"amount":30,"type":"expense","category":"shopping",'
          '"confidence":0.95}';
      await runLow();
      final messages = lastPayload!['messages'] as List<dynamic>;
      expect(messages.first['role'], 'system');
      expect(messages.first['content'], contains('汇记账'));
      expect(messages.last['role'], 'user');
    });

    test('只允许选择实际提供的自定义钱包', () async {
      reply = '{"amount":30,"type":"expense","category":"shopping",'
          '"wallet":"生活费卡","confidence":0.95}';
      final outcome = await AiMatchService.run(
          fallback: parse('账单金额更新30.00元，请及时查看'),
          title: '支付',
          pageText: '账单金额更新30.00元，请及时查看',
          walletNames: ['生活费卡']);
      expect(outcome.candidate.aiWalletHint, '生活费卡');
    });

    test('金额修正没有原文依据时拒绝', () async {
      reply = '{"amount":29,"type":"expense","category":"shopping",'
          '"confidence":0.95}';
      final outcome = await runLow();
      expect(outcome.applied, isFalse);
      expect(outcome.reason, contains('原文证据'));
    });

    test('金额修正有实付证据才采纳', () async {
      reply = '{"amount":29,"type":"expense","category":"shopping",'
          '"amount_evidence":"实付29.00元","confidence":0.95}';
      final outcome = await AiMatchService.run(
          fallback: parse('账单金额更新30.00元，请及时查看'),
          title: '微信支付',
          pageText: '账单金额更新30.00元，请及时查看，实付29.00元');
      expect(outcome.applied, isTrue);
      expect(outcome.candidate.amount, 29);
    });

    test('引用中只有优惠金额不能改成交价', () async {
      reply = '{"amount":25,"type":"expense","category":"shopping",'
          '"amount_evidence":"优惠25元，实付30元","confidence":0.95}';
      final outcome = await AiMatchService.run(
          fallback: parse('账单金额更新30.00元，请及时查看'),
          title: '支付',
          pageText: '优惠25元，实付30元');
      expect(outcome.applied, isFalse);
    });

    test('方向修正必须引用对应资金动作', () async {
      reply = '{"amount":30,"type":"income","category":"salary",'
          '"type_evidence":"支付成功","confidence":0.95}';
      final outcome = await AiMatchService.run(
          fallback: parse('账单金额更新30.00元，请及时查看'), title: '支付', pageText: '支付成功');
      expect(outcome.applied, isFalse);
    });

    test('自定义分类与方向一致时可采纳', () async {
      NotificationParser.customCategoryNames[0] = [('custom_coffee', '咖啡')];
      reply = '{"amount":30,"type":"expense","category":"custom_coffee",'
          '"confidence":0.95}';
      expect((await runLow()).candidate.categoryKey, 'custom_coffee');
    });

    test('收入分类不能用于支出', () async {
      reply = '{"amount":30,"type":"expense","category":"salary",'
          '"confidence":0.95}';
      expect((await runLow()).candidate.categoryKey, 'other_expense');
    });

    test('高置信度且金额合理 → 采纳，保留全部扩展字段', () async {
      reply = '{"amount":30.00,"type":"expense","category":"restaurant",'
          '"merchant":"星巴克","wallet":"wechat","confidence":0.92,'
          '"reason":"页面明确为餐饮消费"}';
      final outcome = await runLow();
      expect(outcome.applied, isTrue);
      expect(outcome.stage, 'ai');
      expect(outcome.aiConfidence, 0.92);
      expect(outcome.candidate.categoryKey, 'restaurant');
      expect(outcome.candidate.merchant, '星巴克');
      // copyWith 必须保留上一轮的扩展字段
      final base = parse('账单金额更新30.00元，请及时查看');
      expect(outcome.candidate.billMark, base.billMark);
      expect(outcome.candidate.pageKind, base.pageKind);
      expect(outcome.candidate.reimburseStatus, base.reimburseStatus);
      expect(requests, 1);
    });

    test('置信度不足 → 拒绝并回退本地', () async {
      reply = '{"amount":30.00,"type":"expense","category":"restaurant",'
          '"merchant":"","wallet":"unknown","confidence":0.31,"reason":"信息不足"}';
      final outcome = await runLow();
      expect(outcome.applied, isFalse);
      expect(outcome.stage, 'rejected');
      expect(outcome.reason, contains('置信度'));
      expect(outcome.candidate.categoryKey, 'other_expense');
    });

    test('金额偏差过大 → 拒绝', () async {
      reply = '{"amount":3000.00,"type":"expense","category":"restaurant",'
          '"merchant":"","wallet":"unknown","confidence":0.95,"reason":"误读"}';
      final outcome = await runLow();
      expect(outcome.applied, isFalse);
      expect(outcome.reason, contains('金额偏差'));
      expect(outcome.candidate.amount, 30.0);
    });

    test('非法分类 key → 沿用本地分类', () async {
      reply = '{"amount":30.00,"type":"expense","category":"HACKED_KEY",'
          '"merchant":"","wallet":"unknown","confidence":0.9,"reason":""}';
      final outcome = await runLow();
      expect(outcome.applied, isTrue);
      expect(outcome.candidate.categoryKey, 'other_expense');
    });

    test('结果格式非法 → 拒绝', () async {
      reply = '这不是 JSON';
      final outcome = await runLow();
      expect(outcome.applied, isFalse);
      expect(outcome.stage, 'rejected');
      expect(outcome.reason, '结果格式非法');
    });

    test('提示词只吃无障碍文本、含置信度字段，不含 OCR 槽位', () {
      final p = AiPrompts.smartMatch(
        title: '微信支付',
        pageText: '付款成功30.00元',
        local: '金额=30.0',
        localConfidence: 0.35,
      );
      expect(p, contains('"confidence"'));
      expect(p, contains('无障碍页面文本：付款成功30.00元'));
      expect(p, contains('本地置信度：0.35'));
      expect(p, isNot(contains('OCR')));
      expect(p, isNot(contains('截图')));
    });
  });

  group('④ 开关持久化', () {
    test('默认开启，写入后可读回', () async {
      expect(await AiMatchService.isEnabled(), isTrue);
      await AiMatchService.setEnabled(false);
      expect(await AiMatchService.isEnabled(), isFalse);
    });
  });

  group('⑤ 候选修正副本', () {
    test('copyWith 未指定字段全部沿用', () {
      final c = parse('付款成功30.00元，可报销，尾号1234');
      final copy = c.copyWith(amount: 31.0);
      expect(copy.amount, 31.0);
      expect(copy.type, c.type);
      expect(copy.reimburseStatus, c.reimburseStatus);
      expect(copy.tailDigits, c.tailDigits);
      expect(copy.billMark, c.billMark);
      expect(copy.status, c.status);
      expect(copy.pageKind, c.pageKind);
      expect(c.amount, 30.0);
    });
  });
}
