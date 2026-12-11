import '../data/models.dart';

/// 余额引擎：唯一允许写账户余额的地方。
/// 前端永不自增，任何余额都从「初始值 + 流水」重算。
class BalanceEngine {
  static const liquidTypes = {'cash', 'debit', 'alipay', 'wechat'};
  static const liabilityTypes = {'credit', 'huabei', 'loan'};

  /// balance = initial + Σ收入 − Σ支出(退款为负) − Σ转出 + Σ转入
  static int accountBalance(Account a, List<Txn> txns) {
    int bal = a.initialBalanceCents;
    for (final t in txns) {
      if (!t.isLive) continue;
      if (t.accountId == a.id) {
        if (t.type == 'expense') bal -= t.expenseDelta;
        if (t.type == 'income') bal += t.incomeDelta;
        if (t.type == 'transfer') bal -= t.amountCents;
      }
      if (t.type == 'transfer' && t.toAccountId == a.id) {
        bal += t.amountCents;
      }
    }
    return bal;
  }

  static Map<String, int> all(List<Account> accounts, List<Txn> txns) {
    return {for (final a in accounts) a.id: accountBalance(a, txns)};
  }

  /// 可用余额 = 现金/储蓄/支付宝/微信 + 信用卡/花呗/贷款(负值)。投资不进。
  static int available(List<Account> accounts, List<Txn> txns) {
    final b = all(accounts, txns);
    int s = 0;
    for (final a in accounts) {
      if (liquidTypes.contains(a.type) || liabilityTypes.contains(a.type)) {
        s += b[a.id] ?? 0;
      }
    }
    return s;
  }

  static int netWorth(List<Account> accounts, List<Txn> txns) {
    final b = all(accounts, txns);
    int s = 0;
    for (final a in accounts) {
      if (a.includeInNetWorth) s += b[a.id] ?? 0;
    }
    return s;
  }

  static int creditDue(List<Account> accounts, List<Txn> txns) {
    final b = all(accounts, txns);
    var sum = 0;
    for (final a in accounts.where((x) => x.type == 'credit')) {
      final owed = -(b[a.id] ?? 0);
      if (owed > 0) sum += owed;
    }
    return sum;
  }
}
