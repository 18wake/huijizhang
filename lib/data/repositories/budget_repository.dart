import 'package:sqflite/sqflite.dart' as sq;

import '../../core/constants/categories.dart';
import '../models/budget.dart';


/// 预算数据仓储：总预算（月/年）与分类细分预算的读写 + 周期运算。
///
/// 计算全部下推 SQLite（SUM / GROUP BY），账单量大时也不进内存过滤；
/// 一律过滤软删除；转账与收入不占预算。
class BudgetRepository {
  BudgetRepository(this._db);

  final sq.Database _db;
  static const String table = 'budgets';
  static const String catTable = 'category_budgets';

  /// 取某账本某周期的预算（没有则 null）。
  Future<Budget?> byType(int accountBookId, String periodType) async {
    final rows = await _db.query(
      table,
      where: 'account_book_id = ? AND period_type = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[accountBookId, periodType],
      limit: 1,
    );
    return rows.isEmpty ? null : Budget.fromMap(rows.first);
  }

  /// 新增 / 更新总预算（每账本每周期一条，唯一键兜底覆盖）。
  Future<int> upsert(int accountBookId, String periodType, double amount) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.insert(
      table,
      <String, Object?>{
        'account_book_id': accountBookId,
        'period_type': periodType,
        'amount': amount,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: sq.ConflictAlgorithm.abort,
    );
  }

  /// 修改已有预算的额度。
  Future<void> updateAmount(Budget budget, double amount) async {
    await _db.update(
      table,
      <String, Object?>{
        'amount': amount,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[budget.id],
    );
  }

  /// 删除预算（软删 + 连带软删其分类预算）。
  Future<void> remove(Budget budget) async {
    final id = budget.id;
    if (id == null) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.update(
        catTable,
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'budget_id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[id],
      );
      await txn.update(
        table,
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  /// 某预算下的分类预算列表。
  Future<List<CategoryBudget>> categories(int budgetId) async {
    final rows = await _db.query(
      catTable,
      where: 'budget_id = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[budgetId],
      orderBy: 'updated_at DESC',
    );
    return rows.map(CategoryBudget.fromMap).toList();
  }

  /// 设置 / 修改一条分类预算（总预算不存在时先自动建一条 0 额度总预算，
  /// 允许只设分类预算不设总预算）。
  Future<void> setCategory(
    int accountBookId,
    String periodType,
    String categoryKey,
    double amount,
  ) async {
    await _db.transaction((txn) async {
      final existingBudget = await _byTypeTx(txn, accountBookId, periodType);
      final int budgetId;
      if (existingBudget == null) {
        final now = DateTime.now().millisecondsSinceEpoch;
        budgetId = await txn.insert(
          table,
          <String, Object?>{
            'account_book_id': accountBookId,
            'period_type': periodType,
            'amount': 0,
            'created_at': now,
            'updated_at': now,
          },
        );
      } else {
        budgetId = existingBudget.id!;
      }
      final existing = await txn.query(
        catTable,
        where:
            'budget_id = ? AND category_key = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[budgetId, categoryKey],
        limit: 1,
      );
      final now2 = DateTime.now().millisecondsSinceEpoch;
      if (existing.isEmpty) {
        await txn.insert(catTable, <String, Object?>{
          'budget_id': budgetId,
          'category_key': categoryKey,
          'amount': amount,
          'created_at': now2,
          'updated_at': now2,
        });
      } else {
        await txn.update(
          catTable,
          <String, Object?>{'amount': amount, 'updated_at': now2},
          where: 'id = ?',
          whereArgs: <Object?>[existing.first['id']],
        );
      }
    });
  }

  /// 删除一条分类预算（软删）。
  Future<void> removeCategory(CategoryBudget cb) async {
    final id = cb.id;
    if (id == null) {
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.update(
      catTable,
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 周期窗口：月 = 当月 1 号 ~ 下月 1 号；年 = 1 月 1 日 ~ 次年 1 月 1 日。
  /// 以 [now] 所属期为准（预算页展示当前期）。
  static (DateTime, DateTime) periodRange(String periodType, DateTime now) {
    if (periodType == BudgetPeriod.year) {
      return (DateTime(now.year, 1), DateTime(now.year + 1, 1));
    }
    return (DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
  }

  /// 汇总运算：预算 + 分类预算 + 本期支出 + 分类支出聚合，一次拿全。
  Future<BudgetReport> report(
    int accountBookId,
    String periodType, {
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final (start, end) = periodRange(periodType, at);
    final budget = await byType(accountBookId, periodType);
    final catBudgets =
        budget == null ? const <CategoryBudget>[] : await categories(budget.id!);

    final usedRows = await _db.rawQuery('''
SELECT category_icon, COALESCE(SUM(amount), 0) AS used
FROM transactions
WHERE type = ? AND deleted_at IS NULL
  AND account_book_id = ?
  AND bill_time >= ? AND bill_time < ?
GROUP BY category_icon
''', <Object?>[
      TxType.expense,
      accountBookId,
      start.millisecondsSinceEpoch,
      end.millisecondsSinceEpoch,
    ]);
    final usage = usedRows
        .map((r) => CategoryUsage(
              key: r['category_icon'] as String? ?? '',
              used: (r['used'] as num).toDouble(),
            ))
        .toList()
      ..sort((a, b) => b.used.compareTo(a.used));
    var totalUsed = 0.0;
    for (final u in usage) {
      totalUsed += u.used;
    }

    return BudgetReport(
      periodType: periodType,
      periodStart: start,
      periodEnd: end,
      budget: budget,
      categoryBudgets: catBudgets,
      totalUsed: totalUsed,
      categoryUsage: usage,
    );
  }

  Future<Budget?> _byTypeTx(
    sq.DatabaseExecutor txn,
    int accountBookId,
    String periodType,
  ) async {
    final rows = await txn.query(
      table,
      where: 'account_book_id = ? AND period_type = ? AND deleted_at IS NULL',
      whereArgs: <Object?>[accountBookId, periodType],
      limit: 1,
    );
    return rows.isEmpty ? null : Budget.fromMap(rows.first);
  }
}
