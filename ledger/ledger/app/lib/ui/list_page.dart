import 'package:flutter/material.dart';

import '../core/money.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../state/ledger_store.dart';
import 'detail_page.dart';
import 'widgets.dart';

class ListPage extends StatefulWidget {
  final LedgerStore store;
  const ListPage({super.key, required this.store});

  @override
  State<ListPage> createState() => _ListPageState();
}

class _ListPageState extends State<ListPage> {
  final Set<String> _sel = {};
  bool _selecting = false;
  String? _filterCat;
  String? _filterAcc;
  bool _reimburseOnly = false;
  String _query = '';

  LedgerStore get store => widget.store;

  List<Txn> get _visible {
    var l = store.liveTxns;
    if (_filterCat != null) l = l.where((t) => t.categoryId == _filterCat).toList();
    if (_filterAcc != null) l = l.where((t) => t.accountId == _filterAcc).toList();
    if (_reimburseOnly) l = l.where((t) => t.reimburseStatus != 'none').toList();
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      l = l.where((t) =>
          t.note.toLowerCase().contains(q) ||
          (store.categoryOf(t.categoryId)?.name ?? '').contains(_query) ||
          Money.format(t.amountCents).contains(q) ||
          t.tags.any((x) => x.contains(_query))).toList();
    }
    return l;
  }

  bool get _hasFilter => _filterCat != null || _filterAcc != null || _reimburseOnly;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final items = _visible;
    final rows = <Object>[];
    DateTime? lastDay;
    int daySpent = 0;
    int headerIdx = -1;
    for (final t in items) {
      final d = DateTime(t.occurredAt.year, t.occurredAt.month, t.occurredAt.day);
      if (lastDay == null || !_sameDay(d, lastDay!)) {
        headerIdx = rows.length;
        rows.add(_DayHeader(d, 0));
        lastDay = d;
        daySpent = 0;
      }
      daySpent += t.expenseDelta;
      if (headerIdx >= 0) rows[headerIdx] = _DayHeader(d, daySpent);
      rows.add(t);
    }

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
        child: Row(children: [
          Text(_selecting ? '已选 ${_sel.length} 笔' : '账', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: p.text)),
          const Spacer(),
          IconButton(onPressed: _showSearch, icon: const Icon(Icons.search, size: 20), tooltip: '搜索金额/备注/标签'),
          IconButton(
            onPressed: _showFilter,
            icon: Icon(Icons.filter_list, size: 20, color: _hasFilter ? p.primary : null),
            tooltip: '筛选',
          ),
          if (_selecting)
            IconButton(onPressed: () => setState(() { _sel.clear(); _selecting = false; }), icon: const Icon(Icons.close, size: 20), tooltip: '退出多选'),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Text(_monthLabel(), style: TextStyle(fontSize: 11, color: p.text3)),
          const Spacer(),
          if (_hasFilter) Pill('筛选中 · 清除', color: p.primary, bg: p.primarySoft, onTap: () => setState(() { _filterCat = null; _filterAcc = null; _reimburseOnly = false; })),
        ]),
      ),
      Expanded(
        child: items.isEmpty
            ? Center(child: EmptyState(title: _query.isEmpty && !_hasFilter ? '这个月还没有账' : '没有匹配的账', subtitle: '换个条件试试，或直接记一笔', action: _hasFilter ? '清除筛选' : null, onAction: () => setState(() { _filterCat = null; _filterAcc = null; _reimburseOnly = false; })))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                itemCount: rows.length,
                itemBuilder: (c, i) {
                  final r = rows[i];
                  if (r is _DayHeader) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Row(children: [
                        Text('${r.day.month}月${r.day.day}日 · ${_week(r.day)}', style: TextStyle(fontSize: 11, color: p.text3, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 8),
                        if (r.spent != 0) Text('支出 ${Money.format(r.spent)}', style: TextStyle(fontSize: 11, color: p.text3)),
                      ]),
                    );
                  }
                  final t = r as Txn;
                  final on = _sel.contains(t.id);
                  return Container(
                    decoration: on ? BoxDecoration(color: p.primarySoft, borderRadius: BorderRadius.circular(AppTheme.radiusTag)) : null,
                    child: Row(children: [
                      if (_selecting)
                        Checkbox(value: on, onChanged: (_) => _toggle(t.id), visualDensity: VisualDensity.compact),
                      Expanded(
                        child: TxnRow(
                          t: t,
                          catName: store.categoryOf(t.categoryId)?.name ?? '未分类',
                          catIcon: store.categoryOf(t.categoryId)?.icon ?? '📦',
                          catColor: store.categoryOf(t.categoryId)?.colorValue ?? 0xFF9E9E9E,
                          accountName: store.accountOf(t.accountId)?.name ?? '账户',
                          onTap: () {
                            if (_selecting) {
                              _toggle(t.id);
                            } else {
                              Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(store: store, txnId: t.id)));
                            }
                          },
                        ),
                      ),
                    ]),
                  );
                },
              ),
      ),
      if (_selecting && _sel.isNotEmpty) _BulkBar(
        store: store,
        count: _sel.length,
        onCategory: _bulkCategory,
        onAccount: _bulkAccount,
        onTag: _bulkTag,
        onDelete: _bulkDelete,
      ),
    ]);
  }

  bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  String _week(DateTime d) => const ['一', '二', '三', '四', '五', '六', '日'][d.weekday - 1];
  String _monthLabel() => '${DateTime.now().year} 年 ${DateTime.now().month} 月 · ${_visible.length} 笔';

  void _toggle(String id) {
    setState(() {
      _selecting = true;
      if (_sel.contains(id)) {
        _sel.remove(id);
      } else {
        _sel.add(id);
      }
      if (_sel.isEmpty) _selecting = false;
    });
  }

  Future<void> _showSearch() async {
    final ctrl = TextEditingController(text: _query);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Palette.of(context).card,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
        child: StatefulBuilder(builder: (c, setS) {
          final results = store.liveTxns.where((t) {
            final q = ctrl.text;
            if (q.isEmpty) return false;
            return t.note.contains(q) || Money.format(t.amountCents).contains(q) || t.tags.any((x) => x.contains(q)) || (store.categoryOf(t.categoryId)?.name ?? '').contains(q);
          }).take(20).toList();
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  onChanged: (_) => setS(() {}),
                  decoration: InputDecoration(hintText: '金额、备注、标签、分类、账户', prefixIcon: const Icon(Icons.search, size: 18), filled: true, fillColor: Palette.of(c).bg, border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusInput), borderSide: BorderSide(color: Palette.of(c).border))),
                ),
                const SizedBox(height: 8),
                if (ctrl.text.isNotEmpty && results.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('没有找到，试试更短的关键词')),
                ...results.map((t) => TxnRow(
                      t: t,
                      catName: store.categoryOf(t.categoryId)?.name ?? '',
                      catIcon: store.categoryOf(t.categoryId)?.icon ?? '📦',
                      catColor: store.categoryOf(t.categoryId)?.colorValue ?? 0xFF9E9E9E,
                      accountName: store.accountOf(t.accountId)?.name ?? '',
                      showDay: true,
                      onTap: () {
                        Navigator.pop(c);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => DetailPage(store: store, txnId: t.id)));
                      },
                    )),
              ]),
            ),
          );
        }),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _showFilter() async {
    final p = Palette.of(context);
    await showModalBottomSheet(
      context: context,
      backgroundColor: p.card,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('筛选', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Text('分类', style: TextStyle(fontSize: 11, color: p.text3)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: store.categories.where((x) => x.direction == 'expense').map((cat) => FilterChip(
                  label: Text('${cat.icon} ${cat.name}'),
                  selected: _filterCat == cat.id,
                  onSelected: (v) => setState(() => _filterCat = v ? cat.id : null),
                )).toList()),
            const SizedBox(height: 12),
            Text('账户', style: TextStyle(fontSize: 11, color: p.text3)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: store.accounts.map((a) => FilterChip(
                  label: Text(a.name),
                  selected: _filterAcc == a.id,
                  onSelected: (v) => setState(() => _filterAcc = v ? a.id : null),
                )).toList()),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _reimburseOnly,
              onChanged: (v) => setState(() => _reimburseOnly = v),
              title: Text('只看待报销', style: TextStyle(fontSize: 13, color: p.text)),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () {
                setState(() {});
                Navigator.pop(c);
              },
              child: const Text('应用筛选'),
            ),
          ]),
        ),
      ),
    );
    setState(() {});
  }

  Future<void> _bulkCategory() async {
    final cats = store.categories.where((c) => c.direction == 'expense').toList();
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Palette.of(context).card,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('批量改分类', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: cats.map((x) => ActionChip(label: Text('${x.icon} ${x.name}'), onPressed: () => Navigator.pop(c, x.id))).toList()),
          ]),
        ),
      ),
    );
    if (id != null) {
      await store.bulkSetCategory(_sel, id);
      if (mounted) _toast('已改 ${_sel.length} 笔分类 · 可在详情页再调');
    }
  }

  Future<void> _bulkAccount() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Palette.of(context).card,
      builder: (c) => SafeArea(child: ListView(shrinkWrap: true, children: store.accounts.map((a) => ListTile(title: Text(a.name), onTap: () => Navigator.pop(c, a.id))).toList())),
    );
    if (id != null) {
      await store.bulkSetAccount(_sel, id);
      if (mounted) _toast('已改 ${_sel.length} 笔账户');
    }
  }

  Future<void> _bulkTag() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('批量打标签'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: '例如：出差')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('打上')),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null) {
      await store.addTagTo(_sel, name);
      if (mounted) _toast('已给 ${_sel.length} 笔打上「$name」');
    }
  }

  Future<void> _bulkDelete() async {
    final n = _sel.length;
    if (n > 50) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text('删除 $n 笔？'),
          content: const Text('超过 50 笔，先确认一次。删除后可在一笔一笔的详情页恢复，或从备份恢复。建议先导出 CSV。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('不删')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('确认删除')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final ids = {..._sel};
    await store.bulkDelete(ids);
    setState(() { _sel.clear(); _selecting = false; });
    if (mounted) _toast('已删除 $n 笔 · 软删除，可恢复');
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 3)));
  }
}

