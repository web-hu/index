/**
 * Ledger · 核心域逻辑（单一事实源）
 * 纯函数、无 IO、无 UI。Flutter 侧 lib/domain/* 与本文件逐条对应，改口径必须两边同步 + 补测试。
 *
 * 金额一律为整数「分」(cents)。禁止在域层出现浮点金额。
 * 口径常量集中在 RULES，便于评审与回归。
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.LedgerCore = factory();
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  'use strict';

  const RULES = {
    // 可用余额 = 流动资产 + 负债余额（负债为负）+ 花呗等；不含投资、不含贷款本金以外科目
    LIQUID_TYPES: ['cash', 'debit', 'alipay', 'wechat'],
    LIABILITY_TYPES: ['credit', 'huabei', 'loan'],
    // 预算三档统一口径
    WATCH_RATIO: 0.7,
    ALERT_RATIO: 0.9,
    OVER_RATIO: 1.0,
    UNDO_WINDOW_MS: 10000,
    MAX_UNDO_UNITS: 20,
  };

  // ---------- 时间 ----------
  const DAY_MS = 86400000;
  function startOfDay(d) {
    const x = new Date(d);
    x.setHours(0, 0, 0, 0);
    return x;
  }
  function startOfNextDay(d) {
    return new Date(startOfDay(d).getTime() + DAY_MS);
  }
  function startOfMonth(d) {
    const x = new Date(d);
    x.setHours(0, 0, 0, 0);
    x.setDate(1);
    return x;
  }
  function startOfNextMonth(d) {
    const x = startOfMonth(d);
    x.setMonth(x.getMonth() + 1);
    return x;
  }
  function daysInMonth(d) {
    return new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
  }
  /** 剩余天数（含今天）：预算按「今天还能花多少」拆，必须含今天，否则月末最后一天会除以 0 */
  function daysLeftInMonth(d) {
    const total = daysInMonth(d);
    const today = new Date(d).getDate();
    return Math.max(1, total - today + 1);
  }
  function monthKey(d) {
    const x = new Date(d);
    return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}`;
  }
  function dayKey(d) {
    const x = new Date(d);
    return `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`;
  }
  function inRange(iso, from, to) {
    const t = new Date(iso).getTime();
    return t >= from.getTime() && t < to.getTime();
  }

  // ---------- 金额 ----------
  function formatCents(cents, opts) {
    const o = opts || {};
    const neg = cents < 0;
    const abs = Math.abs(Math.round(cents));
    const int = Math.floor(abs / 100);
    const dec = abs % 100;
    const intStr = o.noGroup ? String(int) : int.toLocaleString('en-US');
    const body = `${intStr}.${String(dec).padStart(2, '0')}`;
    return (neg ? '-' : '') + body;
  }
  function yuanToCents(y) {
    // 仅用于输入解析；四舍五入到分
    return Math.round(Number(y) * 100);
  }

  // ---------- 有效交易 ----------
  function isLive(t) {
    return !t.deletedAt && (t.status === 'posted' || t.status === 'pending');
  }
  /** 支出增量（退款为负）：正数=花钱，负数=退回 */
  function expenseDelta(t) {
    if (!isLive(t) || t.type !== 'expense') return 0;
    return t.isRefund ? -t.amountCents : t.amountCents;
  }
  function incomeDelta(t) {
    if (!isLive(t) || t.type !== 'income') return 0;
    return t.isRefund ? -t.amountCents : t.amountCents;
  }

  function txnsOfBook(state, bookId) {
    return (state.transactions || []).filter((t) => t.bookId === bookId && isLive(t));
  }

  // ---------- 账户余额引擎 ----------
  /**
   * balance = initial + Σ收入 − Σ支出 + Σ转入 − Σ转出
   * 退款按负向支出 → 等价于增加余额（信用卡则减少欠款）。
   * 任何端不得直接写余额；UI 只读该函数输出。
   */
  function accountBalance(state, accountId) {
    const acc = state.accounts.find((a) => a.id === accountId);
    if (!acc) return 0;
    let bal = acc.initialBalanceCents || 0;
    for (const t of state.transactions || []) {
      if (!isLive(t)) continue;
      if (t.accountId === accountId) {
        if (t.type === 'expense') bal -= expenseDelta(t);
        else if (t.type === 'income') bal += incomeDelta(t);
        else if (t.type === 'transfer') bal -= t.amountCents;
      }
      if (t.type === 'transfer' && t.toAccountId === accountId) {
        bal += t.amountCents;
      }
    }
    return bal;
  }

  function accountBalances(state) {
    const map = {};
    for (const a of state.accounts) map[a.id] = accountBalance(state, a.id);
    return map;
  }

  /** 信用卡本期应还：欠款余额的绝对值；多卡取和。账单周期口径在 M2 细化，M1 用当前欠款。 */
  function creditDue(state, bookId) {
    const bal = accountBalances(state);
    return state.accounts
      .filter((a) => a.type === 'credit' && !a.deletedAt && a.bookId === bookId)
      .reduce((s, a) => s + Math.max(0, -bal[a.id]), 0);
  }
  function creditDueAll(state) {
    const bal = accountBalances(state);
    return state.accounts
      .filter((a) => a.type === 'credit' && !a.deletedAt)
      .reduce((s, a) => s + Math.max(0, -bal[a.id]), 0);
  }

  /**
   * 可用余额（跨账本合计，切账本不变）
   * = Σ流动资产 + Σ负债余额（负值）  → 现金/储蓄 − 本期应还
   * 投资不进可用余额。
   */
  function availableBalance(state) {
    const bal = accountBalances(state);
    let s = 0;
    for (const a of state.accounts) {
      if (a.deletedAt || a.archivedAt) continue;
      if (RULES.LIQUID_TYPES.includes(a.type) || RULES.LIABILITY_TYPES.includes(a.type)) {
        s += bal[a.id];
      }
    }
    return s;
  }

  /** 净资产：全部 includeInNetWorth 的账户（含投资、含负债） */
  function netWorth(state) {
    const bal = accountBalances(state);
    let s = 0;
    for (const a of state.accounts) {
      if (a.deletedAt || a.archivedAt) continue;
      if (a.includeInNetWorth === false) continue;
      s += bal[a.id];
    }
    return s;
  }

  /** 按账本拆分可用余额（展开页用） */
  function availableByBook(state) {
    const out = {};
    for (const b of state.books) {
      const bal = {};
      for (const a of state.accounts.filter((x) => x.bookId === b.id)) {
        bal[a.id] = accountBalance(state, a.id);
      }
      let s = 0;
      for (const a of state.accounts.filter((x) => x.bookId === b.id && !x.deletedAt)) {
        if (RULES.LIQUID_TYPES.includes(a.type) || RULES.LIABILITY_TYPES.includes(a.type)) s += bal[a.id];
      }
      out[b.id] = s;
    }
    return out;
  }

  // ---------- 主数字 ----------
  function budgetOf(state, bookId, periodKey) {
    return (state.budgets || []).find(
      (b) => b.bookId === bookId && b.scope === 'total' && b.periodKey === periodKey && !b.deletedAt
    );
  }

  /**
   * 三主数字。三个数字的口径不可被用户自定义为默认值。
   * 返回结构里带 caliber 字段，UI 必须据此渲染小字，不允许 UI 自行推断。
   */
  function summarize(state, bookId, now) {
    const n = now ? new Date(now) : new Date();
    const book = state.books.find((b) => b.id === bookId);
    const txns = txnsOfBook(state, bookId);

    const d0 = startOfDay(n), d1 = startOfNextDay(n);
    const m0 = startOfMonth(n), m1 = startOfNextMonth(n);

    let todaySpent = 0, todayRefund = 0, todayIncome = 0, todayCount = 0;
    let monthSpent = 0, monthRefund = 0, monthIncome = 0, monthCount = 0;

    for (const t of txns) {
      const ed = expenseDelta(t);
      if (inRange(t.occurredAt, d0, d1)) {
        todayCount++; // 笔数口径：含支出 / 收入 / 转账 / 退款，与列表标题一致
        if (ed > 0) todaySpent += ed;
        else if (ed < 0) todayRefund += -ed;
        todayIncome += incomeDelta(t);
      }
      if (inRange(t.occurredAt, m0, m1)) {
        monthCount++;
        if (ed > 0) monthSpent += ed;
        else if (ed < 0) monthRefund += -ed;
        monthIncome += incomeDelta(t);
      }
    }

    const budget = budgetOf(state, bookId, monthKey(n));
    const monthNet = monthSpent - monthRefund;
    let remaining, caliber, remainingLabel;
    if (budget) {
      remaining = budget.amountCents - monthNet;
      caliber = 'budget';
      remainingLabel = '预算剩余';
    } else {
      remaining = monthIncome - monthNet;
      caliber = 'balance';
      remainingLabel = '本月结余';
    }

    return {
      today: {
        net: todaySpent - todayRefund,
        spent: todaySpent,
        refund: todayRefund,
        income: todayIncome,
        count: todayCount,
        hasActivity: todayCount > 0,
        caliber: 'today_net_expense',
        bookLabel: state.books.length > 1 ? `${book ? book.name : ''}·今天` : '今天',
      },
      month: {
        remaining,
        spent: monthNet,
        grossSpent: monthSpent,
        refund: monthRefund,
        income: monthIncome,
        count: monthCount,
        budgetCents: budget ? budget.amountCents : null,
        caliber,
        label: remainingLabel,
        isNegative: remaining < 0,
        hasAutoPosted: false, // 由 store 补
      },
      available: {
        cents: availableBalance(state),
        creditDue: creditDueAll(state),
        netWorth: netWorth(state),
        hasCredit: state.accounts.some((a) => a.type === 'credit' && !a.deletedAt),
        hasInvest: state.accounts.some((a) => a.type === 'invest' && !a.deletedAt),
        bookScope: 'all_books',
      },
      meta: { bookId, monthKey: monthKey(n), pendingCount: txns.filter((t) => t.status === 'pending').length },
    };
  }

  /** 今日本月余额（2.2 额度卡 + 额度 sheet） */
  function todayAllowance(state, bookId, now) {
    const n = now ? new Date(now) : new Date();
    const s = summarize(state, bookId, n);
    const budget = budgetOf(state, bookId, monthKey(n));
    if (!budget) {
      return {
        hasBudget: false,
        // 未设预算：不显示 0 或负数，只给提示卡
        spent: s.month.spent,
        remaining: null,
        perDay: null,
        daysLeft: daysLeftInMonth(n),
        state: 'no_budget',
        dismissCount: 0,
      };
    }
    const spent = s.month.spent;
    const remaining = budget.amountCents - spent;
    const daysLeft = daysLeftInMonth(n);
    const perDay = remaining / daysLeft;
    const ratio = budget.amountCents > 0 ? spent / budget.amountCents : 0;
    const total = daysInMonth(n);
    const timeRatio = new Date(n).getDate() / total;
    let st = 'calm';
    if (ratio >= RULES.OVER_RATIO) st = 'over';
    else if (ratio >= RULES.ALERT_RATIO) st = 'alert';
    else if (ratio >= RULES.WATCH_RATIO) st = 'watch';
    return {
      hasBudget: true,
      budgetCents: budget.amountCents,
      spent,
      remaining,
      perDay: Math.floor(Math.max(0, perDay)),
      perDayRaw: perDay,
      overspentDaily: remaining < 0,
      daysLeft,
      totalDays: total,
      elapsedDays: new Date(n).getDate(),
      timeRatio,
      spentRatio: ratio,
      state: st,
      // 额度 sheet 的拆解项：已花 / 剩余 / 日均线 / 今日可花
      breakdown: { spent, remaining, perDay: Math.floor(perDay), todayLeft: remaining },
    };
  }

  /** 预算环（2.3）：消耗 vs 时间进度，两段弧 */
  function budgetRing(state, bookId, now) {
    const a = todayAllowance(state, bookId, now);
    if (!a.hasBudget) return { hasBudget: false, spentRatio: 0, timeRatio: a.timeRatio || 0, state: 'no_budget' };
    return {
      hasBudget: true,
      spentRatio: Math.min(1, Math.max(0, a.spentRatio)),
      rawSpentRatio: a.spentRatio,
      timeRatio: a.timeRatio,
      state: a.state,
      over: a.remaining < 0,
    };
  }

  /** 月报（4.1）：收入 / 支出 / 结余 / 分类占比 / 环比 / 退款注记 */
  function monthReport(state, bookId, now) {
    const n = now ? new Date(now) : new Date();
    const m0 = startOfMonth(n), m1 = startOfNextMonth(n);
    const prevMonth = new Date(m0); prevMonth.setMonth(prevMonth.getMonth() - 1);
    const p0 = startOfMonth(prevMonth), p1 = startOfNextMonth(prevMonth);
    const txns = txnsOfBook(state, bookId);

    function agg(from, to) {
      let expense = 0, refund = 0, income = 0;
      const byCat = {};
      for (const t of txns) {
        if (!inRange(t.occurredAt, from, to)) continue;
        const ed = expenseDelta(t);
        if (ed > 0) {
          expense += ed;
          byCat[t.categoryId] = (byCat[t.categoryId] || 0) + ed;
        } else if (ed < 0) {
          // 退款：冲减支出，单独累计，供「含退款 ¥80」注记；绝不进收入
          // 分类占比按净额：退款也冲减原单分类（退款交易继承原单 categoryId）
          expense += ed;
          refund += -ed;
          const cid = t.categoryId || 'uncategorized';
          byCat[cid] = (byCat[cid] || 0) + ed;
        } else {
          income += incomeDelta(t);
        }
      }
      return { expense, refund, income, byCat, net: expense };
    }
    const cur = agg(m0, m1), prev = agg(p0, p1);
    const cats = Object.entries(cur.byCat)
      .map(([id, v]) => {
        const c = state.categories.find((x) => x.id === id);
        return { id, name: c ? c.name : '未分类', color: c ? c.color : '#C9C2B6', icon: c ? c.icon : 'inbox', cents: v, pct: cur.expense > 0 ? v / cur.expense : 0 };
      })
      .sort((a, b) => b.cents - a.cents);
    return {
      monthKey: monthKey(n),
      income: cur.income,
      expense: cur.expense,
      net: cur.income - cur.expense,
      refundNote: cur.refund > 0 ? { cents: cur.refund, text: `含退款 ¥${formatCents(cur.refund)}` } : null,
      categories: cats,
      mom: {
        expensePct: prev.expense > 0 ? (cur.expense - prev.expense) / prev.expense : null,
        incomePct: prev.income > 0 ? (cur.income - prev.income) / prev.income : null,
      },
      // 报表单列一行，不混入任何统计口径
      reimbursePending: txns
        .filter((t) => t.reimburseStatus === 'pending' && inRange(t.occurredAt, m0, m1))
        .reduce((s, t) => s + expenseDelta(t), 0),
      count: txns.filter((t) => inRange(t.occurredAt, m0, m1)).length,
    };
  }

  /** 标签交叉分析（4.5）：tag × category × month */
  function tagMatrix(state, bookId, months, now) {
    const n = now ? new Date(now) : new Date();
    const keys = months || [monthKey(n)];
    const out = { months: keys, tags: [], cells: {} };
    const txns = txnsOfBook(state, bookId);
    for (const t of txns) {
      const mk = monthKey(t.occurredAt);
      if (!keys.includes(mk)) continue;
      for (const tagId of t.tags || []) {
        out.cells[tagId] = out.cells[tagId] || {};
        out.cells[tagId][mk] = (out.cells[tagId][mk] || 0) + expenseDelta(t);
      }
    }
    out.tags = (state.tags || [])
      .filter((t) => out.cells[t.id])
      .map((t) => ({ id: t.id, name: t.name, color: t.color, total: keys.reduce((s, k) => s + (out.cells[t.id][k] || 0), 0) }))
      .sort((a, b) => b.total - a.total);
    return out;
  }

  /** 最近 N 笔（2.4） */
  function recentTransactions(state, bookId, limit, now) {
    const n = now ? new Date(now) : new Date();
    return txnsOfBook(state, bookId)
      .filter((t) => new Date(t.occurredAt) <= n)
      .sort((a, b) => new Date(b.occurredAt) - new Date(a.occurredAt))
      .slice(0, limit || 3);
  }

  /** 按日分组 + 日小计（3.1） */
  function groupByDay(state, bookId, filter) {
    const f = filter || {};
    const list = txnsOfBook(state, bookId)
      .filter((t) => {
        if (f.categoryId && t.categoryId !== f.categoryId) return false;
        if (f.accountId && t.accountId !== f.accountId) return false;
        if (f.tagId && !(t.tags || []).includes(f.tagId)) return false;
        if (f.reimburse === 'pending' && t.reimburseStatus !== 'pending') return false;
        if (f.min != null && t.amountCents < f.min) return false;
        if (f.max != null && t.amountCents > f.max) return false;
        if (f.from && new Date(t.occurredAt) < new Date(f.from)) return false;
        if (f.to && new Date(t.occurredAt) > new Date(f.to)) return false;
        if (f.q) {
          const q = f.q.toLowerCase();
          const cat = state.categories.find((c) => c.id === t.categoryId);
          const hay = [t.note, cat && cat.name, String(t.amountCents / 100)].join(' ').toLowerCase();
          if (!hay.includes(q)) return false;
        }
        return true;
      })
      .sort((a, b) => new Date(b.occurredAt) - new Date(a.occurredAt));
    const groups = [];
    let cur = null;
    for (const t of list) {
      const k = dayKey(t.occurredAt);
      if (!cur || cur.key !== k) {
        cur = { key: k, date: t.occurredAt, items: [], expense: 0, income: 0 };
        groups.push(cur);
      }
      cur.items.push(t);
      const ed = expenseDelta(t);
      if (ed !== 0) cur.expense += ed; else cur.income += incomeDelta(t);
    }
    return groups;
  }

  /** 待处理收件区（0.3）：四项，全空则整条不渲染 */
  function inboxItems(state, bookId, now) {
    const n = now ? new Date(now) : new Date();
    const items = [];
    for (const p of state.pendingItems || []) {
      if (p.bookId !== bookId || p.status !== 'open') continue;
      items.push(p);
    }
    const order = { recurring_due: 0, overdue_card: 1, conflict: 2, draft: 3 };
    return {
      count: items.length,
      render: items.length > 0,
      items: items.sort((a, b) => (order[a.type] ?? 9) - (order[b.type] ?? 9)),
      groups: ['recurring_due', 'overdue_card', 'conflict', 'draft'].map((type) => ({
        type,
        label: { recurring_due: '到期的周期账单', overdue_card: '逾期未还信用卡', conflict: '同步冲突', draft: '待确认草稿' }[type],
        items: items.filter((i) => i.type === type),
      })).filter((g) => g.items.length > 0),
    };
  }

  return {
    RULES, DAY_MS,
    startOfDay, startOfNextDay, startOfMonth, startOfNextMonth, daysInMonth, daysLeftInMonth, monthKey, dayKey, inRange,
    formatCents, yuanToCents,
    isLive, expenseDelta, incomeDelta, txnsOfBook,
    accountBalance, accountBalances, creditDue, creditDueAll, availableBalance, netWorth, availableByBook,
    budgetOf, summarize, todayAllowance, budgetRing, monthReport, tagMatrix, recentTransactions, groupByDay, inboxItems,
  };
});
