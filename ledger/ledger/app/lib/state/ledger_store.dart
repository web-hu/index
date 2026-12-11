import 'dart:async';
import '../core/ext.dart';
import 'dart:math';
import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/summary.dart';

class PendingUndo {
  final String txnId;
  String label;
  DateTime startedAt;
  final bool canRecat;
  PendingUndo({required this.txnId, required this.label, required this.startedAt, required this.canRecat});

  int get remainingMs => 10000 - DateTime.now().difference(startedAt).inMilliseconds;
}

class LedgerStore extends ChangeNotifier {
  final Repository repo;
  LedgerStore(this.repo);

  List<Book> books = [];
  List<Account> accounts = [];
  List<Category> categories = [];
  List<Txn> txns = [];
  List<Budget> budgets = [];
  List<Tag> tags = [];
  List<Template> templates = [];
  List<PendingItem> pendingItems = [];

  String activeBookId = 'b1';
  ThemeMode themeMode = ThemeMode.system;
  PendingUndo? pendingUndo;
  int queueCount = 0;
  bool loading = true;
  String? error;

  Timer? _windowTimer;
  final _rnd = Random();

  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}${_rnd.nextInt(999)}';

  Book get activeBook => books.firstWhere((b) => b.id == activeBookId, orElse: () => books.first);

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      final snap = await repo.load();
      books = snap.books;
      accounts = snap.accounts;
      categories = snap.categories;
      txns = snap.txns;
      budgets = snap.budgets;
      tags = snap.tags;
      templates = snap.templates;
      pendingItems = snap.pending;
      if (books.isNotEmpty && !books.any((b) => b.id == activeBookId)) activeBookId = books.first.id;

      // 冷启动：pending 绝不跨会话存活
      final now = DateTime.now();
      for (final t in txns.where((t) => t.status == 'pending').toList()) {
        if (now.difference(t.createdAt).inMilliseconds > 10000) {
          await repo.markPosted(t.id, t.version);
          await repo.enqueue(t);
          final i = txns.indexOf(t);
          txns[i] = t.copyWith(status: 'posted', version: t.version + 1);
          queueCount++;
        }
      }
      await repo.recomputeBalances(accounts, txns);
      queueCount = await repo.queueCount();
      error = null;
    } catch (e) {
      error = '本地账本读取失败';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Summary get summary => Summary.of(
        bookId: activeBookId,
        now: DateTime.now(),
        txns: txns,
        accounts: accounts,
        budgets: budgets,
        bookCount: books.length,
        bookName: books.isEmpty ? '账本' : activeBook.name,
      );

  Allowance get allowance => Allowance.of(
        bookId: activeBookId,
        now: DateTime.now(),
        txns: txns,
        accounts: accounts,
        budgets: budgets,
        bookCount: books.length,
        bookName: books.isEmpty ? '账本' : activeBook.name,
      );

  List<Txn> get liveTxns => txns.where((t) => t.bookId == activeBookId && t.isLive).toList();

  List<Txn> recent(int n) => liveTxns.take(n).toList();

  Category? categoryOf(String? id) => categories.where((c) => c.id == id).firstOrNullX;
  Account? accountOf(String? id) => accounts.where((a) => a.id == id).firstOrNullX;

  /// 保存一笔：立刻计入（pending），10 秒窗口可撤销
  Future<void> addTransaction({
    required int amountCents,
    required String categoryId,
    required String accountId,
    String type = 'expense',
    String note = '',
    String? toAccountId,
  }) async {
    final now = DateTime.now();
    final t = Txn(
      id: _id('t_'),
      clientId: _id('c_'),
      bookId: activeBookId,
      type: type,
      amountCents: amountCents,
      accountId: accountId,
      toAccountId: toAccountId,
      categoryId: type == 'transfer' ? null : categoryId,
      occurredAt: now,
      note: note,
      status: 'pending',
    );
    await repo.insertTxn(t);
    txns.insert(0, t);
    await repo.recomputeBalances(accounts, txns);
    pendingUndo = PendingUndo(
      txnId: t.id,
      label: '已记 ${categoryOf(categoryId)?.name ?? ''} ${Money.format(amountCents, symbol: true)}',
      startedAt: now,
      canRecat: type != 'transfer',
    );
    notifyListeners();
    _startWindow();
  }

  void _startWindow() {
    _windowTimer?.cancel();
    _windowTimer = Timer(const Duration(seconds: 10), commitPending);
  }

  Future<void> commitPending() async {
    final u = pendingUndo;
    if (u == null) return;
    final i = txns.indexWhere((t) => t.id == u.txnId);
    if (i >= 0 && txns[i].status == 'pending') {
      final t = txns[i];
      await repo.markPosted(t.id, t.version);
      await repo.enqueue(t);
      txns[i] = t.copyWith(status: 'posted', version: t.version + 1);
      queueCount = await repo.queueCount();
    }
    pendingUndo = null;
    _windowTimer?.cancel();
    notifyListeners();
  }

  /// 窗口内撤销 = 本地删除，服务端从未知道这笔
  Future<void> undoPending() async {
    final u = pendingUndo;
    if (u == null) return;
    await repo.hardDelete(u.txnId);
    txns.removeWhere((t) => t.id == u.txnId);
    await repo.recomputeBalances(accounts, txns);
    pendingUndo = null;
    _windowTimer?.cancel();
    notifyListeners();
  }

  /// 就地改分类，重置窗口（改分类也是一次决定）
  Future<void> recategorizePending(String categoryId) async {
    final u = pendingUndo;
    if (u == null) return;
    final i = txns.indexWhere((t) => t.id == u.txnId);
    if (i < 0) return;
    final t = txns[i];
    final updated = t.copyWith(categoryId: categoryId, version: t.version + 1);
    await repo.updateTxn(updated);
    txns[i] = updated;
    pendingUndo = PendingUndo(txnId: t.id, label: '已记 ${categoryOf(categoryId)?.name} ${Money.format(t.amountCents, symbol: true)}', startedAt: DateTime.now(), canRecat: true);
    notifyListeners();
    _startWindow();
  }

  /// 详情页编辑：整笔替换（保持 id / version 递增）
  Future<void> replaceTxn(Txn updated) async {
    await repo.updateTxn(updated);
    final i = txns.indexWhere((t) => t.id == updated.id);
    if (i >= 0) txns[i] = updated;
    await repo.recomputeBalances(accounts, txns);
    notifyListeners();
  }

  /// 批量操作 = 一个撤销单元（此处以一次 notify + 一次快照实现）
  Future<void> bulkDelete(Set<String> ids) async {
    final now = DateTime.now();
    for (final id in ids) {
      final i = txns.indexWhere((t) => t.id == id);
      if (i < 0) continue;
      final t = txns[i];
      final u = t.copyWith(deletedAt: now, version: t.version + 1);
      await repo.updateTxn(u);
      txns[i] = u;
    }
    await repo.recomputeBalances(accounts, txns);
    notifyListeners();
  }

  Future<void> bulkSetCategory(Set<String> ids, String categoryId) async {
    for (final id in ids) {
      final i = txns.indexWhere((t) => t.id == id);
      if (i < 0) continue;
      final t = txns[i];
      final u = t.copyWith(categoryId: categoryId, version: t.version + 1);
      await repo.updateTxn(u);
      txns[i] = u;
    }
    notifyListeners();
  }

  Future<void> bulkSetAccount(Set<String> ids, String accountId) async {
    for (final id in ids) {
      final i = txns.indexWhere((t) => t.id == id);
      if (i < 0) continue;
      final t = txns[i];
      final u = t.copyWith(accountId: accountId, version: t.version + 1);
      await repo.updateTxn(u);
      txns[i] = u;
    }
    await repo.recomputeBalances(accounts, txns);
    notifyListeners();
  }

  Future<void> addTagTo(Set<String> ids, String tagName) async {
    if (tagName.trim().isEmpty) return;
    for (final id in ids) {
      final i = txns.indexWhere((t) => t.id == id);
      if (i < 0) continue;
      final t = txns[i];
      final tags = [...t.tags];
      if (!tags.contains(tagName)) tags.add(tagName);
      final u = Txn(
        id: t.id, clientId: t.clientId, bookId: t.bookId, type: t.type, amountCents: t.amountCents,
        accountId: t.accountId, toAccountId: t.toAccountId, categoryId: t.categoryId, occurredAt: t.occurredAt,
        note: t.note, tags: tags, status: t.status, isRefund: t.isRefund, parentTxnId: t.parentTxnId,
        isAuto: t.isAuto, reimburseStatus: t.reimburseStatus, createdAt: t.createdAt, deletedAt: t.deletedAt, version: t.version + 1,
      );
      await repo.updateTxn(u);
      txns[i] = u;
    }
    notifyListeners();
  }

  Future<void> deleteTxn(String id) async {
    final i = txns.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = txns[i];
    final updated = t.copyWith(deletedAt: DateTime.now(), version: t.version + 1);
    await repo.updateTxn(updated);
    txns[i] = updated;
    await repo.recomputeBalances(accounts, txns);
    notifyListeners();
    listChanged();
  }

  /// 软删除后恢复（撤销历史 / 详情页提示）
  Future<void> restoreTxn(String id) async {
    final i = txns.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = txns[i];
    final updated = Txn(
      id: t.id, clientId: t.clientId, bookId: t.bookId, type: t.type, amountCents: t.amountCents,
      accountId: t.accountId, toAccountId: t.toAccountId, categoryId: t.categoryId, occurredAt: t.occurredAt,
      note: t.note, tags: t.tags, status: 'posted', isRefund: t.isRefund, parentTxnId: t.parentTxnId,
      isAuto: t.isAuto, reimburseStatus: t.reimburseStatus, createdAt: t.createdAt, version: t.version + 1,
    );
    await repo.updateTxn(updated);
    txns[i] = updated;
    await repo.recomputeBalances(accounts, txns);
    notifyListeners();
  }

  void listChanged() => notifyListeners();

  Future<void> toggleReimburse(String id) async {
    final i = txns.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = txns[i];
    final next = t.reimburseStatus == 'none' ? 'pending' : t.reimburseStatus == 'pending' ? 'done' : 'none';
    final updated = t.copyWith(reimburseStatus: next, version: t.version + 1);
    await repo.updateTxn(updated);
    txns[i] = updated;
    notifyListeners();
  }

  Future<void> toggleReimburseTo(String id, String status) async {
    final i = txns.indexWhere((t) => t.id == id);
    if (i < 0) return;
    final t = txns[i];
    final updated = t.copyWith(reimburseStatus: status, version: t.version + 1);
    await repo.updateTxn(updated);
    txns[i] = updated;
    notifyListeners();
  }

  Future<void> addRefund({required String parentId, required int cents}) async {
    final parent = txns.firstWhere((t) => t.id == parentId);
    final already = txns.where((t) => t.parentTxnId == parentId && t.isRefund && t.isLive).fold(0, (s, t) => s + t.amountCents);
    if (already + cents > parent.amountCents) return;
    final t = Txn(
      id: _id('t_'), clientId: _id('c_'), bookId: parent.bookId, type: 'expense', amountCents: cents,
      accountId: parent.accountId, categoryId: parent.categoryId, occurredAt: DateTime.now(),
      note: '退款 · ${parent.note}', status: 'pending', isRefund: true, parentTxnId: parent.id,
    );
    await repo.insertTxn(t);
    txns.insert(0, t);
    await repo.recomputeBalances(accounts, txns);
    pendingUndo = PendingUndo(txnId: t.id, label: '已退款 ${Money.format(cents, symbol: true)}', startedAt: DateTime.now(), canRecat: false);
    notifyListeners();
    _startWindow();
  }

  Future<void> setBudget(int cents) async {
    final now = DateTime.now();
    final key = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final existing = budgets.where((b) => b.bookId == activeBookId && b.periodKey == key && b.scope == 'total').firstOrNullX;
    final b = Budget(id: existing?.id ?? _id('bud_'), bookId: activeBookId, periodKey: key, amountCents: cents);
    await repo.saveBudget(b);
    budgets.removeWhere((x) => x.id == b.id);
    budgets.add(b);
    notifyListeners();
  }

  void switchBook(String id) {
    activeBookId = id;
    notifyListeners();
  }

  void setTheme(ThemeMode mode) {
    themeMode = mode;
    notifyListeners();
  }

  Future<void> seedBudgetIfEmpty(int cents) async {
    if (budgets.isEmpty) await setBudget(cents);
  }
}
