import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as sq;

/// 本地数据库入口（单例）。
///
/// 职责：
/// 1. 打开 / 创建本机 SQLite 文件 `qianji_local.db`（应用私有文档目录）；
/// 2. 首次启动执行 `assets/db/schema.sql` 建表（建表语句唯一数据源）；
/// 3. 版本升级（onUpgrade）与本地事务封装；
/// 4. 「清除本地数据」——在一个事务里物理清空全部业务表。
///
/// 全类不做任何网络访问，数据只在本机。
class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();

  static const String dbName = 'qianji_local.db';
  static const int dbVersion = 11;
  static const String schemaAsset = 'assets/db/schema.sql';

  sq.Database? _database;

  /// 获取已打开的数据库（懒加载，首次访问时建库建表）。
  Future<sq.Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }
    return _database = await _open();
  }

  Future<sq.Database> _open() async {
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, dbName);
    return sq.openDatabase(
      path,
      version: dbVersion,
      onConfigure: (db) async {
        // 开启外键约束，保证账单 / 周期 / 存钱计划的引用完整性
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final script = await rootBundle.loadString(schemaAsset);
        await executeScript(db, script);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // v1 为初始版本。
        // v2：存钱计划支持备注与图片。
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE savings_plans ADD COLUMN note TEXT');
          await db
              .execute('ALTER TABLE savings_plans ADD COLUMN image_paths TEXT');
        }
        // v5：账单图片（无障碍自动记账截图支付完成页）。
        if (oldVersion < 5) {
          await db
              .execute('ALTER TABLE transactions ADD COLUMN image_path TEXT');
        }
        // v6：预算（总预算月/年 + 分类细分预算）。
        if (oldVersion < 6) {
          await db.execute('''
CREATE TABLE IF NOT EXISTS budgets (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    account_book_id INTEGER NOT NULL,
    period_type     TEXT    NOT NULL CHECK (period_type IN ('month','year')),
    amount          REAL    NOT NULL CHECK (amount >= 0),
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE CASCADE
)''');
          await db.execute(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_budget_book_type ON budgets (account_book_id, period_type)');
          await db.execute('''
CREATE TABLE IF NOT EXISTS category_budgets (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    budget_id   INTEGER NOT NULL,
    category_key TEXT   NOT NULL,
    amount      REAL    NOT NULL CHECK (amount >= 0),
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL,
    deleted_at  INTEGER,
    FOREIGN KEY (budget_id) REFERENCES budgets (id) ON DELETE CASCADE
)''');
          await db.execute(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_cat_budget_unique ON category_budgets (budget_id, category_key)');
        }
        if (oldVersion < 7) {
          await db.execute(
            'ALTER TABLE periodic_bills ADD COLUMN is_subscription INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 8) {
          await db.execute(
            "ALTER TABLE periodic_bills ADD COLUMN payment_platform TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            'ALTER TABLE periodic_bills ADD COLUMN reminder_days INTEGER NOT NULL DEFAULT 1',
          );
        }
        if (oldVersion < 9) {
          await db.execute(
            "ALTER TABLE transactions ADD COLUMN source_platform TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 10) {
          await db
              .execute('ALTER TABLE transactions ADD COLUMN capture_id TEXT');
          await db.execute(
              'CREATE UNIQUE INDEX IF NOT EXISTS idx_transaction_capture ON transactions(capture_id) WHERE capture_id IS NOT NULL');
        }
        if (oldVersion < 11) {
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN ai_assisted INTEGER NOT NULL DEFAULT 0');
          await db.execute(
              "UPDATE transactions SET ai_assisted = 1 WHERE note LIKE '% · AI 精析'");
        }
        // v4：钱包余额与自定义图标 + 用户资产表。
        if (oldVersion < 4) {
          await db.execute(
              'ALTER TABLE wallets ADD COLUMN icon TEXT NOT NULL DEFAULT \'\'');
          await db.execute(
              'ALTER TABLE wallets ADD COLUMN balance REAL NOT NULL DEFAULT 0');
          await db.execute(
              "UPDATE wallets SET icon = 'brand-wechat' WHERE kind = 'wechat' AND icon = ''");
          await db.execute(
              "UPDATE wallets SET icon = 'brand-alipay' WHERE kind = 'alipay' AND icon = ''");
          await db.execute('''
CREATE TABLE IF NOT EXISTS assets (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    name          TEXT    NOT NULL,
    value         REAL    NOT NULL DEFAULT 0,
    purchase_time TEXT    NOT NULL DEFAULT '',
    note          TEXT    NOT NULL DEFAULT '',
    icon          TEXT    NOT NULL DEFAULT 'gem-stone',
    created_at    INTEGER NOT NULL
)''');
        }
        // v3：钱包（支付方式 / 资产账户）——transactions.wallet + wallets 表。
        if (oldVersion < 3) {
          await db.execute(
              "ALTER TABLE transactions ADD COLUMN wallet TEXT NOT NULL DEFAULT ''");
          await db.execute('''
CREATE TABLE IF NOT EXISTS wallets (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT    NOT NULL UNIQUE,
    kind       TEXT    NOT NULL DEFAULT 'custom' CHECK (kind IN ('wechat','alipay','custom')),
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
)''');
          final now = DateTime.now().millisecondsSinceEpoch;
          for (final row in const <List<Object?>>[
            <Object?>['微信钱包', 'wechat', 0],
            <Object?>['支付宝钱包', 'alipay', 1],
          ]) {
            await db.insert(
                'wallets',
                <String, Object?>{
                  'name': row[0],
                  'kind': row[1],
                  'sort_order': row[2],
                  'created_at': now,
                },
                conflictAlgorithm: sq.ConflictAlgorithm.ignore);
          }
        }
      },
    );
  }

  /// 执行多语句 SQL 脚本（自动剥离 `--` 行注释后按 `;` 拆分逐条执行）。
  Future<void> executeScript(sq.DatabaseExecutor db, String script) async {
    final cleaned = StringBuffer();
    for (final line in script.split('\n')) {
      final index = line.indexOf('--');
      cleaned.writeln(index >= 0 ? line.substring(0, index) : line);
    }
    for (final raw in cleaned.toString().split(';')) {
      final statement = raw.trim();
      if (statement.isEmpty) {
        continue;
      }
      await db.execute(statement);
    }
  }

  /// 清除全部本地数据（设置·关于 → 清除本地数据）。
  /// 事务内物理删除，不留痕、不可恢复——符合「本地数据清除」语义。
  /// 清空后重建一个默认账本「日常账本」，保证后续记账的外键完整。
  Future<void> clearAllData() async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.delete('transactions');
      await txn.delete('periodic_bills');
      await txn.delete('savings_plans');
      await txn.delete('account_books');
      await txn.insert('account_books', <String, Object?>{
        'name': '日常账本',
        'icon': 'wallet',
        'sort_order': 0,
        'is_default': 1,
        'is_archived': 0,
        'created_at': now,
        'updated_at': now,
      });
    });
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
