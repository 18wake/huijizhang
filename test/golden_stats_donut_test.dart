// 月度统计环形图视觉探针：内存库 + 真实 HomeController 渲染统计弹窗，
// 截取默认态与点选态两张 golden，肉眼核查现代环形图观感。
// 注意：sqflite FFI 是真实异步 IO，必须包在 tester.runAsync 里
// （widget 测试默认跑在 FakeAsync 区，真实 IO 永远等不到会超时）。
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huijizhang/core/constants/categories.dart';
import 'package:huijizhang/data/db/database_helper.dart';
import 'package:huijizhang/data/models/transaction.dart';
import 'package:huijizhang/data/repositories/transaction_repository.dart';
import 'package:huijizhang/state/home_controller.dart';
import 'package:huijizhang/ui/transaction/monthly_stats_sheet.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  testWidgets('golden: 月度统计环形图 默认态 + 点选态', (tester) async {
    late Database db;
    late TransactionRepository txRepo;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      final sql = File('assets/db/schema.sql').readAsStringSync();
      await DatabaseHelper.instance.executeScript(db, sql);
      txRepo = TransactionRepository(db);

      final now = DateTime.now();
      final data = <(String, String, double)>[
        ('restaurant', '餐饮', 500),
        ('shopping', '购物', 300),
        ('bus', '交通', 200),
        ('game', '娱乐', 120),
        ('phone', '通讯', 80),
        ('medical', '医疗', 40),
      ];
      for (final (key, name, amount) in data) {
        await txRepo.insert(Transaction(
          amount: amount,
          type: TxType.expense,
          categoryIcon: key,
          categoryName: name,
          billTime: now,
          accountBookId: 1,
        ));
      }
    });

    final controller = HomeController(txRepo);
    await tester.runAsync(() => controller.loadMonth(DateTime.now()));

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<HomeController>.value(value: controller),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true),
        home: Builder(builder: (context) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            showMonthlyStatsSheet(context);
          });
          return const Scaffold(body: SizedBox.expand());
        }),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/stats_donut_default.png'),
    );

    // 点第一段（12 点方向偏上）→ 选中态：中心显示餐饮明细
    // 页面上可能有多个 CustomPaint（Material 装饰等），按环形图 168px 尺寸精确定位
    Rect? chartRect;
    for (final element in find.byType(CustomPaint).evaluate()) {
      final r = tester.getRect(
        find.byElementPredicate((e) => identical(e, element)),
      );
      if (r.width == 168 && r.height == 168) {
        chartRect = r;
        break;
      }
    }
    expect(chartRect, isNotNull, reason: '未找到环形图 CustomPaint');
    await tester.tapAt(chartRect!.center + const Offset(0, -64));
    await tester.pump(const Duration(milliseconds: 120));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/stats_donut_selected.png'),
    );

    await tester.runAsync(() => db.close());
  });
}
