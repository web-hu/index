/**
 * 口径回归测试。跑法：node ledger-core.test.js
 * 这些断言就是「产品可信度的地基」，任何口径改动必须先改测试再改实现。
 */
const assert = require('assert');
const C = require('./ledger-core.js');

const NOW = new Date(2026, 11, 10, 15, 30, 0); // 2026-12-10 15:30 本地

function baseState() {
  return {
    books: [
      { id: 'b1', name: '个人账本', type: 'personal' },
      { id: 'b2', name: '旅行账本', type: 'travel' },
    ],
    accounts: [
      { id: 'a_cash', bookId: 'b1', type: 'cash', name: '现金', initialBalanceCents: 100000, includeInNetWorth: true },
      { id: 'a_debit', bookId: 'b1', type: 'debit', name: '招商储蓄卡', initialBalanceCents: 500000, includeInNetWorth: true },
      { id: 'a_credit', bookId: 'b1', type: 'credit', name: '中信信用卡', initialBalanceCents: 0, includeInNetWorth: true },
      { id: 'a_invest', bookId: 'b1', type: 'invest', name: '基金', initialBalanceCents: 200000, includeInNetWorth: true },
      { id: 'a_travel', bookId: 'b2', type: 'cash', name: '旅行现金', initialBalanceCents: 30000, includeInNetWorth: true },
    ],
    categories: [
      { id: 'c_food', bookId: 'b1', name: '餐饮', direction: 'expense', color: '#FF6B4A', icon: 'utensils' },
      { id: 'c_transport', bookId: 'b1', name: '交通', direction: 'expense', color: '#7FB6A8', icon: 'bus' },
      { id: 'c_salary', bookId: 'b1', name: '工资', direction: 'income', color: '#4A6FA5', icon: 'wallet' },
    ],
    tags: [{ id: 't1', bookId: 'b1', name: '出差' }, { id: 't2', bookId: 'b1', name: '和朋友' }],
    budgets: [],
    pendingItems: [],
    templates: [],
    transactions: [],
  };
}

function txn(o) {
  return Object.assign(
    { id: 'x' + Math.random().toString(36).slice(2, 8), clientId: 'c' + Math.random(), bookId: 'b1', type: 'expense',
      amountCents: 0, accountId: 'a_debit', categoryId: 'c_food', occurredAt: NOW.toISOString(),
      tags: [], status: 'posted', isRefund: false, reimburseStatus: 'none', deletedAt: null },
    o
  );
}

let pass = 0, fail = 0;
function test(name, fn) {
  try { fn(); pass++; console.log('  ✓ ' + name); }
  catch (e) { fail++; console.log('  ✗ ' + name + '\n     ' + e.message); }
}

console.log('\n[1] 三主数字 · 今天花了多少');
test('今日支出合计 + 无消费显示 0.00', () => {
  const s = baseState();
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.today.net, 0);
  assert.strictEqual(r.today.hasActivity, false);
  assert.strictEqual(C.formatCents(r.today.net), '0.00');
});
test('昨日支出不计入今天，但计入本月', () => {
  const s = baseState();
  const y = new Date(2026, 11, 9, 20, 0);
  s.transactions.push(txn({ amountCents: 5000, occurredAt: y.toISOString() }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.today.net, 0);
  assert.strictEqual(r.month.spent, 5000);
});
test('退款按负向支出冲减当日净额，并单独暴露 gross/refund 供点开', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 12000 }));
  s.transactions.push(txn({ amountCents: 8000, isRefund: true, parentTxnId: 'x' }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.today.spent, 12000);
  assert.strictEqual(r.today.refund, 8000);
  assert.strictEqual(r.today.net, 4000);
  assert.strictEqual(C.formatCents(r.today.net), '40.00');
});
test('退款不产生收入', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 10000, isRefund: true, type: 'expense' }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.month.income, 0);
  assert.strictEqual(r.month.spent, -10000, '本月支出被冲成负数，报表需注明含退款');
});
test('pending 交易立即计入三主数字', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 2800, status: 'pending' }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.today.net, 2800);
  assert.strictEqual(r.meta.pendingCount, 1);
});
test('软删除交易不计入', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 2800, deletedAt: new Date().toISOString() }));
  assert.strictEqual(C.summarize(s, 'b1', NOW).today.net, 0);
});
test('只统计当前账本', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 2800 }));
  s.transactions.push(txn({ amountCents: 9900, bookId: 'b2' }));
  assert.strictEqual(C.summarize(s, 'b1', NOW).today.net, 2800);
  assert.strictEqual(C.summarize(s, 'b2', NOW).today.net, 9900);
});

