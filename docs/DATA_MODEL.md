# 钱迹（本地版）· 核心数据模型

> 存储：SQLite（单文件 `qianji_local.db`，位于应用私有文档目录）。
> 建表语句唯一来源：[assets/db/schema.sql](../assets/db/schema.sql)，
> 由 `DatabaseHelper` 在首次启动时执行；升级策略见文末。
>
> 通用约定：
> - 主键 `INTEGER PRIMARY KEY AUTOINCREMENT`；
> - 时间统一存 **Unix 毫秒**（`INTEGER`），便于区间查询与排序；
> - 布尔存 `INTEGER 0/1`；金额存 `REAL`（由 `type` 决定正负语义）；
> - **软删除**：`deleted_at IS NULL` 表示有效数据，所有查询必须带该条件；
> - 外键 `PRAGMA foreign_keys = ON`（`DatabaseHelper.onConfigure` 中开启）。

---

## 1. ER 总览

```
┌──────────────┐        ┌──────────────────┐         ┌──────────────────┐
│ account_books │ 1    * │    transactions   │ *     1 │  periodic_bills  │
│  （账本表）   │────────│   （账单表）      │─────────│ （周期/分期表）  │
└──────────────┘        └──────────────────┘         └──────────────────┘
                                                               │
                        ┌──────────────────┐                   │ 期数/金额校验
                        │  savings_plans   │◄──────────────────┘
                        │ （存钱计划表）   │
                        └──────────────────┘
```

- `transactions.account_book_id → account_books.id`（`ON DELETE CASCADE`）
- `transactions.periodic_bill_id → periodic_bills.id`（`ON DELETE SET NULL`）
- `savings_plans.account_book_id → account_books.id`

## 2. Transaction（账单表 `transactions`）

| 字段 | 类型 | 约束 | 含义 |
| --- | --- | --- | --- |
| `id` | INTEGER | PK AUTOINCREMENT | 账单 ID |
| `amount` | REAL | NOT NULL, CHECK(>= 0) | 金额（存正数，方向由 `type` 决定） |
| `type` | INTEGER | NOT NULL, CHECK(0/1/2) | 0 支出 / 1 收入 / 2 转账 |
| `category_icon` | TEXT | NOT NULL | 分类图标 key（如 `restaurant`，见 `AppCategories`） |
| `category_name` | TEXT | NOT NULL | 分类名称（如 `餐饮`） |
| `note` | TEXT | | 备注 |
| `bill_time` | INTEGER | NOT NULL | **账单时间**：倒序排序与按日分组的唯一依据 |
| `account_book_id` | INTEGER | NOT NULL, FK | 所属账本 |
| `reimburse_status` | INTEGER | NOT NULL DEFAULT 0 | 报销状态：0 不可报销 / 1 可报销 / 2 已报销 |
| `is_installment` | INTEGER | NOT NULL DEFAULT 0 | 是否分期 |
| `periodic_bill_id` | INTEGER | FK, 可空 | 来源周期账单（由周期生成时回填） |
| `installment_no` | TEXT | | 分期期次，如 `3/6` |
| `created_at` / `updated_at` | INTEGER | NOT NULL | 创建 / 更新时间 |
| `deleted_at` | INTEGER | 可空 | 软删除时间 |

> 为什么金额不带符号？报表口径更稳：`SUM(amount) WHERE type=0` 即总支出，不受录入口径影响。

### 核心建表代码

```sql
CREATE TABLE IF NOT EXISTS transactions (
    id                INTEGER PRIMARY KEY AUTOINCREMENT,
    amount            REAL    NOT NULL CHECK (amount >= 0),
    type              INTEGER NOT NULL CHECK (type IN (0, 1, 2)),
    category_icon     TEXT    NOT NULL,
    category_name     TEXT    NOT NULL,
    note              TEXT,
    bill_time         INTEGER NOT NULL,
    account_book_id   INTEGER NOT NULL,
    reimburse_status  INTEGER NOT NULL DEFAULT 0 CHECK (reimburse_status IN (0, 1, 2)),
    is_installment    INTEGER NOT NULL DEFAULT 0,
    periodic_bill_id  INTEGER,
    installment_no    TEXT,
    created_at        INTEGER NOT NULL,
    updated_at        INTEGER NOT NULL,
    deleted_at        INTEGER,
    FOREIGN KEY (account_book_id)  REFERENCES account_books (id)   ON DELETE CASCADE,
    FOREIGN KEY (periodic_bill_id) REFERENCES periodic_bills (id)  ON DELETE SET NULL
);
```

### 索引（主页月度查询的性能保障）