class _DayHeader {
  final DateTime day;
  final int spent;
  _DayHeader(this.day, this.spent);
}

class _BulkBar extends StatelessWidget {
  final LedgerStore store;
  final int count;
  final VoidCallback onCategory, onAccount, onTag, onDelete;
  const _BulkBar({required this.store, required this.count, required this.onCategory, required this.onAccount, required this.onTag, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget act(IconData i, String label, VoidCallback f, {bool danger = false}) => Expanded(
          child: InkWell(
            onTap: f,
            child: SizedBox(
              height: 56,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(i, size: 20, color: danger ? p.accent : p.text2),
                const SizedBox(height: 2),
                Text(label, style: TextStyle(fontSize: 11, color: danger ? p.accent : p.text2)),
              ]),
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(color: p.card, border: Border(top: BorderSide(color: p.border))),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      child: Row(children: [
        act(Icons.category_outlined, '改分类', onCategory),
        act(Icons.account_balance_wallet_outlined, '改账户', onAccount),
        act(Icons.sell_outlined, '打标签', onTag),
        act(Icons.delete_outline, '删除', onDelete, danger: true),
      ]),
    );
  }
}

/// 待处理收件区（0.3）：四项全空整条不渲染；逐条处理，无「全部忽略」
Future<void> showInboxSheet(BuildContext context, LedgerStore store) async {
  final p = Palette.of(context);
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.card,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('待处理', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const Spacer(),
            Text('逐条处理，不支持全部忽略', style: TextStyle(fontSize: 11, color: p.text3)),
          ]),
          const SizedBox(height: 12),
          if (store.pendingItems.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('没有待处理的事')))
          else
            ...store.pendingItems.map((item) => ListTile(
                  leading: CatBadge(icon: '⏰', colorValue: p.primary.value, size: 32),
                  title: Text(item.type == 'recurring_due' ? '周期账单到期' : item.type == 'overdue_card' ? '信用卡已过还款日' : item.type == 'conflict' ? '同步冲突' : '待确认草稿'),
                  subtitle: Text('确认后才入账，确认前不计入本月剩余', style: TextStyle(fontSize: 11, color: p.text3)),
                  trailing: const Icon(Icons.chevron_right, size: 16),
                  onTap: () {},
                )),
        ]),
      ),
    ),
  );
}
