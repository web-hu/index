import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;

import '../core/money.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../domain/summary.dart';
import '../state/ledger_store.dart';
import 'detail_page.dart';
import 'list_page.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  final LedgerStore store;
  final VoidCallback onOpenList;
  final VoidCallback onOpenReport;
  const HomePage({super.key, required this.store, required this.onOpenList, required this.onOpenReport});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _masked = false;

  LedgerStore get store => widget.store;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = store.summary;
    final a = store.allowance;

    if (store.loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (store.error != null) {
      return Center(child: EmptyState(title: store.error!, subtitle: '数据仍在本地，可重试', action: '重新读取', onAction: store.load));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _Header(store: store, masked: _masked, onToggleMask: () => setState(() => _masked = !_masked)),
        const SizedBox(height: 12),
        _TriCard(
          store: store,
          summary: s,
          masked: _masked,
          onOpenBalance: () => _showBalanceSheet(s),
          onOpenAllowance: () => _showAllowanceSheet(a),
        ),
        const SizedBox(height: 12),
        a.hasBudget ? _AllowanceCard(store: store, allowance: a, masked: _masked, onTap: () => _showAllowanceSheet(a)) : _NoBudgetCard(onTap: _showBudgetSheet),
        if (store.pendingItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          _PendingBar(store: store, onTap: () => showInboxSheet(context, store)),
        ],
        const SizedBox(height: 20),
        SectionHeader('最近', action: '查看全部', onAction: widget.onOpenList),
        LCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: store.recent(3).isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: EmptyState(title: '还没有记录，点中间 + 记第 1 笔', subtitle: '3 秒一笔，月底出一张能发的账单')),
                )
              : Column(children: [
                  ...store.recent(3).map((t) => TxnRow(
                        t: t,
                        catName: store.categoryOf(t.categoryId)?.name ?? '未分类',
                        catIcon: store.categoryOf(t.categoryId)?.icon ?? '📦',
                        catColor: store.categoryOf(t.categoryId)?.colorValue ?? 0xFF9E9E9E,
                        accountName: store.accountOf(t.accountId)?.name ?? '账户',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(store: store, txnId: t.id))),
                      )),
                  if (store.recent(3).length >= 3)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: widget.onOpenList, child: Text('查看全部 ${store.liveTxns.length} 笔', style: const TextStyle(fontSize: 13))),
                    ),
                ]),
        ),
        const SizedBox(height: 20),
        _StreakCard(store: store),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: widget.onOpenReport,
            child: Text('看这个月的报表 →', style: TextStyle(fontSize: 13, color: p.text2)),
          ),
        ),
      ],
    );
  }

  Future<void> _showBudgetSheet() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Palette.of(context).card,
      builder: (_) => BudgetSheet(store: store),
    );
  }

  Future<void> _showAllowanceSheet(Allowance a) async {
    final p = Palette.of(context);
    await showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('今日额度', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 14),
            _kv(c, '月预算', Money.format(a.budgetCents ?? 0, symbol: true)),
            _kv(c, '本月已花', Money.format(a.spent, symbol: true)),
            _kv(c, '预算剩余', Money.format(a.remaining, symbol: true)),
            _kv(c, '剩余天数（含今天）', '${a.daysLeft} 天'),
            const Divider(height: 24),
            Row(children: [
              Text('今日可花', style: TextStyle(fontSize: 13, color: p.text2)),
              const Spacer(),
              NumText(Money.format(a.perDay, symbol: true), size: 24, color: a.state == 'over' ? p.accent : p.primary),
            ]),
            const SizedBox(height: 8),
            Text('月预算剩余 ÷ 剩余天数，四舍五入到分；超支时显示 0。额度 sheet 内不含编辑入口。', style: TextStyle(fontSize: 11, color: p.text3)),
          ]),
        ),
      ),
    );
  }

  Widget _kv(BuildContext c, String k, String v) {
    final p = Palette.of(c);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Text(k, style: TextStyle(fontSize: 13, color: p.text2)),
        const Spacer(),
        NumText(v, size: 13, color: p.text, weight: FontWeight.w500),
      ]),
    );
  }

  Future<void> _showBalanceSheet(Summary s) async {
    final p = Palette.of(context);
    await showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('可用余额', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('含全部账本', style: TextStyle(fontSize: 11, color: p.text3)),
            const SizedBox(height: 14),
            _kv(c, '可用余额', Money.format(s.available, symbol: true)),
            _kv(c, '本期应还', Money.format(s.creditDue, symbol: true)),
            _kv(c, '净资产（含投资与负债）', Money.format(s.netWorth, symbol: true)),
            const SizedBox(height: 10),
            Text(
              '可用余额 = 现金 + 储蓄 + 支付宝/微信 − 本期应还。信用卡为负余额，计入可用余额；投资只进净资产，不进可用余额。'
              '${s.hasCredit ? '' : ' 当前没有信用卡，本期应还 = 0。'}${s.hasInvest ? '' : ' 可添加投资账户。'}',
              style: TextStyle(fontSize: 11, height: 1.6, color: p.text3),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final LedgerStore store;
  final bool masked;
  final VoidCallback onToggleMask;
  const _Header({required this.store, required this.masked, required this.onToggleMask});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Row(children: [
      PopupMenuButton<String>(
        onSelected: store.switchBook,
        itemBuilder: (c) => store.books.map((b) => PopupMenuItem(value: b.id, child: Row(children: [
          if (b.id == store.activeBookId) Icon(Icons.check, size: 16, color: p.primary) else const SizedBox(width: 16),
          const SizedBox(width: 8),
          Text(b.name),
        ]))).toList(),
        child: Row(children: [
          Text(store.activeBook.name, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
          const SizedBox(width: 2),
          Icon(Icons.keyboard_arrow_down, size: 20, color: p.text2),
        ]),
      ),
      const Spacer(),
      IconButton(
        onPressed: onToggleMask,
        icon: Icon(masked ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: p.text3),
        tooltip: '金额一键模糊',
      ),
      IconButton(
        onPressed: () {
          final next = store.themeMode == ThemeMode.light
              ? ThemeMode.dark
              : store.themeMode == ThemeMode.dark
                  ? ThemeMode.system
                  : ThemeMode.light;
          store.setTheme(next);
        },
        icon: Icon(
          store.themeMode == ThemeMode.dark ? Icons.dark_mode : (store.themeMode == ThemeMode.light ? Icons.light_mode : Icons.brightness_auto),
          size: 20,
          color: p.text3,
        ),
        tooltip: '深浅色',
      ),
    ]);
  }
}

class _TriCard extends StatelessWidget {
  final LedgerStore store;
  final Summary s;
  final bool masked;
  final VoidCallback onOpenBalance;
  final VoidCallback onOpenAllowance;
  const _TriCard({required this.store, required this.s, required this.masked, required this.onOpenBalance, required this.onOpenAllowance});

  String m(int cents) => masked ? '••••' : Money.format(cents, symbol: true);

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final todayColor = s.todayRefund > 0 ? p.income : p.text;
    return LCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(s.bookLabel, style: TextStyle(fontSize: 11, color: p.text3)),
          const Spacer(),
          Text('今天 ${s.todayCount} 笔', style: TextStyle(fontSize: 11, color: p.text3)),
        ]),
        const SizedBox(height: 6),
        Text('今天花了多少', style: TextStyle(fontSize: 13, color: p.text2)),
        const SizedBox(height: 2),
        Text(
          s.todayNet == 0 ? (masked ? m(0) : '0.00') : m(s.todayNet),
          maxLines: 1,
          style: TextStyle(
            fontSize: Money.fit(s.todayNet, 34), height: 1.12, fontWeight: FontWeight.w600,
            color: todayColor, letterSpacing: -0.8, fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          s.todayCount == 0
              ? '还没花'
              : (s.todayRefund > 0 ? '支出 ${Money.format(s.todaySpent, symbol: true)}　退款 −${Money.format(s.todayRefund, symbol: true)}' : '已记 ${s.todayCount} 笔，可继续'),
          style: TextStyle(fontSize: 11, color: p.text3),
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: p.border),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: InkWell(
              onTap: onOpenAllowance,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('本月还剩多少', style: TextStyle(fontSize: 11, color: p.text3)),
                const SizedBox(height: 3),
                Text(
                  m(s.monthRemaining),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: Money.fit(s.monthRemaining, 20), height: 1.2, fontWeight: FontWeight.w600,
                    color: s.monthNegative ? p.accent : p.text, letterSpacing: -0.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(s.monthNegative ? '超支 ${Money.format(-s.monthRemaining, symbol: true)}' : s.monthLabel, style: TextStyle(fontSize: 11, color: s.monthNegative ? p.accent : p.text3)),
              ]),
            ),
          ),
          Container(width: 1, height: 44, color: p.border, margin: const EdgeInsets.symmetric(horizontal: 12)),
          Expanded(
            child: InkWell(
              onTap: onOpenBalance,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('可用余额', style: TextStyle(fontSize: 11, color: p.text3)),
                const SizedBox(height: 3),
                Text(
                  m(s.available),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: Money.fit(s.available, 20), height: 1.2, fontWeight: FontWeight.w600,
                    color: s.available < 0 ? p.accent : p.text, letterSpacing: -0.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text('含全部账本', style: TextStyle(fontSize: 11, color: p.text3)),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _AllowanceCard extends StatelessWidget {
  final LedgerStore store;
  final Allowance a;
  final bool masked;
  final VoidCallback onTap;
  const _AllowanceCard({required this.store, required this.a, required this.masked, required this.onTap});

  Color color(Palette p) => switch (a.state) {
        'over' => p.danger,
        'alert' => p.accent,
        'watch' => p.warning,
        _ => p.primary,
      };

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = color(p);
    return LCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('今日可花', style: TextStyle(fontSize: 13, color: p.text2)),
              const SizedBox(width: 6),
              if (a.state == 'over') Pill('已超支', color: p.accent, bg: p.accentSoft),
              if (a.state == 'alert') Pill('接近上限', color: p.accent, bg: p.accentSoft),
              if (a.state == 'watch') Pill('过半', color: p.warning, bg: p.warning.withOpacity(0.1)),
            ]),
            const SizedBox(height: 4),
            Text(
              masked ? '••••' : Money.format(a.perDay, symbol: true),
              style: TextStyle(fontSize: 24, height: 1.2, fontWeight: FontWeight.w600, color: c, letterSpacing: -0.4, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            const SizedBox(height: 4),
            Text(
              a.state == 'over'
                  ? '本月已花 ${Money.format(a.spent, symbol: true)}，超预算 ${Money.format(-a.remaining, symbol: true)}'
                  : '日均 ${Money.format((a.budgetCents ?? 0) ~/ DateTime.now().day, symbol: true)} · 还剩 ${a.daysLeft} 天',
              style: TextStyle(fontSize: 11, color: p.text3),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        ProgressRing(
          value: a.spentRatio,
          color: c,
          size: 68,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            NumText('${(a.spentRatio * 100).round()}%', size: 15, color: c),
            Text('已花', style: TextStyle(fontSize: 9, color: p.text3)),
          ]),
        ),
      ]),
    );
  }
}