console.log('\n[2] 三主数字 · 本月还剩多少（两种口径互斥）');
test('未设预算 → 口径为「本月结余」= 收入 − 支出', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 200000, type: 'income', categoryId: 'c_salary', accountId: 'a_debit' }));
  s.transactions.push(txn({ amountCents: 60000 }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.month.caliber, 'balance');
  assert.strictEqual(r.month.label, '本月结余');
  assert.strictEqual(r.month.remaining, 140000);
});
test('设了预算 → 口径切为「预算剩余」，数字不隐藏', () => {
  const s = baseState();
  s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 300000, deletedAt: null });
  s.transactions.push(txn({ amountCents: 60000 }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.month.caliber, 'budget');
  assert.strictEqual(r.month.label, '预算剩余');
  assert.strictEqual(r.month.remaining, 240000);
});
test('结余为负 → isNegative 为真（UI 用强调色，且不出现「剩余」字样）', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 50000 }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.month.isNegative, true);
  assert.ok(!r.month.label.includes('剩余') || r.month.caliber === 'budget');
});
test('永不同时出现两种口径', () => {
  const s = baseState();
  s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 300000, deletedAt: null });
  const r = C.summarize(s, 'b1', NOW);
  assert.ok(r.month.budgetCents !== null);
  assert.strictEqual(r.month.caliber, 'budget');
  assert.notStrictEqual(r.month.label, '本月结余');
});

console.log('\n[3] 三主数字 · 可用余额（跨账本、含负债、不含投资）');
test('可用余额 = 现金 + 储蓄 − 本期应还', () => {
  const s = baseState();
  assert.strictEqual(C.availableBalance(s), 100000 + 500000 + 0 + 30000, '含 b2 现金，可用余额跨全部账本');
});
test('信用卡消费 → 欠款增加 → 可用余额下降（而不是被当成支出扣两次）', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 30000, accountId: 'a_credit' }));
  assert.strictEqual(C.accountBalance(s, 'a_credit'), -30000);
  assert.strictEqual(C.availableBalance(s), 630000 - 30000);
});
test('投资账户不进可用余额，但进净资产', () => {
  const s = baseState();
  assert.strictEqual(C.availableBalance(s), 630000, '投资 200000 不在可用余额内');
  assert.strictEqual(C.netWorth(s), 630000 + 200000);
});
test('无信用卡时本期应还为 0，算式仍保留', () => {
  const s = baseState();
  s.accounts = s.accounts.filter((a) => a.type !== 'credit');
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.available.creditDue, 0);
  assert.strictEqual(r.available.hasCredit, false);
});
test('切账本时可用余额不变（跨账本合计）', () => {
  const s = baseState();
  assert.strictEqual(C.summarize(s, 'b1', NOW).available.cents, C.summarize(s, 'b2', NOW).available.cents);
});
test('按账本拆分可用余额之和等于总额', () => {
  const s = baseState();
  const by = C.availableByBook(s);
  assert.strictEqual(by.b1 + by.b2, C.availableBalance(s));
  assert.strictEqual(by.b2, 30000);
});

