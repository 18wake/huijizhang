import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/categories.dart';
import '../models/transaction.dart';
import '../repositories/account_book_repository.dart';
import '../repositories/transaction_repository.dart';
import 'notification_parser.dart';

/// Kotlin 侧暂存的一条原始通知。
class RawNotificationItem {
  const RawNotificationItem({
    required this.id,
    required this.packageName,
    required this.title,
    required this.text,
    required this.time,
  });

  final String id;
  final String packageName;
  final String title;
  final String text;
  final DateTime time;

  factory RawNotificationItem.fromMap(Map<String, dynamic> m) {
    final millis = m['time'];
    return RawNotificationItem(
      id: (m['id'] ?? '') as String,
      packageName: (m['package'] ?? '') as String,
      title: (m['title'] ?? '') as String,
      text: (m['text'] ?? '') as String,
      time: millis is num
          ? DateTime.fromMillisecondsSinceEpoch(millis.toInt())
          : DateTime.now(),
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

  /// 总开关读取。默认开启（未获通知授权前不会捕获任何内容）。
  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(enabledKey) ?? true;
  }

  /// 总开关写入。
  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(enabledKey, value);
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

  /// 取出并清空暂存通知。通道不可用时返回空列表。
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
    return recordItems(items, transactions: transactions, books: books);
  }

  /// 将一批原始通知解析入账（不依赖通道，可直接测试），返回成功入账笔数。
  static Future<int> recordItems(
    List<RawNotificationItem> items, {
    required TransactionRepository transactions,
    required AccountBookRepository books,
    int? bookId,
  }) async {
    if (items.isEmpty) return 0;
    final targetBook = bookId ?? await _currentBookId(books);
    int count = 0;
    for (final item in items) {
      final candidate = NotificationParser.parse(
        packageName: item.packageName,
        title: item.title,
        body: item.text,
        time: item.time,
      );
      if (candidate == null) continue;
      await transactions.insert(_toTransaction(candidate, targetBook));
      count++;
    }
    return count;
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
    int accountBookId,
  ) {
    final defs = AppCategories.of(c.type);
    CategoryDef? def;
    for (final d in defs) {
      if (d.key == c.categoryKey) {
        def = d;
        break;
      }
    }
    def ??= AppCategories.find(
      c.type == TxType.income ? 'other_income' : 'other_expense',
      null,
    );
    return Transaction(
      amount: c.amount,
      type: c.type,
      categoryIcon: (def ?? defs.first).key,
      categoryName: (def ?? defs.first).name,
      note: c.note,
      billTime: c.time,
      accountBookId: accountBookId,
    );
  }
}