class _NoBudgetCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NoBudgetCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(12)),
          child: Icon(Icons.track_changes, size: 20, color: p.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('设个本月预算', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
            const SizedBox(height: 2),
            Text('设了才知道今天还能花多少', style: TextStyle(fontSize: 11, color: p.text3)),
          ]),
        ),
        Icon(Icons.chevron_right, size: 18, color: p.text3),
      ]),
    );
  }
}

class _PendingBar extends StatelessWidget {
  final LedgerStore store;
  final VoidCallback onTap;
  const _PendingBar({required this.store, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final n = store.pendingItems.length;
    return LCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        Icon(Icons.inbox_outlined, size: 18, color: p.accent),
        const SizedBox(width: 8),
        Expanded(child: Text('待处理 $n 项', style: TextStyle(fontSize: 13, color: p.text, fontWeight: FontWeight.w500))),
        Text('逐条处理', style: TextStyle(fontSize: 11, color: p.text3)),
        Icon(Icons.chevron_right, size: 16, color: p.text3),
      ]),
    );
  }
}

class _StreakCard extends StatelessWidget {
  final LedgerStore store;
  const _StreakCard({required this.store});

  int _streak() {
    final days = store.liveTxns.map((t) => DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day)).toSet();
    var d = DateTime.now();
    var n = 0;
    // 今天还没记不算断
    if (!days.contains(DateTime(d.year, d.month, d.day))) d = d.subtract(const Duration(days: 1));
    while (days.contains(DateTime(d.year, d.month, d.day))) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = store.summary;
    return LCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(children: [
        Icon(Icons.local_fire_department_outlined, size: 18, color: p.primary),
        const SizedBox(width: 8),
        Text('连续 ${_streak()} 天', style: TextStyle(fontSize: 13, color: p.text, fontWeight: FontWeight.w500)),
        const SizedBox(width: 12),
        Text('本月 ${s.monthCount} 笔', style: TextStyle(fontSize: 11, color: p.text3)),
        const Spacer(),
        Text('坚持就会有月报', style: TextStyle(fontSize: 11, color: p.text3)),
      ]),
    );
  }
}

