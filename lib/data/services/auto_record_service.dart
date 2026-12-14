import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/categories.dart';
import '../models/transaction.dart';
import '../repositories/account_book_repository.dart';
import '../repositories/transaction_repository.dart';
import '../repositories/wallet_repository.dart';
import 'ai_match_service.dart';
import 'ai_service.dart';
import 'screenshot_ai_service.dart';
import 'notification_ad_exceptions.dart';
import 'notification_parser.dart';
import 'record_rules.dart';

/// Kotlin 侧暂存的一条原始通知。
class RawNotificationItem {
  const RawNotificationItem({
    required this.id,
    required this.packageName,
    required this.title,
    required this.text,
    required this.time,
    this.action,
    this.category,
    this.wallet,
    this.shown = true,
    this.silent = false,
    this.pageType,
    this.screenshotPath,
    this.ruleAmount,
    this.ruleType,
    this.ruleRemark,
    this.ruleMerchant,
    this.ruleOutAsset,
    this.ruleInAsset,
    this.ruleFee,
    this.ruleTime,
    this.ruleSuccessPage,
    this.captureId,
    this.captureAttempt,
  });

  final String id;
  final String? captureId;
  final String? captureAttempt;

  RawNotificationItem withAction(String? nextAction,
          {String? selectedCategory}) =>
      RawNotificationItem(
        id: id,
        packageName: packageName,
        title: title,
        text: text,
        time: time,
        action: nextAction,
        category: selectedCategory ?? category,
        wallet: wallet,
        shown: shown,
        silent: silent,
        pageType: pageType,
        screenshotPath: screenshotPath,
        ruleAmount: ruleAmount,
        ruleType: ruleType,
        ruleRemark: ruleRemark,
        ruleMerchant: ruleMerchant,
        ruleOutAsset: ruleOutAsset,
        ruleInAsset: ruleInAsset,
        ruleFee: ruleFee,
        ruleTime: ruleTime,
        ruleSuccessPage: ruleSuccessPage,
        captureId: captureId,
        captureAttempt: captureAttempt,
      );
  final String packageName;
  final String title;
  final String text;
  final DateTime time;

  /// 悬浮窗用户决策：'record'（确认入账，绕过语义去重）/ 'skip' / null（默认）。
  final String? action;

  /// 悬浮窗用户选择的分类 key（覆盖解析出的分类，方向随分类）。
  final String? category;

  /// 悬浮窗用户选择的钱包名（微信钱包 / 支付宝钱包 / 自建）。
  final String? wallet;

  /// 弹窗是否真实展示过（addView 成功）。false = MIUI 等禁止后台弹窗，
  /// 该笔按默认策略入账后记为「待补分类」，下次进 App 弹面板让用户补选。
  final bool shown;

  /// 是否由「静默记账」跳过了确认弹窗（用户主动选择不弹窗时不再补分类）。
  final bool silent;

  /// 无障碍侧命中的页面类型（如 WeChatPaySuccess / AlipayTransfer），
  /// 通知监听侧为 null。仅用于诊断与未来精析，当前不参与解析。
  final String? pageType;

  /// 无障碍侧截图支付完成页的本地文件路径（可空）。
  final String? screenshotPath;

  /// 规则引擎结果（无障碍通道）：优先于整页文本解析，避免金额/方向被误判。
  /// 规则抠出的金额。
  final double? ruleAmount;

  /// 方向：0 支出 / 1 收入 / 2 转账。
  final int? ruleType;

  /// 规则识别的备注。
  final String? ruleRemark;

  /// 规则识别的商户名。
  final String? ruleMerchant;

  /// 转出资产（付款方式）。
  final String? ruleOutAsset;

  /// 转入资产（到账账户）。
  final String? ruleInAsset;

  /// 手续费/优惠（负数表示优惠抵扣）。
  final double? ruleFee;

  /// 页面时间（毫秒）。
  final int? ruleTime;

  /// 页面是否明确为交易完成页。
  final bool? ruleSuccessPage;

  factory RawNotificationItem.fromMap(Map<String, dynamic> m) {
    final millis = m['time'];
    return RawNotificationItem(
      id: (m['id'] ?? '') as String,
      captureId: m['captureId'] as String?,
      captureAttempt: m['captureAttempt'] as String?,
      packageName: (m['package'] ?? '') as String,
      title: (m['title'] ?? '') as String,
      text: (m['text'] ?? '') as String,
      time: millis is num
          ? DateTime.fromMillisecondsSinceEpoch(millis.toInt())
          : DateTime.now(),
      action: m['action'] as String?,
      category: m['category'] as String?,
      wallet: m['wallet'] as String?,
      shown: m['shown'] as bool? ?? true,
      silent: m['silent'] as bool? ?? false,
      pageType: m['pageType'] as String?,
      screenshotPath: m['screenshotPath'] as String?,
      ruleAmount: (m['ruleAmount'] as num?)?.toDouble(),
      ruleType: (m['ruleType'] as num?)?.toInt(),
      ruleRemark: m['ruleRemark'] as String?,
      ruleMerchant: m['ruleMerchant'] as String?,
      ruleOutAsset: m['ruleOutAsset'] as String?,
      ruleInAsset: m['ruleInAsset'] as String?,
      ruleFee: (m['ruleFee'] as num?)?.toDouble(),
      ruleTime: (m['ruleTime'] as num?)?.toInt(),
      ruleSuccessPage: m['ruleSuccessPage'] as bool?,
    );
  }
}

