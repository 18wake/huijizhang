import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/ai_match_service.dart';
import 'package:huijizhang/data/services/ai_service.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:huijizhang/data/services/screenshot_ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 静默记账 + AI 增强主开关联动测试。
void main() {
  final t = DateTime(2026, 10, 16, 14, 30);
  late HttpServer server;
  int requests = 0;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AiService.save(const AiConfig()); // 重置静态配置缓存
    requests = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests++;
      await utf8.decoder.bind(req).join();
      req.response.statusCode = 200;
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode(<String, Object>{
        'choices': <Object>[
          <String, Object>{
            'message': <String, Object>{
              'content': '{"amount":30.0,"type":"expense",'
                  '"category":"restaurant","merchant":"",'
                  '"ocrText":"付款成功","confidence":0.9,"reason":""}',
            },
          }
        ],
      }));
      await req.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  AiConfig aiConfig({bool enabled = true}) => AiConfig(
        enabled: enabled,
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        token: 't',
        model: 'm',
      );

  group('① 静默记账开关', () {
    test('默认关闭，写入后可读回', () async {
      expect(await AutoRecordService.isSilentRecordEnabled(), isFalse);
      await AutoRecordService.setSilentRecordEnabled(true);
      expect(await AutoRecordService.isSilentRecordEnabled(), isTrue);
      expect(
        SharedPreferences.getInstance()
            .then((p) => p.getBool('settings.silent_record_enabled')),
        completion(isTrue),
      );
    });

    test('fromMap 读取 silent 标记，缺失时默认 false', () {
      final base = <String, Object>{
        'id': 'n1',
        'package': 'com.tencent.mm',
        'title': '微信支付',
        'text': '付款成功30.00元',
        'time': t.millisecondsSinceEpoch,
      };
      expect(RawNotificationItem.fromMap(base).silent, isFalse);
      expect(
        RawNotificationItem.fromMap(<String, Object>{...base, 'silent': true})
            .silent,
        isTrue,
      );
    });
  });

  group('② 静默时不弹「待补分类」二次面板', () {
    late Database db;
    late TransactionRepository txRepo;
    late AccountBookRepository bookRepo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      sqfliteFfiInit();
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.execute('PRAGMA foreign_keys = ON');
      await DatabaseHelper.instance
          .executeScript(db, File('assets/db/schema.sql').readAsStringSync());
      txRepo = TransactionRepository(db);
      bookRepo = AccountBookRepository(db);
    });

    tearDown(() async => db.close());

    RawNotificationItem item(String id, {required bool silent}) =>
        RawNotificationItem.fromMap({
          'id': id,
          'package': 'com.tencent.mm',
          'title': '微信支付',
          'text': '付款成功30.00元，收款方星巴克',
          'time': t.millisecondsSinceEpoch,
          'shown': false,
          'silent': silent,
        });

    for (final scenario in [
      '商户',
      '备注',
      '方向修正',
      '尚未授权',
      '拒绝',
      '通知拒绝',
      '通知兜底',
      '无障碍',
      '匹配关闭',
      '手动分类'
    ]) {
      test('静默分类：$scenario', () async {
        await AiService.save(aiConfig());
        await AutoRecordService.setSilentRecordEnabled(true);
        if (scenario != '尚未授权') {
          await AutoRecordService.setSilentAiConsent(!scenario.endsWith('拒绝'));
        }
        if (scenario == '匹配关闭') await AiMatchService.setEnabled(false);
        final notification = scenario.startsWith('通知');
        final event = RawNotificationItem(
          id: 'silent',
          packageName: 'com.tencent.mm',
          title: '微信支付',
          text: '支付成功30.00元',
          time: t,
          shown: false,
          silent: true,
          pageType: notification ? null : 'WeChatPaySuccess',
          ruleAmount: notification ? null : 30,
          ruleType: scenario == '方向修正' ? 1 : 0,
          ruleMerchant: scenario == '商户' ? '星巴克' : null,
          ruleRemark: scenario == '备注'
              ? '地铁'
              : scenario == '方向修正'
                  ? '工资'
                  : null,
          category: scenario == '手动分类' ? 'other_expense' : null,
          ruleSuccessPage: !notification,
        );
        await AutoRecordService.recordItems([event],
            transactions: txRepo, books: bookRepo);
        await AutoRecordService.waitForClassification();
        final row = (await txRepo.all()).single;
        final ai = scenario == '通知兜底' || scenario == '无障碍';
        expect(requests, ai ? 1 : 0);
        expect(row.aiAssisted, ai);
        expect(
            row.categoryIcon,
            switch (scenario) {
              '商户' || '通知兜底' || '无障碍' => 'restaurant',
              '备注' => 'bus',
              '方向修正' => 'salary',
              _ => 'other_expense'
            });
      });
    }

    test('弹窗未展示且非静默 → 记待补分类', () async {
      await AutoRecordService.recordItems(
        [item('n1', silent: false)],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(await AutoRecordService.getPendingClassify(), hasLength(1));
    });

    test('静默记账 → 不记待补分类（不产生二次弹窗）', () async {
      await AutoRecordService.recordItems(
        [item('n1', silent: true)],
        transactions: txRepo,
        books: bookRepo,
      );
      expect(await AutoRecordService.getPendingClassify(), isEmpty);
      expect((await txRepo.all()), hasLength(1));
    });
  });

  group('③ AI 增强主开关：子功能强制关闭', () {
    test('智能匹配：主开关关闭时有效状态为 false（子开关仍为 true）', () async {
      await AiMatchService.setEnabled(true);
      expect(await AiMatchService.isEnabled(), isTrue);
      expect(await AiMatchService.isEffectiveEnabled(), isFalse);
      await AiService.save(aiConfig(enabled: true));
      expect(await AiMatchService.isEffectiveEnabled(), isTrue);
    });

    test('截图识别：有效状态跟随主开关，关闭时不发任何请求', () async {
      expect(await ScreenshotAiService.isEffectiveEnabled(), isFalse);
      final bill = await ScreenshotAiService.recognizeText('付款成功30.00元');
      expect(bill, isNull);
      expect(requests, 0);
      await AiService.save(aiConfig(enabled: true));
      expect(await ScreenshotAiService.isEffectiveEnabled(), isTrue);
      expect(await ScreenshotAiService.recognizeText('付款成功30.00元'), isNotNull);
      expect(requests, 1);
    });

    test('主开关重新开启后，智能匹配恢复用户上次偏好', () async {
      await AiMatchService.setEnabled(false);
      await AiService.save(aiConfig(enabled: true));
      expect(await AiMatchService.isEffectiveEnabled(), isFalse);
      await AiMatchService.setEnabled(true);
      expect(await AiMatchService.isEffectiveEnabled(), isTrue);
    });
  });
}
