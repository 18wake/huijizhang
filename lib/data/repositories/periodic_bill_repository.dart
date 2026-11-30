import 'package:sqflite/sqflite.dart' as sq;

import '../models/periodic_bill.dart';
import '../models/transaction.dart';
import 'transaction_repository.dart';

/// 生成器一次执行的结果（供 UI 提示）。
class GenerateResult {
  const GenerateResult({required this.count, required this.finished});

  /// 本次生成的账单笔数
  final int count;

  /// 本次执行后完成 / 结束的计划数（分期还完、到达截止日期）
  final int finished;

  bool get isEmpty => count == 0;
}

/// 周期 / 分期账单仓储：计划 CRUD + 到期账单生成器。
///
/// 生成器（`generateDue`）扫描 `next_run_date <= 现在` 的进行中计划，
/// 为每期生成一条账单并顺延下次执行日期，全部在一个本地事务里完成：
/// 要么账单与顺延一起落库，要么都不落，绝不产生"生成了账单却没顺延"的脏状态。
class PeriodicBillRepository {
  PeriodicBillRepository(this._db);

  final sq.Database _db;
  static const String table = 'periodic_bills';

  /// 全部有效计划（进行中的在前，再按下次执行日期升序）。
  Future<List<PeriodicBill>> all() async {
    final rows = await _db.query(
      table,
      where: 'deleted_at IS NULL',
      orderBy: 'status DESC, next_run_date ASC, id ASC',
    );
    return rows.map(PeriodicBill.fromMap).toList();
  }

  Future<PeriodicBill?> byId(int id) async {
    final rows = await _db.query(table,
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[id],
        limit: 1);
    return rows.isEmpty ? null : PeriodicBill.fromMap(rows.first);
  }

  Future<int> insert(PeriodicBill bill) {
    return _db.insert(table, bill.toMap()..remove('id'));
  }

