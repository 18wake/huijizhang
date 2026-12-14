import '../../core/constants/categories.dart';

/// 账单（表 `transactions`）。
///
/// 金额存正数，收支方向由 [type] 决定：0 支出 / 1 收入 / 2 转账。
/// [billTime] 是倒序排序与按日分组的唯一时间依据。
class Transaction {
  Transaction({
    this.id,
    required this.amount,
    required this.type,
    required this.categoryIcon,
    required this.categoryName,
    this.note,
    required this.billTime,
    required this.accountBookId,
    this.wallet = '',
    this.sourcePlatform = '',
    this.captureId,
    this.aiAssisted = false,
    this.reimburseStatus = 0,
    this.isInstallment = false,
    this.periodicBillId,
    this.installmentNo,
    this.imagePath,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
  })  : createdAt = createdAt ?? billTime,
        updatedAt = updatedAt ?? billTime;

  final int? id;
  final double amount;
  final int type;
  final String categoryIcon;
  final String categoryName;
  final String? note;
  final DateTime billTime;
  final int accountBookId;

  /// 所属钱包（钱包名，空串 = 未指定）。内置「微信钱包」「支付宝钱包」。
  final String wallet;

  /// 记录来自哪个平台，与付款钱包独立保存。
  final String sourcePlatform;

  /// 自动采集交易ID，独立于通知ID与人工重复记账动作。
  final String? captureId;
  final bool aiAssisted;

  /// 旧版自动记账把来源写入备注前缀；仅识别已知平台，不猜测付款钱包。
  String get displaySourcePlatform {
    if (sourcePlatform.isNotEmpty) return sourcePlatform;
    final prefix = (note ?? '').split('·').first.trim();
    return const <String>{
      '微信支付',
      '支付宝',
      'QQ钱包',
      '云闪付',
      '美团',
      '美团外卖',
      '拼多多',
      '京东',
      '淘宝',
      '抖音',
      '饿了么',
      '数字人民币'
    }.contains(prefix)
        ? prefix
        : '';
  }

  /// 0 不可报销 / 1 可报销 / 2 已报销
  final int reimburseStatus;

  /// 是否分期
  final bool isInstallment;

  /// 来源周期账单 ID（由周期账单生成时回填）
  final int? periodicBillId;

  /// 分期期次，如 `3/6`
  final String? installmentNo;

  /// 账单图片本地路径（无障碍自动记账截图支付完成页，可空）。
  final String? imagePath;

  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get isExpense => type == TxType.expense;
  bool get isIncome => type == TxType.income;
  bool get isTransfer => type == TxType.transfer;
  bool get canReimburse => reimburseStatus > 0;

  factory Transaction.fromMap(Map<String, Object?> map) => Transaction(
        id: map['id'] as int?,
        amount: (map['amount'] as num).toDouble(),
        type: map['type'] as int,
        categoryIcon: map['category_icon'] as String,
        categoryName: map['category_name'] as String,
        note: map['note'] as String?,
        billTime: DateTime.fromMillisecondsSinceEpoch(map['bill_time'] as int),
        accountBookId: map['account_book_id'] as int,
        wallet: map['wallet'] as String? ?? '',
        sourcePlatform: map['source_platform'] as String? ?? '',
        captureId: map['capture_id'] as String?,
        aiAssisted: map['ai_assisted'] == 1,
        reimburseStatus: map['reimburse_status'] as int? ?? 0,
        isInstallment: (map['is_installment'] as int? ?? 0) == 1,
        periodicBillId: map['periodic_bill_id'] as int?,
        installmentNo: map['installment_no'] as String?,
        imagePath: map['image_path'] as String?,
        createdAt: _toDate(map['created_at']),
        updatedAt: _toDate(map['updated_at']),
        deletedAt: _toDate(map['deleted_at']),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'amount': amount,
        'type': type,
        'category_icon': categoryIcon,
        'category_name': categoryName,
        'note': note,
        'bill_time': billTime.millisecondsSinceEpoch,
        'account_book_id': accountBookId,
        'wallet': wallet,
        'source_platform': sourcePlatform,
        'ai_assisted': aiAssisted ? 1 : 0,
        'capture_id': captureId?.isNotEmpty == true ? captureId : null,
        'reimburse_status': reimburseStatus,
        'is_installment': isInstallment ? 1 : 0,
        'periodic_bill_id': periodicBillId,
        'installment_no': installmentNo,
        'image_path': imagePath,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'deleted_at': deletedAt?.millisecondsSinceEpoch,
      };

  Transaction copyWith({
    int? id,
    double? amount,
    int? type,
    String? categoryIcon,
    String? categoryName,
    String? note,
    DateTime? billTime,
    int? accountBookId,
    String? wallet,
    String? sourcePlatform,
    String? captureId,
    int? reimburseStatus,
    bool? isInstallment,
    int? periodicBillId,
    String? installmentNo,
    String? imagePath,
    DateTime? deletedAt,
  }) =>
      Transaction(
        id: id ?? this.id,
        amount: amount ?? this.amount,
        type: type ?? this.type,
        categoryIcon: categoryIcon ?? this.categoryIcon,
        categoryName: categoryName ?? this.categoryName,
        note: note ?? this.note,
        billTime: billTime ?? this.billTime,
        accountBookId: accountBookId ?? this.accountBookId,
        wallet: wallet ?? this.wallet,
        sourcePlatform: sourcePlatform ?? displaySourcePlatform,
        captureId: captureId ?? this.captureId,
        aiAssisted: aiAssisted,
        reimburseStatus: reimburseStatus ?? this.reimburseStatus,
        isInstallment: isInstallment ?? this.isInstallment,
        periodicBillId: periodicBillId ?? this.periodicBillId,
        installmentNo: installmentNo ?? this.installmentNo,
        imagePath: imagePath ?? this.imagePath,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
        deletedAt: deletedAt ?? this.deletedAt,
      );

  static DateTime? _toDate(Object? value) =>
      value == null ? null : DateTime.fromMillisecondsSinceEpoch(value as int);

  @override
  String toString() =>
      'Transaction(id: $id, $categoryName, $amount, type: $type, $billTime)';
}