/// 自动记账：与 Kotlin NotificationListener 的桥接 + 解析落库。
///
/// Kotlin 只做粗筛与暂存（SharedPreferences 队列）；解析与入账全部在此，
/// 便于 flutter test 覆盖。任何通道异常（如 iOS/测试环境）都静默降级为 0 笔。
class AutoRecordService {
  static const MethodChannel _channel =
      MethodChannel('com.huijizhang.huiwanji/auto_record');

  /// 自动记账总开关（SharedPreferences）。
  static const String enabledKey = 'settings.auto_record_enabled';

  /// 静默记账开关（关闭确认弹窗）：开启后常规支付直接入账，
  /// 重复或识别没把握时仍由原生侧弹窗确认。
  static const String silentRecordKey = 'settings.silent_record_enabled';

  /// 已处理通知 id（幂等键）持久化键。
  static const String processedIdsKey = 'settings.auto_record_processed_ids';

  /// 跳过日志持久化键（JSON 数组，时间倒序）。
  static const String skipLogKey = 'settings.auto_record_skip_log';

  /// 幂等键最多保留条数（防无限增长）。
  static const int maxProcessedIds = 500;

  /// 跳过日志最多保留条数。
  static const int maxSkipLog = 200;

  /// 去重标记持久化键（第一道去重：金额+方向+来源+分钟）。
  static const String billMarksKey = 'settings.auto_record_bill_marks';

  /// 去重标记最多保留条数。
  static const int maxBillMarks = 500;