```sql
-- 倒序分组：WHERE bill_time >= ? AND bill_time < ? ORDER BY bill_time DESC
CREATE INDEX IF NOT EXISTS idx_txn_book_time   ON transactions (account_book_id, bill_time DESC);
CREATE INDEX IF NOT EXISTS idx_txn_time        ON transactions (bill_time DESC);
-- 月度收支统计 / 筛选
CREATE INDEX IF NOT EXISTS idx_txn_type_time   ON transactions (account_book_id, type, bill_time DESC);
-- 报销管理列表
CREATE INDEX IF NOT EXISTS idx_txn_reimburse   ON transactions (reimburse_status) WHERE deleted_at IS NULL;
-- 周期账单回查
CREATE INDEX IF NOT EXISTS idx_txn_periodic    ON transactions (periodic_bill_id);
```

## 3. AccountBook（账本表 `account_books`）

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `id` | INTEGER PK | 账本 ID |
| `name` | TEXT NOT NULL | 账本名（默认 `日常账本`） |
| `icon` | TEXT | 账本图标 key |
| `sort_order` | INTEGER DEFAULT 0 | 排序 |
| `is_default` | INTEGER DEFAULT 0 | 是否默认账本 |
| `is_archived` | INTEGER DEFAULT 0 | 是否归档 |
| `created_at` / `updated_at` / `deleted_at` | INTEGER | 审计字段 |

```sql
CREATE TABLE IF NOT EXISTS account_books (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT    NOT NULL,
    icon        TEXT,
    sort_order  INTEGER NOT NULL DEFAULT 0,
    is_default  INTEGER NOT NULL DEFAULT 0,
    is_archived INTEGER NOT NULL DEFAULT 0,
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL,
    deleted_at  INTEGER
);
```

## 4. PeriodicBill（周期 / 分期账单表 `periodic_bills`）

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `id` | INTEGER PK | 计划 ID |
| `name` | TEXT | 名称（如 `房租`、`iPhone 分期`） |
| `amount` / `type` / `category_icon` / `category_name` / `note` | | 生成账单时的模板字段 |
| `account_book_id` | INTEGER FK | 目标账本 |
| `frequency` | TEXT CHECK(daily/weekly/monthly/yearly) | 周期频率 |
| `interval_count` | INTEGER DEFAULT 1 | 间隔数（如每 2 月一次） |
| `anchor_day` | INTEGER | 锚点：月周期=几号(1-31)，周周期=周几(1-7) |
| `start_date` / `end_date` | INTEGER | 生效区间（`end_date` 可空=永久） |
| `next_run_date` | INTEGER | **下次生成日期**（生成器扫描依据） |
| `auto_post` | INTEGER DEFAULT 1 | 到期自动生成账单 / 仅提醒 |
| `is_installment` | INTEGER DEFAULT 0 | 是否分期 |
| `total_periods` / `paid_periods` | INTEGER | 分期总期数 / 已还期数 |
| `status` | INTEGER DEFAULT 1 | 1 进行中 0 已结束 |

```sql
CREATE TABLE IF NOT EXISTS periodic_bills (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    name            TEXT    NOT NULL,
    amount          REAL    NOT NULL CHECK (amount > 0),
    type            INTEGER NOT NULL DEFAULT 0 CHECK (type IN (0, 1, 2)),
    category_icon   TEXT    NOT NULL,
    category_name   TEXT    NOT NULL,
    note            TEXT,
    account_book_id INTEGER NOT NULL,
    frequency       TEXT    NOT NULL CHECK (frequency IN ('daily','weekly','monthly','yearly')),
    interval_count  INTEGER NOT NULL DEFAULT 1 CHECK (interval_count >= 1),
    anchor_day      INTEGER,
    start_date      INTEGER NOT NULL,
    end_date        INTEGER,
    next_run_date   INTEGER NOT NULL,
    auto_post       INTEGER NOT NULL DEFAULT 1,
    is_installment  INTEGER NOT NULL DEFAULT 0,
    total_periods   INTEGER,
    paid_periods    INTEGER NOT NULL DEFAULT 0,
    status          INTEGER NOT NULL DEFAULT 1,
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE CASCADE
);
```

## 5. SavingsPlan（存钱计划表 `savings_plans`）

| 字段 | 类型 | 含义 |
| --- | --- | --- |
| `id` | INTEGER PK | 计划 ID |
| `name` | TEXT | 目标名（如 `买相机`、`旅行基金`） |
| `target_amount` | REAL | 目标金额（> 0） |
| `saved_amount` | REAL DEFAULT 0 | 已存金额 |
| `icon` | TEXT | 封面图标 key |
| `deadline` | INTEGER | 截止日期（可空） |
| `plan_type` | TEXT CHECK(fixed/flexible) | 固定月存 / 灵活存 |
| `monthly_amount` | REAL | 固定月存金额 |
| `start_date` | INTEGER | 开始日期 |
| `status` | INTEGER DEFAULT 1 | 1 进行中 2 已达成 0 已终止 |

