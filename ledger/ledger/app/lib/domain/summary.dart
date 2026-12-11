import '../data/models.dart';
import 'balance_engine.dart';

/// 三主数字的唯一口径实现。UI 只读，不得自行判断"有没有预算"。
class Summary {
  final int todayNet;
  final int todaySpent;
  final int todayRefund;
  final int todayCount;
  final int monthRemaining;
  final int monthSpent;
  final int monthIncome;
  final int monthCount;
  final String monthLabel; // 预算剩余 / 本月结余
  final String caliber; // budget / balance
  final bool monthNegative;
  final int? budgetCents;
  final int available;
  final int creditDue;
  final int netWorth;
  final bool hasCredit;
  final bool hasInvest;
  final String bookLabel;

  Summary({
    required this.todayNet,
    required this.todaySpent,
    required this.todayRefund,
    required this.todayCount,
    required this.monthRemaining,
    required this.monthSpent,
    required this.monthIncome,
    required this.monthCount,
    required this.monthLabel,
    required this.caliber,
    required this.monthNegative,
    this.budgetCents,
    required this.available,
    required this.creditDue,
    required this.netWorth,
    required this.hasCredit,
    required this.hasInvest,
    required this.bookLabel,
  });

  static bool _inRange(DateTime t, DateTime from, DateTime to) =>
      !t.isBefore(from) && t.isBefore(to);

  static DateTime monthStart(DateTime d) => DateTime(d.year, d.month, 1);
  static DateTime nextMonthStart(DateTime d) => DateTime(d.year, d.month + 1, 1);

  static Summary of({
    required String bookId,
    required DateTime now,
    required List<Txn> txns,
    required List<Account> accounts,
    required List<Budget> budgets,
    required int bookCount,
    required String bookName,
    String? overrideMonthKey,
  }) {
    final live = txns.where((t) => t.bookId == bookId && t.isLive).toList();
    final d0 = DateTime(now.year, now.month, now.day);
    final d1 = d0.add(const Duration(days: 1));
    final m0 = monthStart(now);
    final m1 = nextMonthStart(now);

    int todaySpent = 0, todayRefund = 0, todayCount = 0;
    int monthSpent = 0, monthIncome = 0, monthCount = 0;

    for (final t in live) {
      if (_inRange(t.occurredAt, d0, d1)) {
        todayCount++;
        final ed = t.expenseDelta;
        if (ed > 0) todaySpent += ed;
        else if (ed < 0) todayRefund += -ed;
      }
      if (_inRange(t.occurredAt, m0, m1)) {
        monthCount++;
        final ed = t.expenseDelta;
        if (ed != 0) monthSpent += ed;
        else monthIncome += t.incomeDelta;
      }
    }

    final key = overrideMonthKey ?? '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final budget = budgets.where((b) => b.bookId == bookId && b.scope == 'total' && b.periodKey == key).toList();
    final budgetCents = budget.isEmpty ? null : budget.first.amountCents;

    int remaining;
    String label, caliber;
    if (budgetCents != null) {
      remaining = budgetCents - monthSpent;
      label = '预算剩余';
      caliber = 'budget';
    } else {
      remaining = monthIncome - monthSpent;
      label = '本月结余';
      caliber = 'balance';
    }

    return Summary(
      todayNet: todaySpent - todayRefund,
      todaySpent: todaySpent,
      todayRefund: todayRefund,
      todayCount: todayCount,
      monthRemaining: remaining,
      monthSpent: monthSpent,
      monthIncome: monthIncome,
      monthCount: monthCount,
      monthLabel: label,
      caliber: caliber,
      monthNegative: remaining < 0,
      budgetCents: budgetCents,
      available: BalanceEngine.available(accounts, txns),
      creditDue: BalanceEngine.creditDue(accounts, txns),
      netWorth: BalanceEngine.netWorth(accounts, txns),
      hasCredit: accounts.any((a) => a.type == 'credit'),
      hasInvest: accounts.any((a) => a.type == 'invest'),
      bookLabel: bookCount > 1 ? '$bookName·今天' : '今天',
    );
  }
}

class Allowance {
  final bool hasBudget;
  final int? budgetCents;
  final int spent;
  final int remaining;
  final int perDay;
  final int daysLeft;
  final double spentRatio;
  final double timeRatio;
  final String state; // no_budget / calm / watch / alert / over

  Allowance({
    required this.hasBudget,
    this.budgetCents,
    required this.spent,
    required this.remaining,
    required this.perDay,
    required this.daysLeft,
    required this.spentRatio,
    required this.timeRatio,
    required this.state,
  });

  static int daysInMonth(DateTime d) => DateTime(d.year, d.month + 1, 0).day;

  /// 剩余天数（含今天），保证月末不为 0
  static int daysLeft(DateTime d) => (daysInMonth(d) - d.day + 1).clamp(1, 31);

  static Allowance of({
    required String bookId,
    required DateTime now,
    required List<Txn> txns,
    required List<Account> accounts,
    required List<Budget> budgets,
    required int bookCount,
    required String bookName,
  }) {
    final s = Summary.of(bookId: bookId, now: now, txns: txns, accounts: accounts, budgets: budgets, bookCount: bookCount, bookName: bookName);
    final key = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final b = budgets.where((x) => x.bookId == bookId && x.scope == 'total' && x.periodKey == key).toList();
    if (b.isEmpty) {
      return Allowance(hasBudget: false, spent: s.monthSpent, remaining: 0, perDay: 0, daysLeft: daysLeft(now), spentRatio: 0, timeRatio: now.day / daysInMonth(now), state: 'no_budget');
    }
    final budget = b.first.amountCents;
    final remaining = budget - s.monthSpent;
    final dl = daysLeft(now);
    final perDay = remaining <= 0 ? 0 : remaining ~/ dl;
    final ratio = budget > 0 ? s.monthSpent / budget : 0.0;
    final timeRatio = now.day / daysInMonth(now);
    String st = 'calm';
    if (ratio >= 1) st = 'over';
    else if (ratio >= 0.9) st = 'alert';
    else if (ratio >= 0.7) st = 'watch';
    return Allowance(
      hasBudget: true,
      budgetCents: budget,
      spent: s.monthSpent,
      remaining: remaining,
      perDay: perDay,
      daysLeft: dl,
      spentRatio: ratio,
      timeRatio: timeRatio,
      state: st,
    );
  }
}
