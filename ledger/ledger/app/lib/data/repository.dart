import 'package:sqflite/sqflite.dart';
import '../data/models.dart';
import '../domain/balance_engine.dart';

class AppSnapshot {
  final List<Book> books;
  final List<Account> accounts;
  final List<Category> categories;
  final List<Txn> txns;
  final List<Budget> budgets;
  final List<Tag> tags;
  final List<Template> templates;
  final List<PendingItem> pending;

  AppSnapshot({
    required this.books,
    required this.accounts,
    required this.categories,
    required this.txns,
    required this.budgets,
    required this.tags,
    required this.templates,
    required this.pending,
  });
}

/// 所有写操作都经过这里。UI 不直接碰 SQL。
class Repository {
  final Database db;
  Repository(this.db);

  Future<AppSnapshot> load() async {
    final books = (await db.query('books')).map((m) => Book(id: m['id'] as String, name: m['name'] as String, type: m['type'] as String, currency: m['currency'] as String)).toList();
    final accounts = (await db.query('accounts')).map((m) => Account(
          id: m['id'] as String, bookId: m['book_id'] as String, type: m['type'] as String, name: m['name'] as String,
          initialBalanceCents: m['initial_balance_cents'] as int,
          currentBalanceCents: (m['current_balance_cents'] as int?) ?? 0,
          includeInNetWorth: (m['include_in_net_worth'] as int? ?? 1) == 1,
          billingDay: m['billing_day'] as int?, dueDay: m['due_day'] as int?, creditLimitCents: m['credit_limit_cents'] as int?,
        )).toList();
    final categories = (await db.query('categories')).map((m) => Category(
          id: m['id'] as String, bookId: m['book_id'] as String, name: m['name'] as String,
          icon: (m['icon'] as String?) ?? '📦', colorValue: (m['color_value'] as int?) ?? 0xFF9E9E9E,
          direction: m['direction'] as String,
        )).toList();
    final txns = (await db.query('transactions', orderBy: 'occurred_at DESC')).map(Txn.fromMap).toList();
    final budgets = (await db.query('budgets')).map((m) => Budget(
          id: m['id'] as String, bookId: m['book_id'] as String, scope: m['scope'] as String,
          periodKey: m['period_key'] as String, amountCents: m['amount_cents'] as int,
        )).toList();
    final tags = (await db.query('tags')).map((m) => Tag(id: m['id'] as String, bookId: m['book_id'] as String, name: m['name'] as String, colorValue: (m['color_value'] as int?) ?? 0xFF1F6F5C)).toList();
    final templates = (await db.query('templates')).map((m) => Template(
          id: m['id'] as String, bookId: m['book_id'] as String, name: m['name'] as String,
          amountCents: m['amount_cents'] as int?, categoryId: m['category_id'] as String?, accountId: m['account_id'] as String?, note: m['note'] as String?,
        )).toList();
    final pending = (await db.query('pending_items', where: 'status = ?', whereArgs: ['open'])).map((m) => PendingItem(
          id: m['id'] as String, bookId: m['book_id'] as String, type: m['type'] as String,
          payload: const {}, createdAt: DateTime.parse(m['created_at'] as String), status: m['status'] as String,
        )).toList();
    return AppSnapshot(books: books, accounts: accounts, categories: categories, txns: txns, budgets: budgets, tags: tags, templates: templates, pending: pending);
  }

  Future<void> insertTxn(Txn t) async {
    await db.insert('transactions', t.toMap(), conflictAlgorithm: ConflictAlgorithm.abort);
  }

  Future<void> markPosted(String id, int version) async {
    await db.update('transactions', {'status': 'posted', 'version': version + 1}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateTxn(Txn t) async {
    await db.update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
  }

  Future<void> softDelete(String id, DateTime at) async {
    await db.update('transactions', {'deleted_at': at.toUtc().toIso8601String(), 'status': 'posted', 'version': 0}, where: 'id = ?', whereArgs: [id]);
  }

  /// pending 撤销时用硬删：服务端从未知道这笔
  Future<void> hardDelete(String id) async {
    await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> enqueue(Txn t) async {
    await db.insert('sync_queue', {
      'id': 'q_${t.id}', 'entity': 'transactions', 'entity_id': t.id, 'op': 'upsert',
      'base_version': t.version, 'enqueued_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> saveBudget(Budget b) async {
    final exist = await db.query('budgets', where: 'book_id = ? AND scope = ? AND period_key = ?', whereArgs: [b.bookId, b.scope, b.periodKey]);
    if (exist.isEmpty) {
      await db.insert('budgets', {'id': b.id, 'book_id': b.bookId, 'scope': b.scope, 'period_key': b.periodKey, 'amount_cents': b.amountCents});
    } else {
      await db.update('budgets', {'amount_cents': b.amountCents}, where: 'id = ?', whereArgs: [exist.first['id'] as String]);
    }
  }

  /// 余额重算并写回。前端永远不 +=，只读引擎输出。
  Future<void> recomputeBalances(List<Account> accounts, List<Txn> txns) async {
    final balances = BalanceEngine.all(accounts, txns);
    final batch = db.batch();
    balances.forEach((id, cents) {
      batch.update('accounts', {'current_balance_cents': cents}, where: 'id = ?', whereArgs: [id]);
    });
    await batch.commit(noResult: true);
  }

  Future<int> queueCount() async => (await db.query('sync_queue')).length;
}
