import 'package:sqflite/sqflite.dart' as sq;

import '../models/transaction.dart';

/// 账单数据仓储：主页流水、月度查询、搜索、报销打标、软删除、批量写。
///
/// 所有写操作都在本地事务中完成；所有查询统一过滤软删除。
class TransactionRepository {
  TransactionRepository(this._db);

  final sq.Database _db;
  static const String table = 'transactions';

  /// 某月账单（倒序：最近的花费在最上面）。
  ///
  /// [month] 取任意日期，内部归一到该月 1 号 00:00；使用半开区间
  /// `[月初, 下月初)`，不会漏掉月末最后一天的账单，并命中
  /// `idx_txn_book_time` 索引。
  Future<List<Transaction>> byMonth(DateTime month, {int? bookId}) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    return _query(
      where: <String>[
        'bill_time >= ?',
        'bill_time < ?',
        if (bookId != null) 'account_book_id = ?',
      ],
      args: <Object?>[
        start.millisecondsSinceEpoch,
        end.millisecondsSinceEpoch,
        if (bookId != null) bookId,
      ],
    );
  }

  /// 条件搜索（搜索账单）：关键词 + 时间段 + 类型 + 账本 + 报销状态。
  Future<List<Transaction>> search({
    String? keyword,
    DateTime? from,
    DateTime? to,
    int? type,
    int? bookId,
    List<int>? reimburseStatuses,
    int limit = 200,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    final kw = keyword?.trim();
    if (kw != null && kw.isNotEmpty) {
      where.add('(note LIKE ? OR category_name LIKE ?)');
      args
        ..add('%$kw%')
        ..add('%$kw%');
    }
    if (from != null) {
      where.add('bill_time >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.add('bill_time < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    if (type != null) {
      where.add('type = ?');
      args.add(type);
    }
    if (bookId != null) {
      where.add('account_book_id = ?');
      args.add(bookId);
    }
    final statuses = reimburseStatuses;
    if (statuses != null && statuses.isNotEmpty) {
      where.add('reimburse_status IN (${statuses.map((_) => '?').join(',')})');
      args.addAll(statuses);
    }
    return _query(where: where, args: args, limit: limit);
  }

  /// 全部有效账单（备份导出用）。
  Future<List<Transaction>> all({int limit = 100000}) => _query(
        where: const <String>[],
        args: const <Object?>[],
        limit: limit,
      );

  Future<Transaction?> byId(int id) async {
    final rows = await _db.query(table,
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: <Object?>[id],
        limit: 1);
    return rows.isEmpty ? null : Transaction.fromMap(rows.first);
  }

  /// 新增账单，返回自增 ID。
  Future<int> insert(Transaction tx) {
    return _db.insert(
      table,
      tx.toMap()..remove('id'),
      conflictAlgorithm: sq.ConflictAlgorithm.replace,
    );
  }

  /// 包含软删除记录：已入账后用户删除，也不能由迟到渠道重新创建。
  Future<Transaction?> byCaptureId(String id) async {
    final rows = await _db.query(table,
        where: 'capture_id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Transaction.fromMap(rows.first);
  }

  /// 原子幂等插入。重复回执/重放不能替换用户已修改的账单。
  Future<({int id, bool inserted})> insertCaptured(Transaction tx) async {
    final capture = tx.captureId;
    if (capture == null || capture.isEmpty) {
      return (id: await insert(tx), inserted: true);
    }
    return _db.transaction((db) async {
      final rows = await db.query(table,
          columns: ['id'],
          where: 'capture_id = ?',
          whereArgs: [capture],
          limit: 1);
      if (rows.isNotEmpty) {
        return (id: rows.first['id'] as int, inserted: false);
      }
      final id = await db.insert(table, tx.toMap()..remove('id'),
          conflictAlgorithm: sq.ConflictAlgorithm.ignore);
      if (id > 0) return (id: id, inserted: true);
      final existing = await db.query(table,
          columns: ['id'],
          where: 'capture_id = ?',
          whereArgs: [capture],
          limit: 1);
      if (existing.isEmpty) throw StateError('自动记账写入未完成');
      return (id: existing.first['id'] as int, inserted: false);
    });
  }

  /// 模型返回时只更新尚未编辑、未删除的同一笔账单。
  Future<bool> applyAiCategory(
      int id, Transaction original, String key, String name) async {
    final capture = original.captureId;
    final captureFilter = capture == null || capture.isEmpty
        ? 'capture_id IS NULL'
        : 'capture_id = ?';
    final changed = await _db.update(
        table,
        {
          'category_icon': key,
          'category_name': name,
          'ai_assisted': 1,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ? AND $captureFilter AND deleted_at IS NULL AND '
            'category_icon = ? AND updated_at = ? AND type = ? AND amount = ? '
            'AND account_book_id = ? AND bill_time = ? AND ai_assisted = 0',
        whereArgs: [
          id,
          if (capture != null && capture.isNotEmpty) capture,
          original.categoryIcon,
          original.updatedAt.millisecondsSinceEpoch,
          original.type,
          original.amount,
          original.accountBookId,
          original.billTime.millisecondsSinceEpoch
        ]);
    return changed == 1;
  }

  /// 批量新增（周期账单生成 / CSV 恢复）：整体在一个事务里，
  /// 要么全部落库，要么一条不落。
  Future<void> insertMany(List<Transaction> list) async {
    if (list.isEmpty) {
      return;
    }
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final item in list) {
        batch.insert(
          table,
          item.toMap()..remove('id'),
          conflictAlgorithm: sq.ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> update(Transaction tx) async {
    final id = tx.id;
    if (id == null) {
      throw ArgumentError('更新账单需要已存在的 id');
    }
    final values = tx.toMap()
      ..remove('id')
      ..['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    await _db.update(table, values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// 软删除（可恢复语义）：只打删除时间戳，事务内完成。
  Future<void> softDelete(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.update(
        table,
        <String, Object?>{'deleted_at': now, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  /// 报销打标：0 不可报销 / 1 可报销 / 2 已报销。
  Future<void> setReimburseStatus(int id, int status) async {
    await _db.update(
      table,
      <String, Object?>{
        'reimburse_status': status,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<Transaction>> _query({
    required List<String> where,
    required List<Object?> args,
    int? limit,
  }) async {
    // 所有查询统一过滤软删除
    final conditions = <String>['deleted_at IS NULL', ...where];
    final rows = await _db.query(
      table,
      where: conditions.join(' AND '),
      whereArgs: args,
      orderBy: 'bill_time DESC, id DESC',
      limit: limit,
    );
    return rows.map(Transaction.fromMap).toList();
  }
}
