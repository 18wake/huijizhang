/// 周期 / 分期账单（表 `periodic_bills`）。
///
/// 一份计划到期后按 [frequency] + [intervalCount] 顺延 [nextRunDate]，
/// 生成器（二期）据此批量生成账单，生成动作走本地事务。
class PeriodicBill {
  PeriodicBill({
    this.id,
    required this.name,
    required this.amount,
    this.type = 0,
    required this.categoryIcon,
    required this.categoryName,
    this.note,
    required this.accountBookId,
    required this.frequency,
    this.intervalCount = 1,
    this.anchorDay,
    required this.startDate,
    this.endDate,
    required this.nextRunDate,
    this.autoPost = true,
    this.isInstallment = false,
    this.isSubscription = false,
    this.paymentPlatform = '',
    this.reminderDays = 1,
    this.totalPeriods,
    this.paidPeriods = 0,
    this.status = 1,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int? id;
  final String name;
  final double amount;

  /// 0 支出 / 1 收入 / 2 转账
  final int type;
  final String categoryIcon;
  final String categoryName;
  final String? note;
  final int accountBookId;

  /// daily / weekly / monthly / yearly
  final String frequency;

  /// 间隔数，如「每 2 月一次」= 2
  final int intervalCount;

  /// 锚点：月周期=几号(1-31)，周周期=周几(1-7)
  final int? anchorDay;

  final DateTime startDate;
  final DateTime? endDate;

  /// 下次生成日期（生成器扫描依据）
  final DateTime nextRunDate;

  /// true 到期自动生成账单；false 仅本地提醒
  final bool autoPost;
  final bool isInstallment;
  final bool isSubscription;
  final String paymentPlatform;
  final int reminderDays;
  final int? totalPeriods;
  final int paidPeriods;

  /// 1 进行中 / 0 已结束
  final int status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// 进度文案，如 `3/6`
  String get periodLabel =>
      totalPeriods == null ? '' : '$paidPeriods/$totalPeriods';

  /// 由当前 [nextRunDate] 顺延得到下一次执行日期（自然月做末日收敛，如 1/31 → 2/28）。
  DateTime computeNextRunDate() => nextRunDateAfter(nextRunDate);

  /// 由给定日期顺延，用于提前生成多期订阅提醒。
  DateTime nextRunDateAfter(DateTime base) {
    switch (frequency) {
      case 'daily':
        return base.add(Duration(days: intervalCount));
      case 'weekly':
        return base.add(Duration(days: 7 * intervalCount));
      case 'yearly':
        final year = base.year + intervalCount;
        final maxDay = DateTime(year, base.month + 1, 0).day;
        return DateTime(
            year, base.month, base.day > maxDay ? maxDay : base.day);
      case 'monthly':
      default:
        final targetMonth = base.month + intervalCount;
        final year = base.year + (targetMonth - 1) ~/ 12;
        final month = (targetMonth - 1) % 12 + 1;
        final maxDay = DateTime(year, month + 1, 0).day;
        final wanted = anchorDay ?? base.day;
        final day = wanted > maxDay ? maxDay : (wanted < 1 ? 1 : wanted);
        return DateTime(year, month, day);
    }
  }

  factory PeriodicBill.fromMap(Map<String, Object?> map) => PeriodicBill(
        id: map['id'] as int?,
        name: map['name'] as String,
        amount: (map['amount'] as num).toDouble(),
        type: map['type'] as int? ?? 0,
        categoryIcon: map['category_icon'] as String,
        categoryName: map['category_name'] as String,
        note: map['note'] as String?,
        accountBookId: map['account_book_id'] as int,
        frequency: map['frequency'] as String,
        intervalCount: map['interval_count'] as int? ?? 1,
        anchorDay: map['anchor_day'] as int?,
        startDate: _toDate(map['start_date'])!,
        endDate: _toDate(map['end_date']),
        nextRunDate: _toDate(map['next_run_date'])!,
        autoPost: (map['auto_post'] as int? ?? 1) == 1,
        isInstallment: (map['is_installment'] as int? ?? 0) == 1,
        isSubscription: (map['is_subscription'] as int? ?? 0) == 1,
        paymentPlatform: map['payment_platform'] as String? ?? '',
        reminderDays: map['reminder_days'] as int? ?? 1,
        totalPeriods: map['total_periods'] as int?,
        paidPeriods: map['paid_periods'] as int? ?? 0,
        status: map['status'] as int? ?? 1,
        createdAt: _toDate(map['created_at']) ?? DateTime.now(),
        updatedAt: _toDate(map['updated_at']) ?? DateTime.now(),
        deletedAt: _toDate(map['deleted_at']),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'amount': amount,
        'type': type,
        'category_icon': categoryIcon,
        'category_name': categoryName,
        'note': note,
        'account_book_id': accountBookId,
        'frequency': frequency,
        'interval_count': intervalCount,
        'anchor_day': anchorDay,
        'start_date': startDate.millisecondsSinceEpoch,
        'end_date': endDate?.millisecondsSinceEpoch,
        'next_run_date': nextRunDate.millisecondsSinceEpoch,
        'auto_post': autoPost ? 1 : 0,
        'is_installment': isInstallment ? 1 : 0,
        'is_subscription': isSubscription ? 1 : 0,
        'payment_platform': paymentPlatform,
        'reminder_days': reminderDays,
        'total_periods': totalPeriods,
        'paid_periods': paidPeriods,
        'status': status,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'deleted_at': deletedAt?.millisecondsSinceEpoch,
      };

  static DateTime? _toDate(Object? value) =>
      value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int);
}
