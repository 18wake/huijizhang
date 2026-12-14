-- ============================================================================
--  钱迹（本地版）· 核心建表语句 · v1
--  完全离线：本文件由 DatabaseHelper 在 App 首次启动时在本机 SQLite 执行。
--  详细字段说明见 docs/DATA_MODEL.md
-- ============================================================================

-- ---------------------------------------------------------------------------
-- 1. account_books 账本表（多账本管理）
-- ---------------------------------------------------------------------------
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

-- ---------------------------------------------------------------------------
-- 2. periodic_bills 周期 / 分期账单表
-- ---------------------------------------------------------------------------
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
    is_subscription INTEGER NOT NULL DEFAULT 0,
    payment_platform TEXT NOT NULL DEFAULT '',
    reminder_days   INTEGER NOT NULL DEFAULT 1,
    total_periods   INTEGER,
    paid_periods    INTEGER NOT NULL DEFAULT 0,
    status          INTEGER NOT NULL DEFAULT 1,
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE CASCADE
);

-- ---------------------------------------------------------------------------
-- 3. transactions 账单表（核心：金额 / 类型 / 分类图标 / 分类名称 / 备注 /
--    账单时间 / 账本ID / 报销状态 / 是否分期）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS transactions (
    id                INTEGER PRIMARY KEY AUTOINCREMENT,
    amount            REAL    NOT NULL CHECK (amount >= 0),
    type              INTEGER NOT NULL CHECK (type IN (0, 1, 2)),
    category_icon     TEXT    NOT NULL,
    category_name     TEXT    NOT NULL,
    note              TEXT,
    bill_time         INTEGER NOT NULL,
    account_book_id   INTEGER NOT NULL,
    wallet            TEXT    NOT NULL DEFAULT '',
    reimburse_status  INTEGER NOT NULL DEFAULT 0 CHECK (reimburse_status IN (0, 1, 2)),
    is_installment    INTEGER NOT NULL DEFAULT 0,
    periodic_bill_id  INTEGER,
    installment_no    TEXT,
    image_path        TEXT,
    source_platform   TEXT NOT NULL DEFAULT '',
    capture_id        TEXT,
    ai_assisted       INTEGER NOT NULL DEFAULT 0,
    created_at        INTEGER NOT NULL,
    updated_at        INTEGER NOT NULL,
    deleted_at        INTEGER,
    FOREIGN KEY (account_book_id)  REFERENCES account_books (id)   ON DELETE CASCADE,
    FOREIGN KEY (periodic_bill_id) REFERENCES periodic_bills (id)  ON DELETE SET NULL
);

-- ---------------------------------------------------------------------------
-- 4. savings_plans 存钱计划表（本地储蓄目标进度管理）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS savings_plans (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    name            TEXT    NOT NULL,
    target_amount   REAL    NOT NULL CHECK (target_amount > 0),
    saved_amount    REAL    NOT NULL DEFAULT 0 CHECK (saved_amount >= 0),
    icon            TEXT,
    deadline        INTEGER,
    plan_type       TEXT    NOT NULL DEFAULT 'flexible' CHECK (plan_type IN ('fixed','flexible')),
    monthly_amount  REAL,
    note            TEXT,
    image_paths     TEXT,
    start_date      INTEGER NOT NULL,
    status          INTEGER NOT NULL DEFAULT 1,
    account_book_id INTEGER,
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE SET NULL
);

-- ---------------------------------------------------------------------------
-- 7. wallets 钱包表（支付方式 / 资产账户；内置微信钱包、支付宝钱包，可自建）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS wallets (
    id         INTEGER PRIMARY KEY AUTOINCREMENT,
    name       TEXT    NOT NULL UNIQUE,
    kind       TEXT    NOT NULL DEFAULT 'custom' CHECK (kind IN ('wechat','alipay','custom')),
    icon       TEXT    NOT NULL DEFAULT '',
    balance    REAL    NOT NULL DEFAULT 0,
    sort_order INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
);

INSERT OR IGNORE INTO wallets (name, kind, icon, sort_order, created_at)
VALUES ('微信钱包', 'wechat', 'brand-wechat', 0, CAST(strftime('%s','now') AS INTEGER) * 1000);
INSERT OR IGNORE INTO wallets (name, kind, icon, sort_order, created_at)
VALUES ('支付宝钱包', 'alipay', 'brand-alipay', 1, CAST(strftime('%s','now') AS INTEGER) * 1000);

-- ---------------------------------------------------------------------------
-- 8. assets 用户资产表（名称 / 价值 / 购买年月 / 备注 / 图标）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS assets (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    name          TEXT    NOT NULL,
    value         REAL    NOT NULL DEFAULT 0,
    purchase_time TEXT    NOT NULL DEFAULT '',
    note          TEXT    NOT NULL DEFAULT '',
    icon          TEXT    NOT NULL DEFAULT 'gem-stone',
    created_at    INTEGER NOT NULL
);

-- ---------------------------------------------------------------------------
-- 9. budgets 预算表（每账本 × 周期类型一条：月预算 / 年预算）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS budgets (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    account_book_id INTEGER NOT NULL,
    period_type     TEXT    NOT NULL CHECK (period_type IN ('month','year')),
    amount          REAL    NOT NULL CHECK (amount >= 0),
    created_at      INTEGER NOT NULL,
    updated_at      INTEGER NOT NULL,
    deleted_at      INTEGER,
    FOREIGN KEY (account_book_id) REFERENCES account_books (id) ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_budget_book_type ON budgets (account_book_id, period_type);

-- ---------------------------------------------------------------------------
-- 10. category_budgets 分类预算表（细分：挂在某条预算下的每分类额度）
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS category_budgets (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    budget_id   INTEGER NOT NULL,
    category_key TEXT   NOT NULL,
    amount      REAL    NOT NULL CHECK (amount >= 0),
    created_at  INTEGER NOT NULL,
    updated_at  INTEGER NOT NULL,
    deleted_at  INTEGER,
    FOREIGN KEY (budget_id) REFERENCES budgets (id) ON DELETE CASCADE
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_cat_budget_unique ON category_budgets (budget_id, category_key);

-- ---------------------------------------------------------------------------
-- 索引：主页「当月流水倒序分组」与统计查询的性能保障
-- ---------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_txn_book_time  ON transactions (account_book_id, bill_time DESC);
CREATE INDEX IF NOT EXISTS idx_txn_time       ON transactions (bill_time DESC);
CREATE INDEX IF NOT EXISTS idx_txn_type_time  ON transactions (account_book_id, type, bill_time DESC);
CREATE INDEX IF NOT EXISTS idx_txn_reimburse  ON transactions (reimburse_status) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_txn_periodic   ON transactions (periodic_bill_id);
CREATE INDEX IF NOT EXISTS idx_periodic_next  ON periodic_bills (next_run_date) WHERE status = 1;

-- ---------------------------------------------------------------------------
-- 首次启动初始化一条默认账本：日常账本
-- ---------------------------------------------------------------------------
INSERT INTO account_books (name, icon, sort_order, is_default, is_archived, created_at, updated_at)
VALUES ('日常账本', 'wallet', 0, 1, 0,
        CAST(strftime('%s','now') AS INTEGER) * 1000,
        CAST(strftime('%s','now') AS INTEGER) * 1000);

CREATE UNIQUE INDEX IF NOT EXISTS idx_transaction_capture ON transactions(capture_id) WHERE capture_id IS NOT NULL;
