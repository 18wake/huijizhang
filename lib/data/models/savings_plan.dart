/// 存钱计划（表 `savings_plans`）——本地储蓄目标进度管理。
class SavingsPlan {
  SavingsPlan({
    this.id,
    required this.name,
    required this.targetAmount,
    this.savedAmount = 0,
    this.icon,
    this.deadline,
    this.planType = 'flexible',
    this.monthlyAmount,
    this.note,
    this.imagePaths,
    required this.startDate,
    this.status = 1,
    this.accountBookId,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int? id;
  final String name;
  final double targetAmount;
  final double savedAmount;
  final String? icon;
  final DateTime? deadline;

  /// fixed 固定月存 / flexible 灵活存
  final String planType;
  final double? monthlyAmount;

  /// 用户备注（可选）
  final String? note;

  /// 图片路径（多张以换行分隔，应用私有目录绝对路径）
  final String? imagePaths;

  /// 图片路径列表（空表示无图）
  List<String> get images {
    final raw = imagePaths;
    if (raw == null || raw.trim().isEmpty) {
      return const <String>[];
    }
    return raw
        .split('\n')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  final DateTime startDate;

  /// 1 进行中 / 2 已达成 / 0 已终止
  final int status;
  final int? accountBookId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  /// 完成度 0.0 ~ 1.0
  double get progress {
    if (targetAmount <= 0) {
      return 0;
    }
    final value = savedAmount / targetAmount;
    return value < 0 ? 0 : (value > 1 ? 1 : value);
  }

  double get remaining =>
      targetAmount - savedAmount < 0 ? 0 : targetAmount - savedAmount;

  bool get isAchieved => savedAmount >= targetAmount;

  factory SavingsPlan.fromMap(Map<String, Object?> map) => SavingsPlan(
        id: map['id'] as int?,
        name: map['name'] as String,
        targetAmount: (map['target_amount'] as num).toDouble(),
        savedAmount: (map['saved_amount'] as num? ?? 0).toDouble(),
        icon: map['icon'] as String?,
        deadline: _toDate(map['deadline']),
        planType: map['plan_type'] as String? ?? 'flexible',
        monthlyAmount: (map['monthly_amount'] as num?)?.toDouble(),
        note: map['note'] as String?,
        imagePaths: map['image_paths'] as String?,
        startDate: _toDate(map['start_date'])!,
        status: map['status'] as int? ?? 1,
        accountBookId: map['account_book_id'] as int?,
        createdAt: _toDate(map['created_at']) ?? DateTime.now(),
        updatedAt: _toDate(map['updated_at']) ?? DateTime.now(),
        deletedAt: _toDate(map['deleted_at']),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'name': name,
        'target_amount': targetAmount,
        'saved_amount': savedAmount,
        'icon': icon,
        'deadline': deadline?.millisecondsSinceEpoch,
        'plan_type': planType,
        'monthly_amount': monthlyAmount,
        'note': note,
        'image_paths': imagePaths,
        'start_date': startDate.millisecondsSinceEpoch,
        'status': status,
        'account_book_id': accountBookId,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'deleted_at': deletedAt?.millisecondsSinceEpoch,
      };

  static DateTime? _toDate(Object? value) => value == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(value as int);
}