  /// 总开关读取。默认开启（未获通知授权前不会捕获任何内容）。
  /// 任何异常（如存储后端不可用）都降级为开启，绝不阻塞自动记账主流程。
  static Future<bool> isEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(enabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  /// 总开关写入。
  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, value);
  }

  static const _silentAiKey = 'settings.silent_ai_category_consent';

  /// 未选择与明确拒绝都禁止联网，只有首次开启时需要区分两者。
  static Future<bool?> silentAiConsent() async =>
      (await SharedPreferences.getInstance()).getBool(_silentAiKey);

  static Future<void> setSilentAiConsent(bool allowed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_silentAiKey, allowed);
  }

  /// 静默记账是否开启（默认关闭，保持原有确认弹窗行为）。
  static Future<bool> isSilentRecordEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(silentRecordKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setSilentRecordEnabled(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(silentRecordKey, value);
    } catch (_) {}
  }

  /// 通知读取权限是否已授予。通道不可用时返回 false。
  static Future<bool> isListenerEnabled() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isListenerEnabled');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 监听服务是否处于「最近连接过」的健康状态（0.5.1 自检）。
  /// 通道不可用时返回 false。
  static Future<bool> isServiceConnected() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isServiceConnected');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 请求系统重新绑定通知监听服务（覆盖安装 / 系统回收后失联时自愈）。
  static Future<bool> rebindListener() async {
    try {
      final ok = await _channel.invokeMethod<bool>('rebindListener');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// ───────────────── 诊断日志（0.5.2）─────────────────

  /// 写一行诊断日志（Kotlin 端落盘，与服务端日志同一份，方便全链路排查）。
  /// 日志能力必须绝对无害：任何异常（含测试环境无 binding）都吞掉。
  static Future<void> logEvent(String msg) async {
    try {
      await _channel.invokeMethod<void>('logEvent', {'msg': msg});
    } catch (_) {
      // 忽略：日志失败绝不影响主流程
    }
  }

  /// 读取诊断日志全文（通道不可用返回空串）。
  static Future<String> getDiagLog() async {
    try {
      return await _channel.invokeMethod<String>('getDiagLog') ?? '';
    } catch (_) {
      return '';
    }
  }

  /// 清空诊断日志。
  static Future<void> clearDiagLog() async {
    try {
      await _channel.invokeMethod<void>('clearDiagLog');
    } catch (_) {
      // 忽略
    }
  }

  /// ───────────── CSV 导入（其他记账 App 迁移）─────────────

  /// 打开系统文件选择器挑 CSV。返回 {name, bytes}，用户取消返回 null。
  static Future<Map<Object?, Object?>?> pickCsvFile() async {
    try {
      final picked =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickCsvFile');
      return picked;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 平台是否实现 pickImportFile（首次调用探测）。
  /// Android 未实现（notImplemented → MissingPluginException）→ false，
  /// 调用方回退 /huiji 目录流程；ohos 实现了 → true，取消即 null。
  static bool _pickImportSupported = false;

  /// 系统选择器挑导入文件（.csv/.txt/.xlsx）。返回 {name, bytes}；
  /// 用户取消返回 null；平台不支持返回 null 且此后
  /// [pickImportSupported] 为 false。
  static Future<Map<Object?, Object?>?> pickImportFile() async {
    try {
      final picked =
          await _channel.invokeMethod<Map<Object?, Object?>>('pickImportFile');
      _pickImportSupported = true;
      return picked;
    } on MissingPluginException {
      _pickImportSupported = false;
      return null;
    } on PlatformException {
      _pickImportSupported = true;
      return null;
    }
  }

  /// pickImportFile 是否由当前平台实现（须先调用过一次 [pickImportFile]）。
  static bool get pickImportSupported => _pickImportSupported;

  /// 平台是否实现 exportBackupFile（探测机制同 [pickImportFile]）。
  static bool _saveBackupSupported = false;

  /// 系统保存选择器导出备份文件。返回保存位置 uri；
  /// 用户取消 / 失败返回 null；平台不支持返回 null 且
  /// [saveBackupSupported] 为 false（调用方回退 /huiji 流程）。
  static Future<String?> saveBackupFile(String name, List<int> bytes) async {
    try {
      final uri = await _channel.invokeMethod<String>(
        'exportBackupFile',
        {'name': name, 'bytes': bytes},
      );
      _saveBackupSupported = true;
      return uri;
    } on MissingPluginException {
      _saveBackupSupported = false;
      return null;
    } on PlatformException {
      _saveBackupSupported = true;
      return null;
    }
  }

  /// exportBackupFile 是否由当前平台实现（须先调用过一次 [saveBackupFile]）。
  static bool get saveBackupSupported => _saveBackupSupported;

  /// GBK / GB18030 字节流解码为字符串（UTF-8 解码失败时的兜底）。
  static Future<String?> decodeGbk(Uint8List bytes) async {
    try {
      return await _channel.invokeMethod<String>('decodeGbk', {'bytes': bytes});
    } catch (_) {
      return null;
    }
  }

  /// 请求常驻通知的运行时权限（Android 13+ POST_NOTIFICATIONS）。
  static Future<void> requestNotifPermission() async {
    try {
      await _channel.invokeMethod<void>('requestNotifPermission');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 本应用发送通知的授权状态，与通知读取权限独立。
  static Future<bool> isNotificationDisplayEnabled() async {
    try {
      return await _channel
              .invokeMethod<bool>('isNotificationDisplayEnabled') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openNotificationSettings() async {
    await _channel.invokeMethod<void>('openNotificationSettings');
  }

  /// 跳转系统「通知读取权限」设置页。
  static Future<void> openListenerSettings() async {
    try {
      await _channel.invokeMethod<void>('openListenerSettings');
    } on PlatformException {
      // 忽略：通道不可用时无需跳转
    } on MissingPluginException {
      // 忽略
    }
  }

  /// ───────────── 无障碍自动记账（与通知监听互补）─────────────

  /// 无障碍服务是否已在系统设置中开启。
  static Future<bool> isAccessibilityEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isAccessibilityEnabled') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 无障碍服务是否处于已连接健康状态（onServiceConnected 置 true）。
  static Future<bool> isAccessibilityConnected() async {
    try {
      return await _channel.invokeMethod<bool>('isAccessibilityConnected') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 无障碍健康诊断（只读掉线自检）：
  /// `{systemEnabled, connected, heartbeatAt, idleMinutes, stale, suggestion}`。
  /// 通道不可用时返回空 Map，绝不阻塞主流程。
  static Future<Map<String, dynamic>> getAccessibilityDiagnostics() async {
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>('getAccessibilityDiagnostics');
      if (raw == null) return const <String, dynamic>{};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      // 通道不存在 / binding 未初始化 / 平台实现缺失，一律降级为空诊断
      return const <String, dynamic>{};
    }
  }

  /// 跳转系统「无障碍」设置页（用户手动开启「汇记账无障碍自动记账」）。
  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod<void>('openAccessibilitySettings');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 悬浮窗权限是否已授予（选分类 / 重复确认弹窗需要）。
  static Future<bool> isOverlayEnabled() async {
    try {
      final ok = await _channel.invokeMethod<bool>('isOverlayEnabled');
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 跳转系统「悬浮窗权限」设置页。
  static Future<void> openOverlaySettings() async {
    try {
      await _channel.invokeMethod<void>('openOverlaySettings');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// Kotlin 捕获通知入队后的实时回调（问题4：无须手动「立即同步」）。
  static Future<void> Function()? onNotificationCaptured;

  /// 注册 Kotlin→Dart 反向通道处理器（幂等，main 启动时调用一次）。
  static void ensureCaptureHandler() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'categoryUpdated') await onClassified?.call();
      if (call.method == 'onNotificationCaptured') {
        await onNotificationCaptured?.call();
      }
    });
  }

  /// 读取待处理队列快照，逐项回执成功后由原生层删除。
  static Future<List<RawNotificationItem>> drainPending() async {
    try {
      final raw = await _channel.invokeMethod<String>('getPending');
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(RawNotificationItem.fromMap)
          .toList();
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    } on FormatException {
      return const [];
    }
  }

  /// 悬浮窗无法展示的疑似重复交易留在原生队列，等用户在首页确认。
  static Future<List<RawNotificationItem>> getPendingReview() async =>
      (await drainPending()).where((item) => item.action == 'review').toList();

  static Future<int> resolvePendingReview(
    RawNotificationItem item, {
    required bool record,
    String? selectedCategory,
    required TransactionRepository transactions,
    required AccountBookRepository books,
  }) async {
    if (!record) {
      await _ackCapture(item, 'skipped');
      return 0;
    }
    return recordItems(
        [item.withAction('record', selectedCategory: selectedCategory)],
        transactions: transactions, books: books);
  }

  /// 丢弃暂存通知（关闭自动记账时防止旧通知日后补记）。
  static Future<void> clearPending() async {
    try {
      await _channel.invokeMethod<void>('clearPending');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  static Future<void> _ackCapture(
      RawNotificationItem item, String outcome) async {
    try {
      await _channel.invokeMethod<void>('ackCapture', {
        'id': item.id,
        'captureId': item.captureId ?? '',
        'attempt': item.captureAttempt ?? '',
        'outcome': outcome,
      });
    } catch (_) {/* 原生队列仍保留，后续重放由capture_id幂等保证。 */}
  }

  /// 拉取暂存通知 → 解析 → 落库，返回成功入账笔数。
  ///
  /// 总开关关闭时丢弃暂存通知并返回 0。
  static Future<int> processPending({
    required TransactionRepository transactions,
    required AccountBookRepository books,
  }) async {
    if (!await isEnabled()) {
      await clearPending();
      return 0;
    }
    final items = await drainPending();
    if (items.isEmpty) return 0;
    await logEvent('开始入账：暂存 ${items.length} 条');
    final count =
        await recordItems(items, transactions: transactions, books: books);
    await logEvent('入账完成：成功 $count / ${items.length} 条');
    return count;
  }

  /// 将一批原始通知解析入账（不依赖通道，可直接测试），返回成功入账笔数。
  ///
  /// 防重复三层：
  /// 1. 幂等键：已处理过的通知 id 直接跳过（通知重发/队列重放不重复入账）；
  /// 2. 语义去重：5 分钟内已有同金额同方向账单则跳过（同一付款多条通知），
  ///    悬浮窗用户明确「再记一笔」（action='record'）时绕过；
  /// 3. 跳过日志：跳过都留原始记录，可在设置页查看调规则。
  ///
  /// 用户在悬浮窗选过分类（category）时覆盖解析结果，方向随分类。
  static Future<int> recordItems(
    List<RawNotificationItem> items, {
    required TransactionRepository transactions,
    required AccountBookRepository books,
    int? bookId,
  }) async {
    if (items.isEmpty) return 0;
    final targetBook = bookId ?? await _currentBookId(books);
    final processedIds = await _loadProcessedIds();
    final billMarks = await _loadBillMarks();
    final adExceptions = await NotificationAdExceptions.load();
    int count = 0;
    for (final item in items) {
      var outcome = 'retry';
      try {
        if (item.action == 'review') {
          // 仍在原生队列，只有用户在首页作出决定后才回执。
          continue;
        }
        // 悬浮窗用户明确跳过（防御：Kotlin 侧已不入队）。
        if (item.action == 'skip') {
          processedIds.add(item.id);
          continue;
        }
        // 1. 幂等键：同一条通知只入账一次。
        if (processedIds.contains(item.id)) {
          outcome = 'committed';
          await _logSkip(item, '重复通知（已处理过）');
          continue;
        }
        if (item.captureId != null &&
            await transactions.byCaptureId(item.captureId!) != null) {
          processedIds.add(item.id);
          outcome = 'committed';
          continue;
        }
        // 广告 / 待支付提醒过滤（0.6.0）：留痕后跳过，不入账。
        final text = '${item.title}\n${item.text}';
        final skip = NotificationParser.skipReason(
          text,
          packageName: item.packageName,
          adExceptions: adExceptions,
        );
        if (skip != null) {
          await _logSkip(item, skip);
          await logEvent('跳过（$skip）：${item.title}');
          processedIds.add(item.id);
          continue;
        }
        // 无障碍通道带了规则引擎结果：金额/方向/备注都以规则为准，
        // 避免「整页第一个 ¥ 数字」这类误判；分类与钱包仍按本地规则推断。
        var candidate = NotificationParser.parse(
          packageName: item.packageName,
          title: item.title,
          body: item.text,
          time: item.time,
          pageType: item.pageType,
          adExceptions: adExceptions,
        );
        final ruleAmount = item.ruleAmount;
        if (ruleAmount != null && ruleAmount > 0) {
          final ruleType = item.ruleType?.clamp(0, 2) ?? TxType.expense;
          final base =
              candidate ?? _candidateFromRule(item, ruleAmount, ruleType);
          candidate = _withRuleResult(
            base,
            amount: ruleAmount,
            type: ruleType,
            remark: item.ruleRemark,
            merchant: item.ruleMerchant,
            outAsset: item.ruleOutAsset,
            inAsset: item.ruleInAsset,
            fee: item.ruleFee,
            time: item.ruleTime == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(item.ruleTime!),
          );
          await logEvent('规则引擎命中（${item.pageType}）：'
              '¥${ruleAmount.toStringAsFixed(2)} 方向=$ruleType');
        }
        if (candidate == null) {
          // 非支付样通知静默忽略（问题1），支付样但解析失败才留痕调规则。
          if (_looksLikePayment(item)) {
            await _logSkip(item, '无法解析金额');
            await logEvent('解析失败（无金额）：${item.title}');
          }
          outcome = 'failed';
          if (item.captureId == null) processedIds.add(item.id);
          continue;
        }
        // 悬浮窗用户选的分类优先（方向随分类）。
        var resolved = item.category == null
            ? candidate
            : _withCategory(candidate, item.category!);
        // 静默入账没有手选分类。按规则最终确定的方向，补查结构化商户与备注。
        final fallbackKey = _defaultRuleCategory(resolved.type);
        if (item.silent &&
            item.category == null &&
            (resolved.categoryKey == fallbackKey ||
                AppCategories.find(resolved.categoryKey, null)?.type !=
                    resolved.type)) {
          var key = fallbackKey;
          for (final clue in [
            item.ruleMerchant,
            item.ruleRemark,
            resolved.merchant,
            resolved.cleanRemark,
            item.text,
            item.title
          ]) {
            if (clue == null || clue.trim().isEmpty) continue;
            key = NotificationParser.guessCategory(clue, resolved.type);
            if (key != fallbackKey) break;
          }
          resolved = resolved.copyWith(categoryKey: key);
        }
        // 静默交易只在本地分类失败后异步补分类，绝不进入入账前的模型校验。
        var aiRefined = false;
        final deferCategory = item.category == null &&
            (item.silent ||
                (item.pageType != null &&
                    (item.ruleSuccessPage == true ||
                        resolved.pageKind == PageKind.success))) &&
            resolved.type != TxType.transfer &&
            (resolved.categoryKey == fallbackKey ||
                AppCategories.find(resolved.categoryKey, null)?.type !=
                    resolved.type);
        if (!item.silent && item.pageType != null && !deferCategory) {
          final outcome = await AiMatchService.run(
            fallback: resolved,
            title: item.title,
            pageText: item.text,
            pageType: item.pageType,
            userChoseCategory: item.category != null,
            loadWalletNames: () async =>
                (await WalletRepository.instance.list())
                    .map((wallet) => wallet.name)
                    .toList(),
          );
          if (!outcome.shouldRecord) {
            await _logSkip(item, outcome.reason);
            await logEvent('AI 页面校验：跳过（${outcome.reason}）');
            processedIds.add(item.id);
            continue;
          }
          if (outcome.applied) {
            final refined = outcome.candidate;
            aiRefined = refined.amount != resolved.amount ||
                refined.type != resolved.type ||
                refined.categoryKey != resolved.categoryKey ||
                refined.merchant != resolved.merchant ||
                refined.aiWalletHint != resolved.aiWalletHint;
            resolved = refined;
            await logEvent('AI 智能匹配：采纳（置信度 '
                '${outcome.aiConfidence?.toStringAsFixed(2)}，${outcome.reason}）');
          } else if (outcome.stage != 'local') {
            await logEvent('AI 智能匹配：${outcome.stage}（${outcome.reason}）');
          }
        }
        // 钱包：悬浮窗用户选择 > 来源/账户线索/卡尾号匹配 > AI 提示 > 未指定。
        final wallet = await _resolveWallet(item, resolved);
        // 去重三道（用户明确「再记一笔」时全部绕过）：
        // ① billMark：同分钟同金额同方向同来源；
        // ② 无时间同金额：同金额同方向同备注，窗口放宽到 2 小时；
        // ③ 语义去重：5 分钟内同金额同方向。
        if (item.captureId == null && item.action != 'record') {
          if (resolved.billMark.isNotEmpty &&
              billMarks.contains(resolved.billMark)) {
            await _logSkip(item, '重复账单（同分钟同金额同来源）');
            processedIds.add(item.id);
            continue;
          }
          if (await _isDuplicateNoTime(transactions, resolved)) {
            await _logSkip(item, '重复账单（同金额同备注）');
            processedIds.add(item.id);
            continue;
          }
          if (await _isDuplicate(transactions, resolved)) {
            await _logSkip(item, '重复账单（5 分钟内同金额同方向）');
            processedIds.add(item.id);
            continue;
          }
        }
        // 备注清洗结果：仅在解析不到商户时补充，避免污染既有「来源·商户」格式。
        final noteOverride =
            resolved.merchant.isEmpty && resolved.cleanRemark.isNotEmpty
                ? '${resolved.note}·${_shortRemark(resolved.cleanRemark)}'
                : null;
        final transaction = _toTransaction(
          resolved,
          targetBook,
          wallet: wallet,
          aiRefined: aiRefined,
          imagePath: item.screenshotPath,
          noteOverride: noteOverride,
          sourcePlatform:
              NotificationParser.sourceLabels[item.packageName] ?? '',
          captureId: item.captureId,
        );
        final inserted = await transactions.insertCaptured(transaction);
        final rowId = inserted.id;
        outcome = 'committed';
        if (!inserted.inserted) {
          processedIds.add(item.id);
          continue;
        }
        if (deferCategory) {
          final job =
              _classify(item, resolved, transactions, rowId, transaction);
          _jobs.add(job);
          job.whenComplete(() => _jobs.remove(job));
        }
        if (wallet.isNotEmpty) {
          // 悬浮窗「+ 新建」的钱包在这里落库，保证资产页可见。
          // 失败绝不影响记账（测试环境/无 path_provider 时静默降级）。
          try {
            await WalletRepository.instance.create(wallet);
          } catch (_) {}
        }
        processedIds.add(item.id);
        if (resolved.billMark.isNotEmpty) billMarks.add(resolved.billMark);
        count++;
        // 弹窗没真实展示过（MIUI 禁止后台弹窗等）：记为「待补分类」，
        // 下次进 App 弹面板让用户确认/修改分类（问题④兜底）。
        if (!item.shown && !item.silent && rowId > 0) {
          await _appendPendingClassify(rowId, item.title, item.time);
        }
        final dirName = resolved.type == TxType.income
            ? '收入'
            : resolved.type == TxType.transfer
                ? '转账'
                : '支出';
        await logEvent(
          '已入账：${resolved.amount.toStringAsFixed(2)} $dirName ${resolved.categoryKey}',
        );
      } catch (error) {
        await logEvent('自动记账待重试：${error.runtimeType}');
      } finally {
        if (outcome == 'retry' && processedIds.contains(item.id)) {
          outcome = 'skipped';
        }
        if (item.action != 'review') await _ackCapture(item, outcome);
      }
    }
    await _saveProcessedIds(processedIds);
    await _saveBillMarks(billMarks);
    return count;
  }

  static Future<void> Function()? onClassified;
  static final _jobs = <Future<void>>{};

  static Future<void> waitForClassification() async {
    while (_jobs.isNotEmpty) {
      await Future.wait(_jobs.toList());
    }
  }

  static Future<void> _classify(
      RawNotificationItem item,
      AutoRecordCandidate candidate,
      TransactionRepository transactions,
      int id,
      Transaction original) async {
    try {
      Future<bool> allowed() async {
        await AiService.reload();
        if (item.silent &&
            (!await isSilentRecordEnabled() || await silentAiConsent() != true)) {
          return false;
        }
        return (await AiService.config()).usable &&
            await isEnabled() &&
            await AiMatchService.isEnabled();
      }

      if (!await allowed()) return;
      final config = await AiService.config();
      Future<bool> unchanged() async {
        if (!await allowed()) return false;
        final current = await AiService.config();
        return current.model == config.model &&
            current.baseUrl == config.baseUrl &&
            current.token == config.token;
      }

      Future<bool> canSendImage() async =>
          await unchanged() && await AiMatchService.imagesEnabled();

      String? key;
      final images =
          item.ruleSuccessPage == true && await AiMatchService.imagesEnabled();
      if (images) {
        var path = item.screenshotPath;
        if (path == null && item.captureAttempt != null) {
          try {
            path = await _channel.invokeMethod<String>('pendingReceiptImage', {
              'attempt': item.captureAttempt
            }).timeout(const Duration(seconds: 3));
          } catch (_) {}
        }
        if (path != null) {
          final bill = await ScreenshotAiService.recognize(path,
              stillAllowed: canSendImage);
          if (bill != null) {
            if (bill.confidence < 0.8 ||
                bill.type != original.type ||
                (bill.amount * 100).round() !=
                    (original.amount * 100).round()) {
              await logEvent('AI 后台分类：置信度不足或交易不符，保留原分类');
              return;
            }
            key = bill.categoryKey;
          }
        }
      }
      if (key == null) {
        if (!await unchanged()) return;
        final result = await AiMatchService.run(
            fallback: candidate,
            title: item.title,
            pageText: item.text,
            pageType: item.pageType,
            fromNotification: item.pageType == null);
        if (result.applied &&
            (result.aiConfidence ?? 0) >= 0.8 &&
            result.candidate.type == original.type &&
            (result.candidate.amount * 100).round() ==
                (original.amount * 100).round()) {
          key = result.candidate.categoryKey;
        }
      }
      final def = AppCategories.find(key, null);
      if (def == null ||
          def.type != original.type ||
          def.key == original.categoryIcon) {
        await logEvent('AI 后台分类：未获得可靠分类，保留原分类');
        return;
      }
      if (!await unchanged() ||
          (images && !await AiMatchService.imagesEnabled())) {
        return;
      }
      final changed =
          await transactions.applyAiCategory(id, original, def.key, def.name);
      await logEvent(
          changed ? 'AI 后台分类：已更新为 ${def.name}' : 'AI 后台分类：账单已变更，放弃更新');
      if (changed) await onClassified?.call();
    } catch (error) {
      await logEvent('AI 后台分类失败：${error.runtimeType}，保留原账单');
    }
  }

  /// 截图 AI 识别记账的独立入账入口。
  ///
  /// 与自动记账的区别：这是用户主动选图并确认的一笔，**不走通知解析、
  /// 不走防重复拦截**；但仍复用统一的分类映射、钱包匹配与备注格式。
  static Future<int> recordScreenshotBill({
    required AutoRecordCandidate candidate,
    required String imagePath,
    required TransactionRepository transactions,
    required AccountBookRepository books,
  }) async {
    final bookId = await _currentBookId(books);
    final wallet = WalletRepository.guessWallet(
        '${candidate.source} ${candidate.note} ${candidate.raw}');
    final rowId = await transactions.insert(_toTransaction(
      candidate,
      bookId,
      wallet: wallet,
      aiRefined: true,
      imagePath: imagePath,
    ));
    if (wallet.isNotEmpty) {
      try {
        await WalletRepository.instance.create(wallet);
      } catch (_) {}
    }
    await logEvent(
        '截图 AI 记账：${candidate.amount.toStringAsFixed(2)} ${candidate.categoryKey}');
    return rowId;
  }

  /// 非支付样通知判断（与 Kotlin 粗筛同口径：金额 + 支付关键词）。
  static bool _looksLikePayment(RawNotificationItem item) {
    final body = '${item.title}\n${item.text}';
    return _moneyPattern.hasMatch(body) || _payKeywords.any(body.contains);
  }

  static final RegExp _moneyPattern = RegExp(
    r'[¥￥]\s*\d+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?\s*元|人民币\s*\d+(?:\.\d{1,2})?',
  );

  static const List<String> _payKeywords = [
    '支付',
    '付款',
    '收款',
    '转账',
    '收入',
    '支出',
    '到账',
    '消费',
    '退款',
    '红包',
    '充值',
    '缴费',
    '提现',
    '扣款',
    '扣费',
    '代扣',
    '代付',
    '代缴',
    '免密支付',
    '还款',
    '结息',
    '入账',
    '存入',
    '转入',
    '转出',
    '打款',
    '汇入',
    '退回',
    '返现',
  ];

  /// 用户选择分类覆盖：全类目表（支出/收入/转账）按 key 找分类，方向随分类。
  /// 用无障碍规则引擎的结果覆盖文本解析结果。
  ///
  /// 金额与方向以规则为准（规则是按「标签 → 相邻节点」抠的），
  /// 备注/商户/资产只在该字段原本为空时才补，不覆盖用户或 AI 已有结论。
  static AutoRecordCandidate _withRuleResult(
    AutoRecordCandidate base, {
    required double amount,
    required int type,
    String? remark,
    String? merchant,
    String? outAsset,
    String? inAsset,
    double? fee,
    DateTime? time,
  }) {
    final cleanRemark =
        (remark != null && remark.isNotEmpty) ? remark : base.cleanRemark;
    final merchantText = (merchant != null && merchant.isNotEmpty)
        ? merchant
        : (base.merchant.isNotEmpty ? base.merchant : cleanRemark);
    final assetHint = base.assetHint.isNotEmpty
        ? base.assetHint
        : (outAsset ?? '').isNotEmpty
            ? outAsset!
            : (inAsset ?? '');
    // 手续费/优惠：负数优惠折算成 discountAmount，正数手续费不入账
    final discount = (fee != null && fee < 0) ? -fee : base.discountAmount;
    return base.copyWith(
      amount: amount,
      type: type,
      merchant: merchantText,
      cleanRemark: cleanRemark,
      assetHint: assetHint,
      discountAmount: discount,
      time: time ?? base.time,
      needsConfirm: false,
    );
  }

  /// 结构化规则的独立候选：整页文本解析失败时，不再丢弃已抽出的账单。
  static AutoRecordCandidate _candidateFromRule(
    RawNotificationItem item,
    double amount,
    int type,
  ) {
    final source =
        NotificationParser.sourceLabels[item.packageName] ?? item.title;
    final time = item.ruleTime == null
        ? item.time
        : DateTime.fromMillisecondsSinceEpoch(item.ruleTime!);
    final minute = time.millisecondsSinceEpoch ~/ 60000;
    final remark = item.ruleRemark ?? '';
    return AutoRecordCandidate(
      amount: amount,
      type: type,
      categoryKey: _defaultRuleCategory(type),
      merchant: item.ruleMerchant ?? '',
      source: source,
      time: time,
      raw: '${item.title}\n${item.text}',
      needsConfirm: false,
      pageKind: PageKind.success,
      status: TxStatus.success,
      discountAmount:
          (item.ruleFee != null && item.ruleFee! < 0) ? -item.ruleFee! : null,
      assetHint: (item.ruleOutAsset ?? item.ruleInAsset ?? ''),
      cleanRemark: remark,
      billMark: '$type|${amount.toStringAsFixed(2)}|$source|$minute',
    );
  }

  static String _defaultRuleCategory(int type) {
    if (type == TxType.income) return 'other_income';
    if (type == TxType.transfer) return 'transfer';
    return 'other_expense';
  }

  static AutoRecordCandidate _withCategory(
    AutoRecordCandidate c,
    String categoryKey,
  ) {
    final category = AppCategories.find(categoryKey, null);
    return category == null
        ? c
        : c.copyWith(
            type: category.type,
            categoryKey: category.key,
            needsConfirm: false,
            billMark: '',
          );
  }

  /// 5 分钟内是否已有同金额、同方向、同分类账单。
  static Future<bool> _isDuplicate(
    TransactionRepository transactions,
    AutoRecordCandidate candidate,
  ) async {
    final from = candidate.time.subtract(const Duration(minutes: 5));
    final to = candidate.time.add(const Duration(minutes: 5));
    final rows = await transactions.search(
      from: from,
      to: to,
      type: candidate.type,
    );
    // 分类也必须一致：餐饮 30 元和购物 30 元是两笔真实消费
    return rows.any((t) =>
        (t.amount - candidate.amount).abs() < 0.005 &&
        t.type == candidate.type &&
        t.categoryIcon == candidate.categoryKey);
  }

  /// 第二道去重：不带时间的同金额拦截（同金额 + 同方向 + 同分类 + 同备注，
  /// 窗口放宽到 2 小时）。要求备注一致，避免误杀不同商户的同额消费。
  static Future<bool> _isDuplicateNoTime(
    TransactionRepository transactions,
    AutoRecordCandidate candidate,
  ) async {
    final from = candidate.time.subtract(const Duration(hours: 2));
    final to = candidate.time.add(const Duration(hours: 2));
    final rows = await transactions.search(
      from: from,
      to: to,
      type: candidate.type,
    );
    return rows.any((t) =>
        (t.amount - candidate.amount).abs() < 0.005 &&
        t.type == candidate.type &&
        t.categoryIcon == candidate.categoryKey &&
        (t.note ?? '') == candidate.note);
  }

  /// 钱包匹配：悬浮窗选择 > 支付来源 > 账户线索 > 卡尾号 > AI 提示。
  static Future<String> _resolveWallet(
    RawNotificationItem item,
    AutoRecordCandidate c,
  ) async {
    if (item.wallet != null && item.wallet!.isNotEmpty) return item.wallet!;
    final guessed =
        WalletRepository.guessWallet('${item.title} ${item.text} ${c.note}');
    if (guessed.isNotEmpty) return guessed;
    if (c.assetHint.isNotEmpty) {
      final byAsset = WalletRepository.guessWallet(c.assetHint);
      if (byAsset.isNotEmpty) return byAsset;
    }
    if (c.tailDigits.isNotEmpty) {
      try {
        final byTail = await WalletRepository.matchByTailDigits(c.tailDigits);
        if (byTail.isNotEmpty) return byTail;
      } catch (_) {
        // 无数据库（测试环境）时静默跳过尾号匹配
      }
    }
    if (c.aiWalletHint != null && c.aiWalletHint!.isNotEmpty) {
      try {
        final wallets = await WalletRepository.instance.list();
        if (wallets.any((wallet) => wallet.name == c.aiWalletHint)) {
          return c.aiWalletHint!;
        }
      } catch (_) {}
    }
    return c.aiWalletHint == 'wechat'
        ? '微信钱包'
        : c.aiWalletHint == 'alipay'
            ? '支付宝钱包'
            : '';
  }

  static String _shortRemark(String text) {
    final t = text.trim();
    return t.length > 20 ? t.substring(0, 20) : t;
  }

  /// 去重标记集合（JSON 数组持久化，最多保留 [maxBillMarks] 条）。
  static Future<Set<String>> _loadBillMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(billMarksKey);
      if (raw == null || raw.isEmpty) return <String>{};
      return (jsonDecode(raw) as List<dynamic>).whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> _saveBillMarks(Set<String> marks) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = marks.toList();
      final trimmed = list.length > maxBillMarks
          ? list.sublist(list.length - maxBillMarks)
          : list;
      await prefs.setString(billMarksKey, jsonEncode(trimmed));
    } catch (_) {
      // 去重标记保存失败不影响入账主流程
    }
  }

  /// 已处理通知 id 集合（JSON 数组持久化，最多保留 500 条）。
  static Future<Set<String>> _loadProcessedIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(processedIdsKey);
      if (raw == null || raw.isEmpty) return <String>{};
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Future<void> _saveProcessedIds(Set<String> ids) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = ids.toList();
      final trimmed = list.length > maxProcessedIds
          ? list.sublist(list.length - maxProcessedIds)
          : list;
      await prefs.setString(processedIdsKey, jsonEncode(trimmed));
    } catch (_) {
      // 幂等键保存失败不影响入账主流程
    }
  }

  /// 「待补分类」列表：弹窗未真实展示而默认入账的账单（MIUI 禁止后台弹窗等场景）。
  static const String pendingClassifyKey = 'pending_classify';

  static Future<void> _appendPendingClassify(
    int id,
    String amountText,
    DateTime time,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingClassifyKey);
      final list =
          raw == null ? <dynamic>[] : (jsonDecode(raw) as List<dynamic>);
      list.add({
        'id': id,
        'amountText': amountText,
        'time': time.millisecondsSinceEpoch,
      });
      while (list.length > 10) {
        list.removeAt(0);
      }
      await prefs.setString(pendingClassifyKey, jsonEncode(list));
    } catch (_) {}
  }

  /// 读取待补分类列表：元素 {id, amountText, time}。
  static Future<List<Map<String, dynamic>>> getPendingClassify() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingClassifyKey);
      if (raw == null) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return const [];
    }
  }

  /// 从待补分类列表移除单条（补选完成后调用）。
  static Future<void> removePendingClassifyId(int id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(pendingClassifyKey);
      if (raw == null) return;
      final list = (jsonDecode(raw) as List<dynamic>)
          .where((e) => (e as Map)['id'] != id)
          .toList();
      await prefs.setString(pendingClassifyKey, jsonEncode(list));
    } catch (_) {}
  }

  /// 清空待补分类列表（补选完成或「以后再说」）。
  static Future<void> clearPendingClassify() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(pendingClassifyKey);
    } catch (_) {}
  }

  /// 电池优化白名单状态（引导页「电池无限制」检查）。
  static Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      return await _channel.invokeMethod<bool>(
            'isIgnoringBatteryOptimizations',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 跳转电池优化设置（优先 MIUI 直开无限制申请）。
  static Future<bool> requestIgnoreBatteryOptimizations() async {
    try {
      return await _channel.invokeMethod<bool>(
            'requestIgnoreBatteryOptimizations',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 打开自启动管理页（MIUI 等；无通用检查 API，用户自行确认）。
  static Future<bool> openAutoStartSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAutoStartSettings') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 跳过日志：记录原始通知与原因，便于持续调规则。
  static Future<void> _logSkip(RawNotificationItem item, String reason) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(skipLogKey);
      final list = raw == null || raw.isEmpty
          ? <dynamic>[]
          : (jsonDecode(raw) as List<dynamic>);
      list.insert(0, {
        'id': item.id,
        'package': item.packageName,
        'title': item.title,
        'text': item.text,
        'time': item.time.millisecondsSinceEpoch,
        'reason': reason,
      });
      final trimmed =
          list.length > maxSkipLog ? list.sublist(0, maxSkipLog) : list;
      await prefs.setString(skipLogKey, jsonEncode(trimmed));
    } catch (_) {
      // 日志失败不影响主流程
    }
  }

  /// 跳过日志（时间倒序）。
  static Future<List<Map<String, dynamic>>> loadSkipLog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(skipLogKey);
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw) as List<dynamic>;
      return list.whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return const [];
    }
  }

  /// 清空跳过日志。
  static Future<void> clearSkipLog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(skipLogKey);
    } catch (_) {
      // 忽略
    }
  }

  static Future<int> _currentBookId(AccountBookRepository books) async {
    try {
      final current = await books.current();
      return current?.id ?? 1;
    } catch (_) {
      return 1;
    }
  }

  static Transaction _toTransaction(
    AutoRecordCandidate c,
    int accountBookId, {
    String wallet = '',
    bool aiRefined = false,
    String? imagePath,
    String? noteOverride,
    String sourcePlatform = '',
    String? captureId,
  }) {
    final defs = AppCategories.of(c.type);
    final matched = AppCategories.find(c.categoryKey, null);
    final def = matched?.type == c.type
        ? matched!
        : AppCategories.find(_defaultRuleCategory(c.type), null) ?? defs.first;
    final baseNote = noteOverride ?? c.note;
    return Transaction(
      amount: c.amount,
      type: c.type,
      categoryIcon: def.key,
      categoryName: def.name,
      aiAssisted: aiRefined,
      note: aiRefined ? '$baseNote · AI 精析' : baseNote,
      sourcePlatform: sourcePlatform,
      captureId: captureId,
      billTime: c.time,
      accountBookId: accountBookId,
      wallet: wallet,
      reimburseStatus: c.reimburseStatus,
      imagePath: imagePath,
    );
  }
}