  Future<void> update(PeriodicBill bill) async {
    final id = bill.id;
    if (id == null) {
      throw ArgumentError('更新周期账单需要已存在的 id');
    }
    final values = bill.toMap()
      ..remove('id')
      ..['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    await _db.update(table, values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 暂停 / 恢复：status 1 进行中 / 0 已结束。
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

  /// 到期生成器：为所有到期计划批量生成账单并顺延。
  ///
  /// 扫描条件：进行中（status=1）且 `next_run_date <= [now]`；
  /// 分期计划还要求未还清（paid_periods < total_periods）。
  /// 一次最多补 24 期（防止长期未打开 App 时无限补账）。
  Future<GenerateResult> generateDue({DateTime? now}) async {
    final moment = now ?? DateTime.now();
    final rows = await _db.query(
      table,
      where:
          'deleted_at IS NULL AND status = 1 AND is_subscription = 0 AND next_run_date <= ?',
      whereArgs: <Object?>[moment.millisecondsSinceEpoch],
      orderBy: 'next_run_date ASC, id ASC',
    );

    var total = 0;
    var finished = 0;
    for (final row in rows) {
      final result = await _runOne(PeriodicBill.fromMap(row), moment);
      total += result.count;
      if (result.finished) {
        finished += 1;
      }
    }
    return GenerateResult(count: total, finished: finished);
  }

  /// 手动立即生成下一期账单（不受到期日限制）。
  ///
  /// 账单日期取**当天**（[DateTime.now]），保证「立即生成一期」的账单
  /// 马上出现在当日 / 当月流水中；自动到期生成仍按计划的 nextRunDate 记账。
  Future<({int count, bool finished})> generateNext(int id) async {
    final bill = await byId(id);
    if (bill == null) {
      return (count: 0, finished: false);
    }
    final now = DateTime.now();
    return _runOne(bill, now, single: true, force: true, billTimeOverride: now);
  }

  /// 单个计划的到期生成：账单写入与期数 / 下次执行顺延在同一事务里完成。
  ///
  /// [single] 只生成一期（手动触发）；[force] 不检查到期日（立即生成本期）。
  Future<({int count, bool finished})> _runOne(
    PeriodicBill bill,
    DateTime now, {
    bool single = false,
    bool force = false,
    DateTime? billTimeOverride,
  }) async {
    final id = bill.id;
    if (id == null) {
      return (count: 0, finished: false);
    }

    var current = bill;
    final due = <Transaction>[];
    // 防御：单个计划一次最多补 24 期
    for (var i = 0; i < 24; i++) {
      if (current.status != 1) {
        break;
      }
      if (!force && current.nextRunDate.isAfter(now)) {
        break;
      }
      if (current.isInstallment &&
          current.totalPeriods != null &&
          current.paidPeriods >= current.totalPeriods!) {
        break;
      }
      if (current.endDate != null &&
          current.nextRunDate.isAfter(current.endDate!)) {
        break;
      }
      final paid = current.paidPeriods + 1;
      // 订阅需以实际扣款为准：到期扫描只顺延日期，手动确认时才入账。
      if (!current.isSubscription || force) {
        due.add(Transaction(
          amount: current.amount,
          type: current.type,
          categoryIcon: current.categoryIcon,
          categoryName: current.categoryName,
          note: current.note,
          billTime: billTimeOverride ?? current.nextRunDate,
          accountBookId: current.accountBookId,
          isInstallment: current.isInstallment,
          periodicBillId: id,
          installmentNo: current.isInstallment && current.totalPeriods != null
              ? '$paid/${current.totalPeriods}'
              : null,
        ));
      }
      final nextRun = current.computeNextRunDate();
      final done = _isFinished(current, nextRun, paid);
      current = _advance(current, nextRun, paid, done ? 0 : 1);
      if (done || single) {
        break;
      }
    }

    if (due.isEmpty && current.nextRunDate == bill.nextRunDate) {
      return (count: 0, finished: false);
    }
    final finished = current.status == 0;
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final tx in due) {
        batch.insert(
          TransactionRepository.table,
          tx.toMap()..remove('id'),
          conflictAlgorithm: sq.ConflictAlgorithm.replace,
        );
      }
      batch.update(
        table,
        <String, Object?>{
          'next_run_date': current.nextRunDate.millisecondsSinceEpoch,
          'paid_periods': current.paidPeriods,
          'status': current.status,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
      await batch.commit(noResult: true);
    });
    return (count: due.length, finished: finished);
  }

  /// 生成一期之后是否应结束该计划：分期还清、或下次执行越过截止日期。
  bool _isFinished(PeriodicBill bill, DateTime nextRun, int paidPeriods) {
    if (bill.isInstallment &&
        bill.totalPeriods != null &&
        paidPeriods >= bill.totalPeriods!) {
      return true;
    }
    final end = bill.endDate;
    return end != null && nextRun.isAfter(end);
  }

  PeriodicBill _advance(
    PeriodicBill bill,
    DateTime nextRun,
    int paidPeriods,
    int status,
  ) =>
      PeriodicBill(
        id: bill.id,
        name: bill.name,
        amount: bill.amount,
        type: bill.type,
        categoryIcon: bill.categoryIcon,
        categoryName: bill.categoryName,
        note: bill.note,
        accountBookId: bill.accountBookId,
        frequency: bill.frequency,
        intervalCount: bill.intervalCount,
        anchorDay: bill.anchorDay,
        startDate: bill.startDate,
        endDate: bill.endDate,
        nextRunDate: nextRun,
        autoPost: bill.autoPost,
        isInstallment: bill.isInstallment,
        isSubscription: bill.isSubscription,
        paymentPlatform: bill.paymentPlatform,
        reminderDays: bill.reminderDays,
        totalPeriods: bill.totalPeriods,
        paidPeriods: paidPeriods,
        status: status,
        createdAt: bill.createdAt,
      );
}