console.log('\n[4] 余额引擎 · 转账与退款');
test('转账：转出账户减、转入账户加，总额不变', () => {
  const s = baseState();
  s.transactions.push(txn({ type: 'transfer', amountCents: 10000, accountId: 'a_debit', toAccountId: 'a_cash' }));
  assert.strictEqual(C.accountBalance(s, 'a_debit'), 490000);
  assert.strictEqual(C.accountBalance(s, 'a_cash'), 110000);
  assert.strictEqual(C.availableBalance(s), 630000, '转账不改变可用余额');
});
test('转账不计入支出统计', () => {
  const s = baseState();
  s.transactions.push(txn({ type: 'transfer', amountCents: 10000, accountId: 'a_debit', toAccountId: 'a_cash' }));
  const r = C.summarize(s, 'b1', NOW);
  assert.strictEqual(r.month.spent, 0);
  assert.strictEqual(r.today.net, 0);
});
test('部分多次退款逐笔回补余额', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 12000, accountId: 'a_credit' }));
  s.transactions.push(txn({ amountCents: 4000, isRefund: true, accountId: 'a_credit', parentTxnId: 'p1' }));
  s.transactions.push(txn({ amountCents: 4000, isRefund: true, accountId: 'a_credit', parentTxnId: 'p1' }));
  assert.strictEqual(C.accountBalance(s, 'a_credit'), -4000);
  assert.strictEqual(C.summarize(s, 'b1', NOW).today.net, 4000);
});
test('余额引擎不信任传入的 currentBalance（只认初始值 + 流水）', () => {
  const s = baseState();
  s.accounts[0].currentBalanceCents = 999999;
  assert.strictEqual(C.accountBalance(s, 'a_cash'), 100000);
});

console.log('\n[5] 今日可花额度');
test('未设预算 → hasBudget=false，不返回 0/负数', () => {
  const s = baseState();
  const a = C.todayAllowance(s, 'b1', NOW);
  assert.strictEqual(a.hasBudget, false);
  assert.strictEqual(a.remaining, null);
  assert.strictEqual(a.state, 'no_budget');
});
test('今日可花 = 预算剩余 ÷ 剩余天数（含今天）', () => {
  const s = baseState();
  s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 31000, deletedAt: null });
  s.transactions.push(txn({ amountCents: 0 }));
  const a = C.todayAllowance(s, 'b1', NOW);
  assert.strictEqual(a.daysLeft, 22, '12月10日 → 31-10+1=22');
  assert.strictEqual(a.remaining, 31000);
  assert.strictEqual(a.perDay, 1409, '31,000/22=1,409.09 → 向下取整');
});
test('超支 → state=over，perDay 仍返回但不为负', () => {
  const s = baseState();
  s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 10000, deletedAt: null });
  s.transactions.push(txn({ amountCents: 15000 }));
  const a = C.todayAllowance(s, 'b1', NOW);
  assert.strictEqual(a.state, 'over');
  assert.strictEqual(a.remaining, -5000);
  assert.strictEqual(a.perDay, 0);
});
test('三档门槛 70/90/超支', () => {
  const mk = (ratio) => {
    const s = baseState();
    s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 10000, deletedAt: null });
    s.transactions.push(txn({ amountCents: Math.round(10000 * ratio) }));
    return C.todayAllowance(s, 'b1', NOW).state;
  };
  assert.strictEqual(mk(0.5), 'calm');
  assert.strictEqual(mk(0.7), 'watch');
  assert.strictEqual(mk(0.9), 'alert');
  assert.strictEqual(mk(1.01), 'over');
});
test('月末最后一天不会除以 0', () => {
  const s = baseState();
  s.budgets.push({ id: 'bud1', bookId: 'b1', scope: 'total', periodKey: '2026-12', amountCents: 3100, deletedAt: null });
  const a = C.todayAllowance(s, 'b1', new Date(2026, 11, 31, 23, 0));
  assert.strictEqual(a.daysLeft, 1);
  assert.strictEqual(a.perDay, 3100);
});

