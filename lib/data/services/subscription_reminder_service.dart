import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/periodic_bill.dart';

/// 将未来 12 次订阅扣款提醒注册到 Android 系统通知。
class SubscriptionReminderService {
  SubscriptionReminderService._();

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static const _idsKey = 'subscription_reminder_notification_ids';
  static bool _initialized = false;

  static Future<void> sync(List<PeriodicBill> plans,
      {bool requestPermission = false}) async {
    if (!Platform.isAndroid) return;
    final subscriptions =
        plans.where((item) => item.status == 1 && item.isSubscription).toList();
    if (subscriptions.isEmpty && !_initialized) return;
    await _initialize();
    if (requestPermission && subscriptions.isNotEmpty) {
      await _notifications
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }

    final preferences = await SharedPreferences.getInstance();
    final oldIds = preferences.getStringList(_idsKey) ?? const <String>[];
    for (final value in oldIds) {
      final id = int.tryParse(value);
      if (id != null) await _notifications.cancel(id);
    }

    final ids = <String>[];
    final now = DateTime.now();
    for (final plan in subscriptions) {
      var due = plan.nextRunDate;
      for (var occurrence = 0; occurrence < 12; occurrence++) {
        if (plan.endDate != null && due.isAfter(plan.endDate!)) break;
        final reminderDay = due.subtract(Duration(days: plan.reminderDays));
        final localReminder =
            DateTime(reminderDay.year, reminderDay.month, reminderDay.day, 9);
        if (localReminder.isAfter(now)) {
          final id = _notificationId(plan.id ?? 0, occurrence);
          final platform =
              plan.paymentPlatform.isEmpty ? '' : ' · ${plan.paymentPlatform}';
          await _notifications.zonedSchedule(
            id,
            '订阅即将扣款：${plan.name}',
            '预计 ${_dateLabel(due)} 扣款 ${plan.amount.toStringAsFixed(2)} 元$platform',
            tz.TZDateTime.from(localReminder, tz.local),
            const NotificationDetails(
              android: AndroidNotificationDetails(
                'subscription_reminders',
                '订阅扣款提醒',
                channelDescription: '在订阅服务扣款前提醒你核对费用',
                importance: Importance.high,
                priority: Priority.high,
              ),
            ),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          );
          ids.add('$id');
        }
        due = plan.nextRunDateAfter(due);
      }
    }
    await preferences.setStringList(_idsKey, ids);
  }

  static Future<void> _initialize() async {
    if (_initialized) return;
    tz_data.initializeTimeZones();
    try {
      tz.setLocalLocation(
          tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Shanghai'));
    }
    await _notifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_stat_huijizhang'),
      ),
    );
    _initialized = true;
  }

  static int _notificationId(int planId, int occurrence) =>
      0x51000000 | ((planId * 16 + occurrence) & 0x00ffffff);

  static String _dateLabel(DateTime date) =>
      '${date.year}年${date.month}月${date.day}日';
}
