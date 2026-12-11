import 'package:flutter_test/flutter_test.dart';

import '../lib/core/money.dart';
import '../lib/data/models.dart';
import '../lib/domain/balance_engine.dart';
import '../lib/domain/summary.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);

  Account debit({int init = 100000}) => Account(id: 'a_debit', bookId: 'b1', type: 'debit', name: '储蓄', initialBalanceCents: init);
  Account credit() => Account(id: 'a_credit', bookId: 'b1', type: 'credit', name: '信用卡', initialBalanceCents: 0);
  Account invest() => Account(id: 'a_inv', bookId: 'b1', type: 'invest', name: '基金', initialBalanceCents: 50000);

  Txn txn({
    required int cents,
    String type = 'expense',
    String? account = 'a_debit',
    String cat = 'c_food',
    DateTime? at,
    bool refund = false,
    String? parent,
    String status = 'posted',
    DateTime? deletedAt,
    String? to,
  }) =>
      Txn(
        id: 't_${cents}_${at?.millisecond ?? 0}_$refund',
        clientId: 'c_${cents}_${at?.millisecond ?? 0}_$refund',
        bookId: 'b1',
        type: type,
        amountCents: cents,
        accountId: account,
        toAccountId: to,
        categoryId: cat,
        occurredAt: at ?? now,
        status: status,
        isRefund: refund,
        parentTxnId: parent,
        deletedAt: deletedAt,
      );

  Budget budget(int cents) => Budget(id: 'bud', bookId: 'b1', periodKey: '2026-12', amountCents: cents);

  group('余额引擎', () {
    test('初始余额 + 收入 − 支出 − 转出 + 转入', () {
      final accounts = [debit(), credit(), invest()];
      final txns = [
        txn(cents: 2000),
        txn(cents: 30000, type: 'income', cat: 'c_salary'),
        txn(cents: 5000, type: 'transfer', to: 'a_credit'),
      ];
      final bal = BalanceEngine.all(accounts, txns);
      expect(bal['a_debit'], 100000 - 2000 + 30000 - 5000);
      expect(bal['a_credit'], 5000);
      expect(bal['a_inv'], 50000);
    });

    test('可用余额不含投资；信用卡负余额计入可用', () {
      final accounts = [debit(), credit(), invest()];
      final txns = [txn(cents: 120000, account: 'a_credit')];
      final avail = BalanceEngine.available(accounts, txns);
      // debit 100000 + credit -120000
      expect(avail, 100000 - 120000);
      // 投资 50000 不进可用余额
      expect(BalanceEngine.netWorth(accounts, txns), 100000 - 120000 + 50000);
      expect(BalanceEngine.creditDue(accounts, txns), 120000);
    });

    test('软删除的交易不计入余额', () {
      final accounts = [debit()];
      final txns = [txn(cents: 2000, deletedAt: DateTime(2026, 12, 10))];
      expect(BalanceEngine.all(accounts, txns)['a_debit'], 100000);
    });
  });

  group('三主数字口径', () {
    test('未设预算：本月还剩 = 收入 − 支出，标签「本月结余」', () {
      final accounts = [debit()];
      final txns = [txn(cents: 5000), txn(cents: 30000, type: 'income', cat: 'c_salary')];
      final s = Summary.of(bookId: 'b1', now: now, txns: txns, accounts: accounts, budgets: [], bookCount: 1, bookName: '个人账本');
      expect(s.monthRemaining, 25000);
      expect(s.caliber, 'balance');
      expect(s.monthLabel, '本月结余');
      expect(s.monthNegative, false);
    });

    test('设了预算：本月还剩 = 预算 − 已花，标签「预算剩余」', () {
      final accounts = [debit()];
      final txns = [txn(cents: 318900)];
      final s = Summary.of(bookId: 'b1', now: now, txns: txns, accounts: accounts, budgets: [budget(400000)], bookCount: 1, bookName: '个人账本');
      expect(s.monthRemaining, 400000 - 318900);
      expect(s.caliber, 'budget');
      expect(s.monthLabel, '预算剩余');
    });

    test('今天花了多少 = 当日支出 − 当日退款', () {
      final accounts = [debit()];
      final txns = [
        txn(cents: 12000, at: DateTime(2026, 12, 10, 9)),
        txn(cents: 8000, at: DateTime(2026, 12, 10, 10), refund: true, parent: 'x'),
        txn(cents: 6000, at: DateTime(2026, 12, 9, 20)),
      ];
      final s = Summary.of(bookId: 'b1', now: now, txns: txns, accounts: accounts, budgets: [], bookCount: 1, bookName: '个人账本');
      expect(s.todaySpent, 12000);
      expect(s.todayRefund, 8000);
      expect(s.todayNet, 4000);
      expect(s.todayCount, 2);
    });

    test('pending 立即计入当月（与周期待确认相反）', () {
      final accounts = [debit()];
      final txns = [txn(cents: 5000, status: 'pending')];
      final s = Summary.of(bookId: 'b1', now: now, txns: txns, accounts: accounts, budgets: [budget(400000)], bookCount: 1, bookName: '个人账本');
      expect(s.monthSpent, 5000);
      expect(s.monthRemaining, 395000);
      expect(s.todayNet, 5000);
    });

    test('跨账本：可用余额含全部账本，本月只剩只算当前账本', () {
      final accounts = [debit()];
      final b2 = Account(id: 'a_b2', bookId: 'b2', type: 'cash', name: '现金账本', initialBalanceCents: 30000);
      final txns = [
        txn(cents: 5000),
        Txn(id: 't2', clientId: 'c2', bookId: 'b2', type: 'expense', amountCents: 6000, accountId: 'a_b2', categoryId: 'c_food', occurredAt: now),
      ];
      final s = Summary.of(bookId: 'b1', now: now, txns: txns, accounts: [debit(), b2], budgets: [], bookCount: 2, bookName: '个人账本');
      expect(s.available, 100000 - 5000 + 30000 - 6000);
      expect(s.monthSpent, 5000);
      expect(s.bookLabel, '个人账本·今天');
    });
  });

  group('今日可花', () {
    test('预算剩余 ÷ 剩余天数（含今天），月末不为 0', () {
      final a = Allowance.of(bookId: 'b1', now: DateTime(2026, 12, 28), txns: [txn(cents: 380000, at: DateTime(2026, 12, 5))], accounts: [debit()], budgets: [budget(400000)], bookCount: 1, bookName: '个人账本');
      expect(a.hasBudget, true);
      expect(a.daysLeft, 4); // 28,29,30,31
      expect(a.perDay, 20000 ~/ 4);
      expect(a.state, 'alert'); // 95% → 强提示，剩余仍 > 0
    });

    test('未设预算：不显示 0 或负数，返回 no_budget', () {
      final a = Allowance.of(bookId: 'b1', now: now, txns: [], accounts: [debit()], budgets: [], bookCount: 1, bookName: '个人账本');
      expect(a.hasBudget, false);
      expect(a.state, 'no_budget');
    });

    test('三档：70 / 90 / 超支', () {
      final b = budget(100000);
      final accounts = [debit()];
      Allowance at(int spent) => Allowance.of(bookId: 'b1', now: now, txns: [txn(cents: spent)], accounts: accounts, budgets: [b], bookCount: 1, bookName: '个人账本');
      expect(at(69999).state, 'calm');
      expect(at(70000).state, 'watch');
      expect(at(90000).state, 'alert');
      expect(at(100000).state, 'over');
    });
  });

  group('金额格式', () {
    test('千分位与两位小数，负数用减号', () {
      expect(Money.format(999999999, symbol: true), '¥9,999,999.99');
      expect(Money.format(-8000, symbol: true), '−¥80.00');
    });

    test('长数字缩字阶梯', () {
      expect(Money.fit(9999, 34), 34); // 5 字符
      expect(Money.fit(999999, 34), 34 * 0.86);
      expect(Money.fit(999999999, 34), 34 * 0.58);
    });

    test('parse 到分', () {
      expect(Money.parse('12.3'), 1230);
      expect(Money.parse('0.'), 0);
    });
  });
}
