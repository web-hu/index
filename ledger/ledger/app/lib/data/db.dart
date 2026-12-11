import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'models.dart';

/// SQLite 建表与迁移。字段与 spec/schema.sql 对齐（M1 子集）。
/// 生产环境应启用 SQLCipher：openDatabase(..., password: ...)。
class AppDb {
  static Future<Database> open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'ledger.db');
    return openDatabase(
      path,
      version: 1,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA journal_mode = WAL');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seed(db);
      },
      onUpgrade: (db, oldV, newV) async {
        // v1 -> v2：附件计数；v2 -> v3：成员与分账。M1 只有 v1。
        if (oldV < 2) await db.execute('ALTER TABLE transactions ADD COLUMN attachment_count INTEGER NOT NULL DEFAULT 0');
      },
    );
  }

  static Future<void> _createSchema(Database db) async {
    final b = db.batch();
    b.execute('''CREATE TABLE books (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'personal',
      currency TEXT NOT NULL DEFAULT 'CNY', owner_id TEXT NOT NULL, created_at TEXT NOT NULL
    )''');
    b.execute('''CREATE TABLE accounts (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id), type TEXT NOT NULL, name TEXT NOT NULL,
      initial_balance_cents INTEGER NOT NULL DEFAULT 0, current_balance_cents INTEGER NOT NULL DEFAULT 0,
      include_in_net_worth INTEGER NOT NULL DEFAULT 1, billing_day INTEGER, due_day INTEGER, credit_limit_cents INTEGER
    )''');
    b.execute('''CREATE TABLE categories (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id), name TEXT NOT NULL,
      icon TEXT, color_value INTEGER, direction TEXT NOT NULL, sort INTEGER NOT NULL DEFAULT 0
    )''');
    b.execute('''CREATE TABLE transactions (
      id TEXT PRIMARY KEY, client_id TEXT NOT NULL UNIQUE, book_id TEXT NOT NULL REFERENCES books(id),
      type TEXT NOT NULL, amount_cents INTEGER NOT NULL, account_id TEXT, to_account_id TEXT,
      category_id TEXT, occurred_at TEXT NOT NULL, note TEXT NOT NULL DEFAULT '',
      tags TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'posted',
      is_refund INTEGER NOT NULL DEFAULT 0, parent_txn_id TEXT, is_auto INTEGER NOT NULL DEFAULT 0,
      reimburse_status TEXT NOT NULL DEFAULT 'none', visibility TEXT NOT NULL DEFAULT 'private',
      created_at TEXT NOT NULL, created_device TEXT, deleted_at TEXT, version INTEGER NOT NULL DEFAULT 1
    )''');
    b.execute('CREATE INDEX idx_txn_book_time ON transactions(book_id, occurred_at DESC)');
    b.execute('CREATE INDEX idx_txn_status ON transactions(status, occurred_at)');
    b.execute('''CREATE TABLE budgets (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL, scope TEXT NOT NULL DEFAULT 'total',
      period_key TEXT NOT NULL, amount_cents INTEGER NOT NULL
    )''');
    b.execute('''CREATE TABLE tags (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL, name TEXT NOT NULL, color_value INTEGER, use_count INTEGER DEFAULT 1
    )''');
    b.execute('''CREATE TABLE templates (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL, name TEXT NOT NULL, amount_cents INTEGER,
      category_id TEXT, account_id TEXT, note TEXT, sort INTEGER DEFAULT 0
    )''');
    b.execute('''CREATE TABLE pending_items (
      id TEXT PRIMARY KEY, book_id TEXT NOT NULL, type TEXT NOT NULL, payload TEXT NOT NULL DEFAULT '{}',
      created_at TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'open'
    )''');
    b.execute('''CREATE TABLE sync_queue (
      id TEXT PRIMARY KEY, entity TEXT NOT NULL, entity_id TEXT NOT NULL, op TEXT NOT NULL,
      base_version INTEGER NOT NULL, enqueued_at TEXT NOT NULL, state TEXT NOT NULL DEFAULT 'queued'
    )''');
    b.execute('''CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)''');
    await b.commit();
  }

  static Future<void> _seed(Database db) async {
    final now = DateTime.now();
    final b = db.batch();
    b.insert('books', {'id': 'b1', 'name': '个人账本', 'type': 'personal', 'currency': 'CNY', 'owner_id': 'device-local', 'created_at': now.toIso8601String()});
    b.insert('accounts', {'id': 'a_alipay', 'book_id': 'b1', 'type': 'alipay', 'name': '支付宝', 'initial_balance_cents': 120000, 'current_balance_cents': 120000, 'include_in_net_worth': 1});
    b.insert('accounts', {'id': 'a_debit', 'book_id': 'b1', 'type': 'debit', 'name': '招商储蓄卡', 'initial_balance_cents': 865000, 'current_balance_cents': 865000, 'include_in_net_worth': 1});
    b.insert('accounts', {'id': 'a_credit', 'book_id': 'b1', 'type': 'credit', 'name': '中信信用卡', 'initial_balance_cents': 0, 'current_balance_cents': 0, 'include_in_net_worth': 1, 'billing_day': 5, 'due_day': 25, 'credit_limit_cents': 5000000});
    b.insert('accounts', {'id': 'a_cash', 'book_id': 'b1', 'type': 'cash', 'name': '现金', 'initial_balance_cents': 20000, 'current_balance_cents': 20000, 'include_in_net_worth': 1});
    b.insert('accounts', {'id': 'a_invest', 'book_id': 'b1', 'type': 'invest', 'name': '指数基金', 'initial_balance_cents': 500000, 'current_balance_cents': 500000, 'include_in_net_worth': 1});

    const cats = [
      ['c_food', '餐饮', '🍜', 0xFFFF6B4A],
      ['c_coffee', '咖啡', '☕', 0xFF3E8E7E],
      ['c_transport', '交通', '🚌', 0xFF7FB6A8],
      ['c_shopping', '购物', '🛍', 0xFFFFB199],
      ['c_home', '居住', '🏠', 0xFFC9C2B6],
      ['c_fun', '娱乐', '🎬', 0xFF4A6FA5],
      ['c_health', '医疗', '💊', 0xFF8FA8D4],
      ['c_study', '学习', '📚', 0xFF1F6F5C],
      ['c_other', '其他', '📦', 0xFF9E9E9E],
      ['c_salary', '工资', '💰', 0xFF4A6FA5],
    ];
    for (final c in cats) {
      b.insert('categories', {
        'id': c[0], 'book_id': 'b1', 'name': c[1], 'icon': c[2],
        'color_value': c[3], 'direction': c[0] == 'c_salary' ? 'income' : 'expense',
      });
    }
    b.insert('templates', {'id': 'tpl_metro', 'book_id': 'b1', 'name': '通勤', 'amount_cents': 600, 'category_id': 'c_transport', 'account_id': 'a_alipay', 'note': '地铁', 'sort': 0});
    b.insert('templates', {'id': 'tpl_lunch', 'book_id': 'b1', 'name': '午饭', 'amount_cents': 4200, 'category_id': 'c_food', 'account_id': 'a_alipay', 'note': '午饭', 'sort': 1});
    b.insert('templates', {'id': 'tpl_coffee', 'book_id': 'b1', 'name': '咖啡', 'amount_cents': 2800, 'category_id': 'c_coffee', 'account_id': 'a_alipay', 'note': '咖啡', 'sort': 2});
    b.insert('budgets', {'id': 'bud_1', 'book_id': 'b1', 'scope': 'total', 'period_key': '${now.year}-${now.month.toString().padLeft(2, '0')}', 'amount_cents': 400000});

    // Demo 种子：仅为首次运行能看到完整界面，发布前删除 _seedDemo()。
    await b.commit();
    await _seedDemo(db, now);
  }

  static Future<void> _seedDemo(Database db, DateTime now) async {
    Future<void> add(int cents, String cat, String acct, String note, DateTime at, {String type = 'expense'}) async {
      await db.insert('transactions', {
        'id': 'demo_${at.millisecondsSinceEpoch}_$cents',
        'client_id': 'demo_c_${at.millisecondsSinceEpoch}_$cents',
        'book_id': 'b1', 'type': type, 'amount_cents': cents, 'account_id': acct,
        'category_id': cat, 'occurred_at': at.toUtc().toIso8601String(), 'note': note,
        'tags': '', 'status': 'posted', 'is_refund': 0, 'is_auto': 0,
        'reimburse_status': 'none', 'visibility': 'private', 'created_at': at.toUtc().toIso8601String(),
      });
    }

    await add(2800, 'c_coffee', 'a_alipay', '瑞幸 生椰拿铁', now.subtract(const Duration(hours: 3)));
    await add(4200, 'c_food', 'a_alipay', '公司楼下 番茄牛腩饭', now.subtract(const Duration(hours: 1)));
    await add(260000, 'c_home', 'a_debit', '房租', now.subtract(const Duration(days: 3)));
    await add(900000, 'c_salary', 'a_debit', '本月工资', now.subtract(const Duration(days: 5)), type: 'income');
  }
}