```sql
CREATE TABLE IF NOT EXISTS savings_plans (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    name            TEXT    NOT NULL,
    target_amount   REAL    NOT NULL CHECK (target_amount > 0),
    saved_amount    REAL    NOT NULL DEFAULT 0 CHECK (saved_amount >= 0),
    icon            TEXT,
    deadline        INTEGER,
    plan_type       TEXT    NOT NULL DEFAULT 'flexible' CHECK (plan_type IN ('fixed','flexible')),
    monthly_amount  REAL,
    start_date      INTEGER NOT NULL,
    status          INTEGER NOT NULL DEFAULT 1,
    account_book_id INTEGER,
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE SET NULL
);
```

## 6. Dart 模型 ↔ 表映射

| Dart 类 | 表 | 关键转换 |
| --- | --- | --- |
| `Transaction` | `transactions` | `bill_time` ↔ `DateTime`（毫秒），`is_installment` ↔ `bool` |
| `AccountBook` | `account_books` | 同上 |
| `PeriodicBill` | `periodic_bills` | `start_date/next_run_date` ↔ `DateTime` |
| `SavingsPlan` | `savings_plans` | `savedAmount / targetAmount` 计算进度 `progress` |

每个模型都提供 `fromMap / toMap / copyWith`，`toMap()` 直接可作为 `sqflite` 的 `insert/update` 入参。

## 7. 本地事务处理示例（代码）

**① 批量生成周期账单（要么全部落库、要么一条不落）**

```dart
Future<void> insertMany(List<Transaction> list) async {
  if (list.isEmpty) return;
  await _db.transaction((txn) async {
    final batch = txn.batch();
    for (final item in list) {
      batch.insert('transactions', item.toMap(),
          conflictAlgorithm: sq.ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  });
}
```

**② 软删除（未来与存钱计划 / 报销联动时，同事务内一起改）**

```dart
Future<void> softDelete(int id) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  await _db.transaction((txn) async {
    await txn.update('transactions',
        {'deleted_at': now, 'updated_at': now},
        where: 'id = ?', whereArgs: [id]);
  });
}
```

**③ 清除本地数据（事务 + 物理删除）**

```dart
Future<void> clearAllData() async {
  await _database.transaction((txn) async {
    await txn.delete('transactions');
    await txn.delete('periodic_bills');
    await txn.delete('savings_plans');
    await txn.delete('account_books');
  });
}
```

## 8. 典型查询

**主页：某月账单（倒序，走 `idx_txn_book_time`）**

```sql
SELECT * FROM transactions
 WHERE bill_time >= 1759257600000   -- 2025-10-01 00:00 毫秒
   AND bill_time <  1761936000000   -- 2025-11-01 00:00 毫秒（半开区间，不漏 10-31 23:59:59）
   AND account_book_id = 1
   AND deleted_at IS NULL
 ORDER BY bill_time DESC, id DESC;
```

**月度汇总**

```sql
SELECT type, SUM(amount) AS total, COUNT(*) AS cnt
  FROM transactions
 WHERE bill_time >= ? AND bill_time < ? AND deleted_at IS NULL
 GROUP BY type;
```

**分类支出排行**

```sql
SELECT category_icon, category_name, SUM(amount) AS total
  FROM transactions
 WHERE bill_time >= ? AND bill_time < ? AND type = 0 AND deleted_at IS NULL
 GROUP BY category_icon
 ORDER BY total DESC
 LIMIT 5;
```

**搜索（关键词 + 时间段 + 类型）**

```sql
SELECT * FROM transactions
 WHERE deleted_at IS NULL
   AND (note LIKE '%房租%' OR category_name LIKE '%房租%')
   AND bill_time >= ? AND bill_time < ?
 ORDER BY bill_time DESC LIMIT 200;
```

## 9. 备份与恢复（本地 CSV）

导出列：`ID,金额,类型,分类图标,分类,备注,时间(yyyy-MM-dd HH:mm),账本ID,报销状态,是否分期,期次`。
文件命名 `qianji_YYYYMMDD.csv`，写入应用文档目录。恢复时按列解析 → `insertMany` 批量写回（同一事务）。
Excel（xlsx）导出为三期计划（追加 `xlsx` 生成库即可，不影响表结构）。

## 10. 版本升级策略

`DatabaseHelper` 使用 `version: 1` + `onUpgrade`：

- v1 → v2：在 `onUpgrade` 内按版本号顺序执行 `ALTER TABLE ... ADD COLUMN`（SQLite 只支持加列/加索引）；
- 需要改列类型 / 删列时：建新表 → `INSERT INTO new SELECT ... FROM old` → 改名，全程放在一个事务里；
- **`schema.sql` 只描述 v1 全量结构**，增量升级 SQL 写在 `database_helper.dart` 的 `_migrations` 中，两者互为补充，保证新装与老用户升级结果一致。
