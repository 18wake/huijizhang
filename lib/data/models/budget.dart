/// 预算周期类型：月预算 / 年预算（主流记账 App 通用的「月预算 / 年预算」双选）。
abstract class BudgetPeriod {
  static const String month = 'month';
  static const String year = 'year';

  static const List<String> labels = <String>['月预算', '年预算'];
}

/// 一条预算（表 `budgets`）：每账本 × 周期类型一条，`amount` 为总预算额度。
class Budget {
  Budget({
    this.id,
    required this.accountBookId,
    required this.periodType,
    required this.amount,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int? id;
  final int accountBookId;

  /// 'month' | 'year'
  final String periodType;
  final double amount;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isMonthly => periodType == BudgetPeriod.month;

  factory Budget.fromMap(Map<String, Object?> map) => Budget(
        id: map['id'] as int?,
        accountBookId: map['account_book_id'] as int,
        periodType: map['period_type'] as String,
        amount: (map['amount'] as num).toDouble(),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'account_book_id': accountBookId,
        'period_type': periodType,
        'amount': amount,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };
}

/// 一条分类细分预算（表 `category_budgets`）：挂在某条预算下的每分类额度。
class CategoryBudget {
  CategoryBudget({
    this.id,
    required this.budgetId,
    required this.categoryKey,
    required this.amount,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  final int? id;
  final int budgetId;

  /// 与 `transactions.category_icon` 同源（内置 key 或 `custom:0:名字`）。
  final String categoryKey;
  final double amount;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory CategoryBudget.fromMap(Map<String, Object?> map) => CategoryBudget(
        id: map['id'] as int?,
        budgetId: map['budget_id'] as int,
        categoryKey: map['category_key'] as String,
        amount: (map['amount'] as num).toDouble(),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        if (id != null) 'id': id,
        'budget_id': budgetId,
        'category_key': categoryKey,
        'amount': amount,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };
}

/// 一个分类在本期的实际支出（分类运算的最小单元）。
class CategoryUsage {
  const CategoryUsage({
    required this.key,
    required this.used,
  });

  final String key;
  final double used;
}

/// 预算运算报告：仓储层算好一期内的全部口径，UI 只做展示。
///
/// 计算约定（行业惯例，参照主流记账 App）：
/// - 已用 `totalUsed` = 该账本该周期内全部**支出**合计（收入/转账不占预算）；
/// - 剩余 `remaining` = 总预算 − 已用（负数即超支）；
/// - 进度 `usedRatio` = 已用 ÷ 总预算（>1 即超支，进度环封顶 100% 转红）；
/// - 分类已用按 `category_icon` 分组，未设分类预算的分类也计入明细（无额度行
///   只展示「占总支出」不展示进度）。
class BudgetReport {
  const BudgetReport({
    required this.periodType,
    required this.periodStart,
    required this.periodEnd,
    required this.budget,
    required this.categoryBudgets,
    required this.totalUsed,
    required this.categoryUsage,
  });

  final String periodType;
  final DateTime periodStart;
  final DateTime periodEnd;

  /// null = 本期未设置总预算
  final Budget? budget;
  final List<CategoryBudget> categoryBudgets;

  /// 本期支出合计
  final double totalUsed;

  /// 分类支出（按金额倒序）
  final List<CategoryUsage> categoryUsage;

  double get totalAmount => budget?.amount ?? 0;
  bool get hasBudget => budget != null && budget!.amount > 0;

  /// 剩余额度（负数 = 超支金额）
  double get remaining => totalAmount - totalUsed;

  /// 是否超支
  bool get overBudget => hasBudget && totalUsed > totalAmount;

  /// 已用进度 0.0 ~ 1.0+（未设预算时 0）
  double get usedRatio => totalAmount > 0 ? totalUsed / totalAmount : 0;

  /// 剩余百分比 0 ~ 100（超支时为 0）
  double get surplusPercent {
    if (totalAmount <= 0) {
      return 0;
    }
    final v = (totalAmount - totalUsed) / totalAmount * 100;
    return v < 0 ? 0 : v;
  }

  /// 分类已用查找
  double usedOf(String categoryKey) {
    for (final u in categoryUsage) {
      if (u.key == categoryKey) {
        return u.used;
      }
    }
    return 0;
  }
}