/// 未设预算时唯一的编辑入口（5.1）
class BudgetSheet extends StatefulWidget {
  final LedgerStore store;
  const BudgetSheet({super.key, required this.store});

  @override
  State<BudgetSheet> createState() => _BudgetSheetState();
}

class _BudgetSheetState extends State<BudgetSheet> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final cents = Money.parse(_ctrl.text);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('设本月预算', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('只影响「本月还剩多少」的口径，不改任何历史数据', style: TextStyle(fontSize: 11, color: p.text3)),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixText: '¥ ',
                hintText: '4000',
                filled: true,
                fillColor: p.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusInput), borderSide: BorderSide(color: p.border)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusInput), borderSide: BorderSide(color: p.border)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusInput), borderSide: BorderSide(color: p.primary)),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [2000, 3000, 4000, 6000].map((v) => ActionChip(
                  label: Text('$v'),
                  onPressed: () => setState(() => _ctrl.text = '$v'),
                )).toList()),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: cents <= 0
                  ? null
                  : () async {
                      await widget.store.setBudget(cents);
                      if (context.mounted) Navigator.pop(context);
                    },
              child: Text(cents <= 0 ? '输入金额' : '设为 ${Money.format(cents, symbol: true)}'),
            ),
          ]),
        ),
      ),
    );
  }
}
