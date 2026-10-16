import 'package:sqflite/sqflite.dart' as sq;

import '../models/savings_plan.dart';

/// 存钱计划仓储：目标 CRUD + 存钱（累计入账）+ 状态流转。
class SavingsPlanRepository {
  SavingsPlanRepository(this._db);

  final sq.Database _db;
  static const String table = 'savings_plans';

  /// 全部有效计划（进行中的在前，再按创建时间倒序）。
  Future<List<SavingsPlan>> all() async {
    final rows = await _db.query(
      table,
      where: 'deleted_at IS NULL',
      orderBy: 'status ASC, created_at DESC, id DESC',
    );
    return rows.map(SavingsPlan.fromMap).toList();
  }

  Future<SavingsPlan?> byId(int id) async {
    final rows = await _db.query(table,
        where: 'id = ? AND deleted_at IS NULL', whereArgs: <Object?>[id],
        limit: 1);
    return rows.isEmpty ? null : SavingsPlan.fromMap(rows.first);
  }

  Future<int> insert(SavingsPlan plan) {
    return _db.insert(table, plan.toMap()..remove('id'));
  }

  Future<void> update(SavingsPlan plan) async {
    final id = plan.id;
    if (id == null) {
      throw ArgumentError('更新存钱计划需要已存在的 id');
    }
    final values = plan.toMap()
      ..remove('id')
      ..['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    await _db.update(table, values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 存一笔：累计 [amount] 到已存金额；存满自动置为「已达成」(status=2)。
  ///
  /// 读-改-写在一个事务里完成，保证并发下不丢更新。
  Future<SavingsPlan?> deposit(int id, double amount) async {
    if (amount <= 0) {
      throw ArgumentError('存钱金额必须大于 0');
    }
    return _db.transaction<SavingsPlan?>((txn) async {
      final rows = await txn.query(table,
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: <Object?>[id],
          limit: 1);
      if (rows.isEmpty) {
        return null;
      }
      final plan = SavingsPlan.fromMap(rows.first);
      final saved = plan.savedAmount + amount;
      final status = saved >= plan.targetAmount ? 2 : plan.status;
      await txn.update(
        table,
        <String, Object?>{
          'saved_amount': saved,
          'status': status,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      return SavingsPlan(
        id: plan.id,
        name: plan.name,
        targetAmount: plan.targetAmount,
        savedAmount: saved,
        icon: plan.icon,
        deadline: plan.deadline,
        planType: plan.planType,
        monthlyAmount: plan.monthlyAmount,
        startDate: plan.startDate,
        status: status,
        accountBookId: plan.accountBookId,
        createdAt: plan.createdAt,
      );
    });
  }

  /// 状态流转：1 进行中 / 2 已达成 / 0 已终止。
  Future<void> setStatus(int id, int status) async {
    await _db.update(
      table,
      <String, Object?>{
        'status': status,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> softDelete(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.update(
      table,
      <String, Object?>{'deleted_at': now, 'updated_at': now},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
