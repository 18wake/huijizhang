import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluid_glass/fluid_glass.dart';

import 'dart:async';

import 'app.dart';
import 'data/db/database_helper.dart';
import 'data/repositories/account_book_repository.dart';
import 'data/repositories/periodic_bill_repository.dart';
import 'data/repositories/transaction_repository.dart';
import 'data/repositories/wallet_repository.dart';
import 'data/services/ai_service.dart';
import 'data/services/auto_record_service.dart';
import 'data/services/backup_service.dart';
import 'data/services/hitokoto_service.dart';
import 'data/services/subscription_reminder_service.dart';
import 'state/custom_categories.dart';
import 'state/settings_controller.dart';

/// 启动入口：初始化本地数据库与本地设置 → 运行 App。
///
/// 全程无网络请求：数据只在本机 SQLite / SharedPreferences 中读写。
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FluidGlass.ensureInitialized();

  // 预热本地库（首次启动会执行 assets/db/schema.sql 建表）
  final db = await DatabaseHelper.instance.database;

  // 周期账单到期校验（本地定时校验 next_run_date，批量落库）
  final periodicBills = PeriodicBillRepository(db);
  await periodicBills.generateDue();
  try {
    await SubscriptionReminderService.sync(await periodicBills.all());
  } catch (error) {
    debugPrint('订阅提醒初始化失败：$error');
  }

  // 先恢复自定义分类，再解析上次退出后收到的支付通知。
  await AiIconRegistry.load();
  final customCategories = await CustomCategories.load();
  await customCategories.importOverlayCategories();

  // 通知自动记账：把暂存的支付通知解析入账（含上次退出后收到的通知）
  AutoRecordService.ensureCaptureHandler();
  await AutoRecordService.processPending(
    transactions: TransactionRepository(db),
    books: AccountBookRepository(db),
  );

  // 钱包镜像同步给原生悬浮窗（filesDir/wallets.json），供弹窗钱包行展示
  unawaited(WalletRepository.instance.syncMirror());
  unawaited(BackupService.ensureHuijiDir());

  // 本地设置（暗黑模式、密码锁等）
  final settings = await SettingsController.load();

  unawaited(customCategories.syncMirror()); // 悬浮窗分类网格镜像

  // 「一言」短语：先读缓存/内置句立即展示，后台拉取新句（唯一的一处网络请求，失败不影响使用）
  final hitokoto = await HitokotoService.load();
  unawaited(hitokoto.refresh());

  runApp(QianjiApp(
    database: db,
    settings: settings,
    customCategories: customCategories,
    hitokoto: hitokoto,
  ));
}

/// 原生服务在应用界面未运行时调用；保留为独立 Dart 入口供后台引擎加载。
@pragma('vm:entry-point')
Future<void> autoRecordBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.huijizhang.huiwanji/auto_record');
  channel.setMethodCallHandler((call) async {
    if (call.method == 'awaitClassification') {
      await AutoRecordService.waitForClassification();
      return null;
    }
    if (call.method != 'processPending') return null;
    await AiService.reload();
    await CustomCategories.load();
    AutoRecordService.onClassified =
        () => channel.invokeMethod<void>('categoryUpdated');
    final db = await DatabaseHelper.instance.database;
    return AutoRecordService.processPending(
      transactions: TransactionRepository(db),
      books: AccountBookRepository(db),
    );
  });
  await channel.invokeMethod<void>('backgroundReady');
}
