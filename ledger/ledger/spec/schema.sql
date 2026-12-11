-- Ledger · SQLite schema v1 (M1)
-- 约定：
--   1) 所有金额用 INTEGER，单位「分」，避免浮点误差。字段名后缀 _cents。
--   2) 所有业务表带 sync 列：version INTEGER / updated_at TEXT(ISO8601 UTC) / device_id TEXT / deleted_at TEXT NULL。
--   3) 账户 current_balance 是派生列，只允许 BalanceEngine 写入；任何 UI / repository 不得直接赋值。
--   4) occurred_at 存本地时间的 UTC 瞬时值，另存 occurred_tz_offset_min，便于「按用户当地日切」聚合。
--   5) pending 交易在 status='pending'，只存在于本地，永不进同步队列；10s 窗口结束或冷启动补提交后转 'posted'。

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

-- ---------- 0. 元信息 ----------
CREATE TABLE IF NOT EXISTS meta (
  key         TEXT PRIMARY KEY,
  value       TEXT NOT NULL,
  updated_at  TEXT NOT NULL
);
-- 预置：schema_version=1, device_id=<uuid>, active_book_id=<uuid>, theme_mode=system

-- ---------- 1. 账本 ----------
CREATE TABLE IF NOT EXISTS books (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  type        TEXT NOT NULL DEFAULT 'personal',      -- personal/family/travel/project
  currency    TEXT NOT NULL DEFAULT 'CNY',
  owner_id    TEXT NOT NULL,                          -- 匿名设备ID 或 账号ID
  created_at  TEXT NOT NULL,
  sort        INTEGER NOT NULL DEFAULT 0,
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);

-- ---------- 2. 账户 ----------
CREATE TABLE IF NOT EXISTS accounts (
  id                 TEXT PRIMARY KEY,
  book_id            TEXT NOT NULL REFERENCES books(id),
  type               TEXT NOT NULL,                   -- cash/debit/credit/alipay/wechat/huabei/invest/loan
  name               TEXT NOT NULL,
  initial_balance_cents INTEGER NOT NULL DEFAULT 0,
  current_balance_cents INTEGER NOT NULL DEFAULT 0,   -- 派生，只读
  currency           TEXT NOT NULL DEFAULT 'CNY',
  include_in_net_worth INTEGER NOT NULL DEFAULT 1,    -- 0/1
  billing_day        INTEGER,                         -- 信用卡账单日 1-28
  due_day            INTEGER,                         -- 信用卡还款日 1-28
  credit_limit_cents INTEGER,
  sort               INTEGER NOT NULL DEFAULT 0,
  archived_at        TEXT,
  version            INTEGER NOT NULL DEFAULT 1,
  updated_at         TEXT NOT NULL,
  device_id          TEXT,
  deleted_at         TEXT
);
CREATE INDEX IF NOT EXISTS idx_accounts_book ON accounts(book_id, deleted_at);

-- ---------- 3. 分类 ----------
CREATE TABLE IF NOT EXISTS categories (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  parent_id   TEXT REFERENCES categories(id),
  name        TEXT NOT NULL,
  icon        TEXT,                                   -- icon key，与功能图标共用一套
  color       TEXT,
  direction   TEXT NOT NULL,                          -- income/expense
  sort        INTEGER NOT NULL DEFAULT 0,
  is_system   INTEGER NOT NULL DEFAULT 1,
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);
CREATE INDEX IF NOT EXISTS idx_categories_book_dir ON categories(book_id, direction, deleted_at);

