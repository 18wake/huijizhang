import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/repositories/account_book_repository.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/data/services/ai_prompts.dart';
import 'package:huijizhang/data/services/ai_service.dart';
import 'package:huijizhang/data/services/auto_record_service.dart';
import 'package:huijizhang/data/services/record_rules.dart';
import 'package:huijizhang/data/services/screenshot_ai_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

/// 截图 AI 识别记账（独立功能）测试。
/// 本机 HTTP server 模拟多模态接口，不联网、不内置 OCR 模型。
void main() {
  late HttpServer server;
  String reply = '';
  String lastBody = '';
  String lastPath = '';
  Completer<void>? pause;
  Completer<void>? received;

  const okReply = '{"amount":30.00,"type":"expense","category":"restaurant",'
      '"merchant":"星巴克","ocrText":"付款成功 ¥30.00 星巴克",'
      '"confidence":0.93,"reason":"截图为餐饮支付成功页"}';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AiService.save(const AiConfig()); // 重置静态配置缓存
    pause = received = null;
    reply = okReply;
    lastBody = '';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      lastBody = await utf8.decoder.bind(req).join();
      lastPath = req.uri.path;
      if (received?.isCompleted == false) received!.complete();
      await pause?.future;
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

  Future<void> configureAi() => AiService.save(AiConfig(
        enabled: true,
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        token: 'test-token',
        model: 'test-vision',
      ));

  group('① 两条链路互不混淆（提示词层）', () {
    test('截图识别提示词含 ocrText，且不涉及无障碍', () {
      final p = AiPrompts.screenshotBill();
      expect(p, contains('"ocrText"'));
      expect(p, contains('截图'));
      expect(p, isNot(contains('无障碍')));
    });

    test('智能匹配提示词只讲无障碍文本，不含 OCR / 截图', () {
      final p = AiPrompts.smartMatch(
        title: '微信支付',
        pageText: '付款成功30.00元',
        local: '金额=30.0',
        localConfidence: 0.35,
      );
      expect(p, contains('无障碍页面文本'));
      expect(p, isNot(contains('OCR')));
      expect(p, isNot(contains('截图')));
    });
  });

  group('② 回复解析与候选转换', () {
    test('正常回复解析出全部字段', () {
      final bill = ScreenshotAiService.parseReply(okReply);
      expect(bill, isNotNull);
      expect(bill!.amount, 30.0);
      expect(bill.type, TxType.expense);
      expect(bill.categoryKey, 'restaurant');
      expect(bill.merchant, '星巴克');
      expect(bill.ocrText, contains('付款成功'));
      expect(bill.confidence, 0.93);
      expect(bill.usable, isTrue);
    });

    test('markdown 代码块包装也能解析', () {
      final bill = ScreenshotAiService.parseReply('```json\n$okReply\n```');
      expect(bill?.amount, 30.0);
    });

    test('非法分类 key 回落兜底分类', () {
      final bill = ScreenshotAiService.parseReply(
          okReply.replaceAll('"category":"restaurant"', '"category":"HACKED"'));
      expect(bill?.categoryKey, 'other_expense');
    });

    test('低置信度 / 非法 JSON / 非正金额', () {
      expect(
        ScreenshotAiService.parseReply(
                okReply.replaceAll('"confidence":0.93', '"confidence":0.2'))!
            .usable,
        isFalse,
      );
      expect(ScreenshotAiService.parseReply('不是 JSON'), isNull);
      expect(
        ScreenshotAiService.parseReply(
            okReply.replaceAll('"amount":30.00', '"amount":0')),
        isNull,
      );
    });

    test('toCandidate 标注来源与页面类别，不携带通知去重语义', () {
      final bill = ScreenshotAiService.parseReply(okReply)!;
      final c = ScreenshotAiService.toCandidate(bill);
      expect(c.source, '截图识别');
      expect(c.pageKind, PageKind.detail);
      expect(c.status, TxStatus.success);
      expect(c.cleanRemark, contains('付款成功'));
      expect(c.needsConfirm, isFalse);
      expect(c.billMark, contains('截图识别'));
    });
  });

  group('③ 多模态识别通道', () {
    test('图片识别：请求体带 image_url data URL', () async {
      await configureAi();
      final dir = await Directory.systemTemp.createTemp('shot_test');
      final file = File('${dir.path}${Platform.pathSeparator}shot.png');
      await file.writeAsBytes(<int>[137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]);
      final bill = await ScreenshotAiService.recognize(file.path);
      expect(bill, isNotNull);
      expect(bill!.amount, 30.0);
      expect(lastBody, contains('image_url'));
      expect(lastBody, contains('data:image/png;base64,'));
      expect(lastBody, contains('"type":"text"'));
      await dir.delete(recursive: true);
    });

    test('图片模型不支持时，提取本机文字再请求纯文本模型', () async {
      await configureAi();
      final dir = await Directory.systemTemp.createTemp('ocr_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/shot.img');
      await file.writeAsBytes([137, 80, 78, 71, 13, 10, 26, 10]);
      reply = '不支持图片';
      var called = false;
      final bill = await ScreenshotAiService.recognize(file.path,
          extractText: (path) async {
        called = true;
        expect(path, file.path);
        expect(lastBody, contains('data:image/png;base64,'));
        reply = okReply;
        return '本机文字：星巴克 30.00';
      });
      expect(called, isTrue);
      expect(bill?.categoryKey, 'restaurant');
      expect(lastBody, contains('本机文字'));
      expect(lastBody, isNot(contains('image_url')));
    });

    test('完整地址不重复拼接，连接测试拒绝空回复，图标可生成并渲染', () async {
      await configureAi();
      final c = await AiService.config();
      await AiService.save(
          c.copyWith(baseUrl: '${c.baseUrl}/chat/completions/'));
      reply = '';
      expect(await AiService.testConnection(), contains('失败'));
      expect(lastPath, '/v1/chat/completions');
      reply =
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><circle cx="8" cy="8" r="6"/></svg>';
      expect(await AiService.generateIcon('圆形'), contains('<circle'));
    });

    test('转账和跨方向分类只能落到当前方向，兼容金额字符串', () {
      final transfer = ScreenshotAiService.parseReply(
          '{"type":"转账","amount":"￥1,234.50","category":"restaurant"}');
      expect(transfer?.categoryKey, 'transfer');
      expect(transfer?.amount, 1234.5);
      expect(
          ScreenshotAiService.parseReply(
                  '{"type":"income","amount":4,"category":"restaurant"}')
              ?.categoryKey,
          'other_income');
      expect(
          ScreenshotAiService.parseReply(
              '{"type":"income","amount":"Infinity"}'),
          isNull);
    });

    test('未开启 AI 时不发请求', () async {
      final bill = await ScreenshotAiService.recognize('/not/exist.png');
      expect(bill, isNull);
      expect(lastBody, isEmpty);
    });

    test('手动文字兜底解析', () async {
      await configureAi();
      final bill =
          await ScreenshotAiService.recognizeText('付款成功 ¥30.00 收款方 星巴克咖啡');
      expect(bill, isNotNull);
      expect(bill!.amount, 30.0);
      expect(lastBody, contains('截图文字'));
    });

    test('模型返回垃圾时返回 null', () async {
      await configureAi();
      reply = '模型不支持图片';
      expect(await ScreenshotAiService.recognizeText('付款成功30元'), isNull);
    });
  });

  group('④ 独立入账', () {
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

    test('截图账单落库：带图片路径、AI 标记与识别来源', () async {
      final bill = ScreenshotAiService.parseReply(okReply)!;
      final candidate = ScreenshotAiService.toCandidate(bill);
      final id = await AutoRecordService.recordScreenshotBill(
        candidate: candidate,
        imagePath: '/tmp/shot.png',
        transactions: txRepo,
        books: bookRepo,
      );
      expect(id, greaterThan(0));
      final saved = await txRepo.byId(id);
      expect(saved, isNotNull);
      expect(saved!.amount, 30.0);
      expect(saved.type, TxType.expense);
      expect(saved.categoryIcon, 'restaurant');
      expect(saved.imagePath, '/tmp/shot.png');
      expect(saved.aiAssisted, isTrue);
      expect(saved.note, contains('截图识别'));
      expect(saved.note, contains('AI 精析'));
    });

    for (final scenario in [
      '正常',
      '用户编辑',
      '已删除',
      '金额不符',
      '关闭开关',
      '手选其他',
      '低置信度',
      '仅文字'
    ]) {
      test('自动记账先入账再分类：$scenario', () async {
        await configureAi();
        final prefs = await SharedPreferences.getInstance();
        if (scenario != '仅文字') {
          await prefs.setBool('ai_auto_receipt_image', true);
        }
        final dir = await Directory.systemTemp.createTemp('hjz_receipt');
        final file = File('${dir.path}/receipt.png');
        await file.writeAsBytes([137, 80, 78, 71, 13, 10, 26, 10]);
        pause = Completer<void>();
        received = Completer<void>();
        addTearDown(() async {
          if (!pause!.isCompleted) pause!.complete();
          await AutoRecordService.waitForClassification();
          await dir.delete(recursive: true);
        });
        final item = RawNotificationItem(
            id: 'id',
            captureId: 'receipt-1',
            packageName: 'com.tencent.mm',
            title: '微信支付',
            text: '支付成功 ¥30.00',
            time: DateTime(2026, 12, 14, 10),
            pageType: 'WeChatPaySuccess',
            ruleSuccessPage: true,
            ruleAmount: 30,
            ruleType: 0,
            screenshotPath: file.path,
            category: scenario == '手选其他' ? 'other_expense' : null);
        final count = await AutoRecordService.recordItems([item],
                transactions: txRepo, books: bookRepo)
            .timeout(const Duration(seconds: 3));
        expect(count, 1);
        final row = (await txRepo.all()).single;
        expect(row.categoryIcon, 'other_expense');
        expect(row.aiAssisted, false);
        if (scenario == '手选其他') {
          await AutoRecordService.waitForClassification();
          expect(lastBody, isEmpty);
          return;
        }
        await received!.future.timeout(const Duration(seconds: 3));
        expect(lastBody.contains('image_url'), scenario != '仅文字');
        if (scenario == '用户编辑') {
          await txRepo
              .update(row.copyWith(categoryIcon: 'bus', categoryName: '交通'));
        }
        if (scenario == '已删除') await txRepo.softDelete(row.id!);
        if (scenario == '金额不符') reply = okReply.replaceFirst('30.00', '31.00');
        if (scenario == '低置信度') reply = okReply.replaceFirst('0.93', '0.40');
        if (scenario == '关闭开关') {
          await prefs.setBool('ai_auto_receipt_image', false);
        }
        pause!.complete();
        await AutoRecordService.waitForClassification();
        final saved = await txRepo.byId(row.id!);
        if (scenario == '已删除') {
          expect(saved, isNull);
          return;
        }
        final success = scenario == '正常' || scenario == '仅文字';
        expect(
            saved!.categoryIcon,
            success
                ? 'restaurant'
                : scenario == '用户编辑'
                    ? 'bus'
                    : 'other_expense');
        expect(saved.aiAssisted, success);
        expect(saved.amount, row.amount);
        expect(saved.note, row.note);
        expect(saved.wallet, row.wallet);
        expect(saved.billTime, row.billTime);
      });
    }

    test('独立功能不走防重复：同金额可连续入账两笔', () async {
      final bill = ScreenshotAiService.parseReply(okReply)!;
      final candidate = ScreenshotAiService.toCandidate(bill);
      final first = await AutoRecordService.recordScreenshotBill(
        candidate: candidate,
        imagePath: '/tmp/a.png',
        transactions: txRepo,
        books: bookRepo,
      );
      final second = await AutoRecordService.recordScreenshotBill(
        candidate: candidate,
        imagePath: '/tmp/b.png',
        transactions: txRepo,
        books: bookRepo,
      );
      expect(first, greaterThan(0));
      expect(second, greaterThan(0));
      expect((await txRepo.all()).length, 2);
    });
  });
}