console.log('\n[6] 月报 / 标签 / 待处理 / 流水分组');
test('月报含退款注记，且退款不进收入', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 20000, categoryId: 'c_food' }));
  s.transactions.push(txn({ amountCents: 5000, isRefund: true, categoryId: 'c_food' }));
  const r = C.monthReport(s, 'b1', NOW);
  assert.strictEqual(r.expense, 15000);
  assert.strictEqual(r.income, 0);
  assert.ok(r.refundNote && r.refundNote.cents === 5000);
  assert.strictEqual(r.categories.length, 1);
  assert.strictEqual(r.categories[0].cents, 15000, '分类占比按净额计算');
});
test('待报销单列一行，且不改变支出总额', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 8000, reimburseStatus: 'pending' }));
  const r = C.monthReport(s, 'b1', NOW);
  assert.strictEqual(r.expense, 8000);
  assert.strictEqual(r.reimbursePending, 8000);
});
test('标签交叉分析按 tag × month 聚合', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 3000, tags: ['t1'] }));
  const r = C.tagMatrix(s, 'b1', ['2026-12'], NOW);
  assert.strictEqual(r.cells.t1['2026-12'], 3000);
  assert.strictEqual(r.tags[0].total, 3000);
});
test('待处理四项全空 → 整条不渲染', () => {
  const s = baseState();
  const r = C.inboxItems(s, 'b1', NOW);
  assert.strictEqual(r.render, false);
  assert.strictEqual(r.count, 0);
});
test('待处理按类型分组且保持优先级', () => {
  const s = baseState();
  s.pendingItems.push({ id: 'p1', bookId: 'b1', type: 'draft', status: 'open', payload: {} });
  s.pendingItems.push({ id: 'p2', bookId: 'b1', type: 'recurring_due', status: 'open', payload: {} });
  const r = C.inboxItems(s, 'b1', NOW);
  assert.strictEqual(r.render, true);
  assert.strictEqual(r.groups[0].type, 'recurring_due');
  assert.strictEqual(r.groups[1].type, 'draft');
});
test('流水按日分组并给日小计', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 3000, occurredAt: new Date(2026, 11, 10, 9, 0).toISOString() }));
  s.transactions.push(txn({ amountCents: 2000, occurredAt: new Date(2026, 11, 10, 12, 0).toISOString() }));
  s.transactions.push(txn({ amountCents: 7000, occurredAt: new Date(2026, 11, 8, 12, 0).toISOString() }));
  const g = C.groupByDay(s, 'b1');
  assert.strictEqual(g.length, 2);
  assert.strictEqual(g[0].expense, 5000);
  assert.strictEqual(g[1].expense, 7000);
});
test('筛选：待报销 / 标签 / 金额区间', () => {
  const s = baseState();
  s.transactions.push(txn({ amountCents: 8000, reimburseStatus: 'pending', tags: ['t1'] }));
  s.transactions.push(txn({ amountCents: 300, reimburseStatus: 'none', tags: [] }));
  assert.strictEqual(C.groupByDay(s, 'b1', { reimburse: 'pending' })[0].items.length, 1);
  assert.strictEqual(C.groupByDay(s, 'b1', { tagId: 't1' })[0].items.length, 1);
  assert.strictEqual(C.groupByDay(s, 'b1', { max: 1000 })[0].items.length, 1);
});

console.log('\n[7] 格式化与边界');
test('9,999,999.99 分组正确', () => {
  assert.strictEqual(C.formatCents(999999999), '9,999,999.99');
});
test('负数金额带负号，且负号在货币符号之后由 UI 处理', () => {
  assert.strictEqual(C.formatCents(-8000), '-80.00');
});
test('0 显示 0.00', () => {
  assert.strictEqual(C.formatCents(0), '0.00');
});

console.log(`\n结果：${pass} 通过 / ${fail} 失败\n`);
if (fail > 0) process.exit(1);