-- ---------- 4. 交易（最小同步单元） ----------
CREATE TABLE IF NOT EXISTS transactions (
  id                 TEXT PRIMARY KEY,
  client_id          TEXT NOT NULL UNIQUE,            -- 幂等键，客户端生成 uuid
  book_id            TEXT NOT NULL REFERENCES books(id),
  type               TEXT NOT NULL,                   -- expense/income/transfer
  amount_cents       INTEGER NOT NULL,                -- 恒为正数；方向由 type + 冲正标记决定
  account_id         TEXT REFERENCES accounts(id),    -- 支出/收入账户；转账为转出账户
  to_account_id      TEXT REFERENCES accounts(id),    -- 仅 transfer
  category_id        TEXT REFERENCES categories(id),
  occurred_at        TEXT NOT NULL,                   -- UTC ISO8601
  occurred_tz_offset_min INTEGER NOT NULL DEFAULT 480,
  note               TEXT NOT NULL DEFAULT '',
  tags               TEXT NOT NULL DEFAULT '[]',      -- JSON array of tag id
  images             TEXT NOT NULL DEFAULT '[]',      -- JSON array of local refs
  location           TEXT,
  custom_fields      TEXT NOT NULL DEFAULT '{}',      -- JSON
  parent_txn_id      TEXT REFERENCES transactions(id),-- 退款→原单；分期→母单
  is_refund          INTEGER NOT NULL DEFAULT 0,      -- 1 = 退款冲正（负向支出，不产生收入）
  reimburse_status   TEXT NOT NULL DEFAULT 'none',    -- none/pending/done
  visibility         TEXT NOT NULL DEFAULT 'private', -- private/shared
  is_auto            INTEGER NOT NULL DEFAULT 0,
  recurring_rule_id  TEXT,
  status             TEXT NOT NULL DEFAULT 'posted',  -- pending/posted  (撤销窗口内=pending)
  created_device     TEXT,
  version       INTEGER NOT NULL DEFAULT 1,
  updated_at    TEXT NOT NULL,
  device_id     TEXT,
  deleted_at    TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_txn_client ON transactions(client_id);
CREATE INDEX IF NOT EXISTS idx_txn_book_time ON transactions(book_id, occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_txn_account ON transactions(book_id, account_id);
CREATE INDEX IF NOT EXISTS idx_txn_cat ON transactions(book_id, category_id);
CREATE INDEX IF NOT EXISTS idx_txn_parent ON transactions(parent_txn_id);
CREATE INDEX IF NOT EXISTS idx_txn_status ON transactions(status, occurred_at);

-- ---------- 5. 标签 ----------
CREATE TABLE IF NOT EXISTS tags (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  name        TEXT NOT NULL,
  color       TEXT,
  use_count   INTEGER NOT NULL DEFAULT 0,
  merged_into TEXT REFERENCES tags(id),               -- 合并后指向新标签
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_tags_book_name ON tags(book_id, name);

-- ---------- 6. 模板 ----------
CREATE TABLE IF NOT EXISTS templates (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  name        TEXT NOT NULL,
  amount_cents INTEGER,                               -- NULL = 模板不带金额（需补金额）
  category_id TEXT,
  account_id  TEXT,
  note        TEXT,
  type        TEXT NOT NULL DEFAULT 'expense',
  sort        INTEGER NOT NULL DEFAULT 0,
  use_count   INTEGER NOT NULL DEFAULT 0,
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);

-- ---------- 7. 周期规则 ----------
CREATE TABLE IF NOT EXISTS recurring_rules (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  name        TEXT NOT NULL,
  amount_cents INTEGER,
  is_variable INTEGER NOT NULL DEFAULT 0,
  category_id TEXT,
  account_id  TEXT,
  type        TEXT NOT NULL DEFAULT 'expense',
  cycle       TEXT NOT NULL,                          -- monthly/weekly/biweekly/yearly
  advance_days INTEGER NOT NULL DEFAULT 3,
  auto_post   INTEGER NOT NULL DEFAULT 0,             -- 默认关，逐条显式开启
  next_run_at TEXT NOT NULL,
  status      TEXT NOT NULL DEFAULT 'active',         -- active/paused/ended
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);
CREATE INDEX IF NOT EXISTS idx_recurring_next ON recurring_rules(status, next_run_at);

-- ---------- 8. 预算 ----------
CREATE TABLE IF NOT EXISTS budgets (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  scope       TEXT NOT NULL DEFAULT 'total',          -- total/category
  category_id TEXT,
  period      TEXT NOT NULL DEFAULT 'month',          -- month/week/custom
  period_key  TEXT NOT NULL,                          -- '2026-12'
  amount_cents INTEGER NOT NULL,
  carry_over  INTEGER NOT NULL DEFAULT 0,
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_budget_key ON budgets(book_id, scope, IFNULL(category_id,''), period_key);

-- ---------- 9. 待处理条目 ----------
CREATE TABLE IF NOT EXISTS pending_items (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL REFERENCES books(id),
  type        TEXT NOT NULL,                          -- recurring_due/overdue_card/conflict/draft
  ref_id      TEXT,                                   -- 关联 rule / account / txn / draft
  payload     TEXT NOT NULL DEFAULT '{}',
  created_at  TEXT NOT NULL,
  resolved_at TEXT,
  status      TEXT NOT NULL DEFAULT 'open',           -- open/resolved/dismissed(仅系统自动)
  version     INTEGER NOT NULL DEFAULT 1,
  updated_at  TEXT NOT NULL,
  device_id   TEXT,
  deleted_at  TEXT
);
CREATE INDEX IF NOT EXISTS idx_pending_open ON pending_items(book_id, status, type);

-- ---------- 10. 撤销历史（最近 20 个操作单元） ----------
CREATE TABLE IF NOT EXISTS undo_units (
  id          TEXT PRIMARY KEY,
  book_id     TEXT NOT NULL,
  kind        TEXT NOT NULL,                          -- create/update/delete/batch/refund/recurring_post
  label       TEXT NOT NULL,                          -- 「1 笔支出 · 咖啡 28.00」
  payload     TEXT NOT NULL,                          -- JSON 足够还原的 inverse patch
  affected_txn_ids TEXT NOT NULL DEFAULT '[]',
  created_at  TEXT NOT NULL,
  expires_at  TEXT,                                   -- 窗口型（10s）有值；历史型为空
  consumed_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_undo_time ON undo_units(created_at DESC);

-- ---------- 11. 同步队列（增量） ----------
CREATE TABLE IF NOT EXISTS sync_queue (
  id          TEXT PRIMARY KEY,
  entity      TEXT NOT NULL,                          -- transactions/accounts/tags/books/budgets
  entity_id   TEXT NOT NULL,
  op          TEXT NOT NULL,                          -- upsert/delete
  payload     TEXT NOT NULL,
  base_version INTEGER NOT NULL,
  enqueued_at TEXT NOT NULL,
  attempt     INTEGER NOT NULL DEFAULT 0,
  last_error  TEXT,
  state       TEXT NOT NULL DEFAULT 'queued'          -- queued/inflight/failed/conflict
);
CREATE INDEX IF NOT EXISTS idx_sync_state ON sync_queue(state, enqueued_at);

-- ---------- 12. 冲突（可见、可选、不静默） ----------
CREATE TABLE IF NOT EXISTS conflicts (
  id           TEXT PRIMARY KEY,
  entity       TEXT NOT NULL,
  entity_id    TEXT NOT NULL,
  local_payload  TEXT NOT NULL,
  remote_payload TEXT NOT NULL,
  local_version  INTEGER NOT NULL,
  remote_version INTEGER NOT NULL,
  local_device   TEXT,
  remote_device  TEXT,
  detected_at    TEXT NOT NULL,
  resolved_at    TEXT,
  resolution     TEXT,                                -- local/remote/merged
  status         TEXT NOT NULL DEFAULT 'open'
);

-- ---------- 13. 设备与配对 ----------
CREATE TABLE IF NOT EXISTS devices (
  id            TEXT PRIMARY KEY,
  name          TEXT NOT NULL,
  platform      TEXT NOT NULL,
  last_active_at TEXT NOT NULL,
  token_scope   TEXT NOT NULL DEFAULT 'read',         -- read/write
  revoked_at    TEXT,
  version       INTEGER NOT NULL DEFAULT 1,
  updated_at    TEXT NOT NULL,
  device_id     TEXT,
  deleted_at    TEXT
);

CREATE TABLE IF NOT EXISTS pairing_codes (
  code          TEXT PRIMARY KEY,                     -- 6 位，一次性
  created_at    TEXT NOT NULL,
  expires_at    TEXT NOT NULL,                        -- +10min
  redeemed_at   TEXT,
  issued_token  TEXT,
  revoked_at    TEXT
);

CREATE TABLE IF NOT EXISTS web_sessions (
  token         TEXT PRIMARY KEY,
  device_id     TEXT NOT NULL,
  scope         TEXT NOT NULL DEFAULT 'read',
  created_at    TEXT NOT NULL,
  last_seen_at  TEXT,
  revoked_at    TEXT
);

-- ---------- 14. 快照 ----------
CREATE TABLE IF NOT EXISTS snapshots (
  id            TEXT PRIMARY KEY,
  book_id       TEXT NOT NULL,
  kind          TEXT NOT NULL DEFAULT 'local',         -- local/cloud
  created_at    TEXT NOT NULL,
  payload_ref   TEXT NOT NULL,                        -- 文件路径或对象存储 key
  size_bytes    INTEGER,
  expires_at    TEXT,                                 -- +30d
  checksum      TEXT
);

-- ---------- 15. 流水详情页 / 报表用的派生视图 ----------
-- 单笔「有效影响」：posted 且未软删；退款为负向
CREATE VIEW IF NOT EXISTS v_txn_effective AS
SELECT t.*,
       CASE WHEN t.type='expense' AND t.is_refund=1 THEN -t.amount_cents
            WHEN t.type='expense' THEN t.amount_cents
            ELSE 0 END AS expense_delta_cents,
       CASE WHEN t.type='income' AND t.is_refund=0 THEN t.amount_cents ELSE 0 END AS income_delta_cents
FROM transactions t
WHERE t.deleted_at IS NULL AND t.status='posted';

-- ---------- 迁移登记 ----------
-- v1 -> v2（M2 预留）：transactions 增 attachment_count；accounts 增 statement_day 语义修正
-- v2 -> v3（M3 预留）：books 增 member_ids JSON；transactions 增 shared_amount_cents
CREATE TABLE IF NOT EXISTS migrations (
  version     INTEGER PRIMARY KEY,
  applied_at  TEXT NOT NULL,
  note        TEXT
);
INSERT OR IGNORE INTO migrations(version, applied_at, note) VALUES (1, '2026-12-10T00:00:00Z', 'initial M1 baseline');
