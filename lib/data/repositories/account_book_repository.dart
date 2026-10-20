import 'package:sqflite/sqflite.dart' as sq;

import '../models/account_book.dart';

/// 账本仓储（多账本管理）。
class AccountBookRepository {
  AccountBookRepository(this._db);

  final sq.Database _db;
  static const String table = 'account_books';

  Future<List<AccountBook>> all() async {
    final rows = await _db.query(
      table,
      where: 'deleted_at IS NULL',
      // 排序恒定（sort_order → id）：切换账本只挪「使用中」徽标，列表顺序不变。
      orderBy: 'sort_order ASC, id ASC',
    );
    return rows.map(AccountBook.fromMap).toList();
  }

  /// 当前账本：优先取默认账本，否则取排序最前的一个。
  Future<AccountBook?> current() async {
    final rows = await _db.query(
      table,
      where: 'deleted_at IS NULL AND is_default = 1',
      orderBy: 'id ASC',
      limit: 1,
    );
    if (rows.isNotEmpty) {
      return AccountBook.fromMap(rows.first);
    }
    final books = await all();
    return books.isEmpty ? null : books.first;
  }

  Future<int> insert(AccountBook book) {
    return _db.insert(table, book.toMap()..remove('id'));
  }

  Future<void> rename(int id, String name) async {
    await _db.update(
      table,
      <String, Object?>{
        'name': name,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// 切换默认账本：事务内「先清后置」，避免出现两个默认账本。
  Future<void> setDefault(int id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.update(table, <String, Object?>{'is_default': 0});
      await txn.update(
        table,
        <String, Object?>{'is_default': 1, 'updated_at': now},
        where: 'id = ?',
        whereArgs: <Object?>[id],
      );
    });
  }

  Future<void> archive(int id, bool archived) async {
    await _db.update(
      table,
      <String, Object?>{
        'is_archived': archived ? 1 : 0,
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
