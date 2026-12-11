import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;

import '../core/money.dart';
import '../core/theme/app_theme.dart';
import '../state/ledger_store.dart';
import 'widgets.dart';

class ReportPage extends StatefulWidget {
  final LedgerStore store;
  const ReportPage({super.key, required this.store});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  LedgerStore get store => widget.store;

  Map<String, int> _byCat() {
    final m = <String, int>{};
    for (final t in store.liveTxns) {
      final d = t.expenseDelta;
      if (d == 0) continue;
      m[t.categoryId ?? 'none'] = (m[t.categoryId ?? 'none'] ?? 0) + d;
    }
    return m;
  }

  /// 上月同期支出，用于环比
  int _lastMonthSamePeriod() {
    final now = DateTime.now();
    final from = DateTime(now.year, now.month - 1, 1);
    final to = DateTime(now.year, now.month - 1, now.day + 1);
    return store.liveTxns
        .where((t) => t.bookId == store.activeBookId && t.type == 'expense' && !t.occurredAt.isBefore(from) && t.occurredAt.isBefore(to))
        .fold(0, (s, t) => s + t.expenseDelta);
  }

  List<double> _daily() {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month + 1, 0).day;
    final out = List<double>.filled(days, 0);
    for (final t in store.liveTxns) {
      if (t.occurredAt.year == now.year && t.occurredAt.month == now.month) {
        out[t.occurredAt.day - 1] += t.expenseDelta.toDouble();
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = store.summary;
    final byCat = _byCat();
    final now = DateTime.now();
    final total = byCat.values.where((v) => v > 0).fold(0, (a, b) => a + b);
    final entries = byCat.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final last = _lastMonthSamePeriod();
    final daily = _daily();
    final peak = daily.reduce((a, b) => a > b ? a : b);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Row(children: [
          Text('${now.year} 年 ${now.month} 月', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: p.text)),
          const Spacer(),
          Text('Web 端有全量交叉分析', style: TextStyle(fontSize: 11, color: p.text3)),
        ]),
        const SizedBox(height: 12),
        LCard(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(children: [
            Row(children: [
              _kpi(p, '收入', Money.format(s.monthIncome, symbol: true), p.income),
              _kpi(p, '支出', Money.format(s.monthSpent, symbol: true), p.text),
              _kpi(p, s.caliber == 'budget' ? '预算剩余' : '结余', Money.format(s.monthRemaining, symbol: true), s.monthNegative ? p.accent : p.primary),
            ]),
            const SizedBox(height: 12),
            Divider(height: 1, color: p.border),
            const SizedBox(height: 10),
            Row(children: [
              Icon(last == 0 ? Icons.remove : (s.monthSpent <= last ? Icons.trending_down : Icons.trending_up), size: 16, color: s.monthSpent <= last ? p.primary : p.accent),
              const SizedBox(width: 6),
              Text(
                last == 0
                    ? '上月同期没有可比数据'
                    : '较上月同期 ${s.monthSpent <= last ? '少花' : '多花'} ${Money.format((s.monthSpent - last).abs(), symbol: true)}（${((s.monthSpent - last).abs() * 100 / last).toStringAsFixed(0)}%）',
                style: TextStyle(fontSize: 11, color: p.text2),
              ),
            ]),
            if (s.todayRefund > 0) ...[
              const SizedBox(height: 6),
              Align(alignment: Alignment.centerLeft, child: Text('本月支出含退款冲减，退款按发生日入账，不追溯原月份', style: TextStyle(fontSize: 11, color: p.text3))),
            ],
          ]),
        ),
        const SizedBox(height: 20),
        SectionHeader('花在哪'),
        LCard(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: entries.isEmpty
              ? const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: Text('这个月还没有支出')))
              : Column(children: [
                  ...entries.take(8).map((e) {
                    final cat = store.categoryOf(e.key);
                    final ratio = total == 0 ? 0.0 : e.value / total;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Text(cat?.icon ?? '📦', style: const TextStyle(fontSize: 13)),
                          const SizedBox(width: 6),
                          Text(cat?.name ?? '未分类', style: TextStyle(fontSize: 13, color: p.text)),
                          const Spacer(),
                          Text('${(ratio * 100).toStringAsFixed(1)}%', style: TextStyle(fontSize: 11, color: p.text3)),
                          const SizedBox(width: 8),
                          NumText(Money.format(e.value), size: 13, weight: FontWeight.w500),
                        ]),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 3,
                            backgroundColor: p.track,
                            valueColor: AlwaysStoppedAnimation(Color(cat?.colorValue ?? 0xFF9E9E9E)),
                          ),
                        ),
                      ]),
                    );
                  }),
                  if (total > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Align(alignment: Alignment.centerLeft, child: Text('其中待报销 ${Money.format(store.liveTxns.where((t) => t.reimburseStatus == 'pending').fold(0, (a, t) => a + (t.expenseDelta > 0 ? t.expenseDelta : 0)), symbol: true)}', style: TextStyle(fontSize: 11, color: p.text3))),
                    ),
                ]),
        ),
        const SizedBox(height: 20),
        SectionHeader('每天'),
        LCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(children: [
            SizedBox(
              height: 96,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: daily.map((v) {
                final h = peak == 0 ? 0.0 : (v / peak) * 88;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Container(
                      height: h < 2 ? 2.0 : h,
                      decoration: BoxDecoration(
                        color: v == peak && v > 0 ? p.accent : p.primary.withOpacity(0.7),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                      ),
                    ),
                  ),
                );
              }).toList()),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Text('1 日', style: TextStyle(fontSize: 11, color: p.text3)),
              const Spacer(),
              Text('${daily.length} 日', style: TextStyle(fontSize: 11, color: p.text3)),
            ]),
          ]),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => _showShare(),
          icon: const Icon(Icons.ios_share, size: 18),
          label: const Text('生成分享卡'),
        ),
        const SizedBox(height: 6),
        Center(child: Text('默认不显示金额和账户名，只给比例与趋势', style: TextStyle(fontSize: 11, color: p.text3))),
      ],
    );
  }

  Widget _kpi(Palette p, String k, String v, Color c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: TextStyle(fontSize: 11, color: p.text3)),
          const SizedBox(height: 3),
          Text(v, maxLines: 1, style: TextStyle(fontSize: 17, height: 1.2, fontWeight: FontWeight.w600, color: c, letterSpacing: -0.3, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      );

  Future<void> _showShare() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Palette.of(context).card,
      builder: (_) => ShareSheet(store: store),
    );
  }
}

class ShareSheet extends StatefulWidget {
  final LedgerStore store;
  const ShareSheet({super.key, required this.store});

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  bool _showAmount = false; // 显式开关，默认关
  int _template = 0;

  static const _names = ['墨绿', '奶油', '夜黑', '珊瑚', '雾蓝', '沙岩'];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final s = widget.store.summary;
    final now = DateTime.now();
    final byCat = <String, int>{};
    for (final t in widget.store.liveTxns) {
      final d = t.expenseDelta;
      if (d > 0) byCat[t.categoryId ?? 'none'] = (byCat[t.categoryId ?? 'none'] ?? 0) + d;
    }
    final entries = byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final total = byCat.values.fold(0, (a, b) => a + b);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (c, scroll) => SafeArea(
        child: ListView(
          controller: scroll,
          padding: const EdgeInsets.all(16),
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 12),
            Row(children: [
              const Text('分享卡', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const Spacer(),
              IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close, size: 20)),
            ]),
            const SizedBox(height: 4),
            Text('默认隐藏绝对金额与账户名，只展示比例与趋势。开启「显示金额」才会带出数字。', style: TextStyle(fontSize: 11, color: p.text3)),
            const SizedBox(height: 12),
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 6,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (c, i) => ChoiceChip(
                  label: Text(_names[i], style: const TextStyle(fontSize: 12)),
                  selected: _template == i,
                  onSelected: (_) => setState(() => _template = i),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Text('显示金额', style: TextStyle(fontSize: 13, color: p.text)),
              const SizedBox(width: 6),
              Text('默认关', style: TextStyle(fontSize: 11, color: p.text3)),
              const Spacer(),
              Switch(value: _showAmount, onChanged: (v) => setState(() => _showAmount = v)),
            ]),
            const SizedBox(height: 8),
            AspectRatio(
              aspectRatio: 3 / 4,
              child: _ShareCard(
                template: _template,
                month: '${now.year}.${now.month.toString().padLeft(2, '0')}',
                total: total,
                entries: entries.take(3).map((e) {
                  final cat = widget.store.categoryOf(e.key);
                  return MapEntry(cat?.name ?? '未分类', total == 0 ? 0.0 : e.value / total);
                }).toList(),
                showAmount: _showAmount,
                daily: _daily(),
                bookLabel: widget.store.books.length > 1 ? '${widget.store.activeBook.name} · 家庭明细已隐藏' : '',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: () {
              Navigator.pop(c);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('分享卡已生成 · 长按保存到相册（M1 仅渲染）'), behavior: SnackBarBehavior.floating));
            }, icon: const Icon(Icons.download_outlined, size: 18), label: const Text('保存这张')),
            const SizedBox(height: 8),
            Center(child: Text('金额 ${Money.format(total, symbol: true)} · 仅本机可见', style: TextStyle(fontSize: 11, color: p.text3))),
          ],
        ),
      ),
    );
  }

  List<double> _daily() {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month + 1, 0).day;
    final out = List<double>.filled(days, 0);
    for (final t in widget.store.liveTxns) {
      if (t.occurredAt.year == now.year && t.occurredAt.month == now.month) out[t.occurredAt.day - 1] += t.expenseDelta.toDouble();
    }
    return out;
  }
}

class _ShareCard extends StatelessWidget {
  final int template;
  final String month;
  final int total;
  final List<MapEntry<String, double>> entries;
  final bool showAmount;
  final List<double> daily;
  final String bookLabel;
  const _ShareCard({required this.template, required this.month, required this.total, required this.entries, required this.showAmount, required this.daily, required this.bookLabel});

  static const _bg = [
    Color(0xFF1F6F5C), Color(0xFFFAF6EF), Color(0xFF121212),
    Color(0xFFFF6B4A), Color(0xFF4A6FA5), Color(0xFFC9C2B6),
  ];
  static const _fg = [
    Color(0xFFFAF6EF), Color(0xFF1A1A1A), Color(0xFFF2F2F2),
    Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF1A1A1A),
  ];

  @override
  Widget build(BuildContext context) {
    final bg = _bg[template];
    final fg = _fg[template];
    final peak = daily.isEmpty ? 0.0 : daily.reduce((a, b) => a > b ? a : b);
    return Container(
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Ledger', style: TextStyle(fontSize: 11, color: fg.withOpacity(0.6), letterSpacing: 1.2)),
          const Spacer(),
          Text(month, style: TextStyle(fontSize: 11, color: fg.withOpacity(0.6))),
        ]),
        const SizedBox(height: 18),
        Text('这个月，我的钱花在', style: TextStyle(fontSize: 15, color: fg.withOpacity(0.9), height: 1.4)),
        const SizedBox(height: 2),
        Text(showAmount ? '¥${Money.format(total, group: true)}' : '这些地方', style: TextStyle(fontSize: 26, height: 1.2, fontWeight: FontWeight.w600, color: fg, letterSpacing: -0.6)),
        const SizedBox(height: 16),
        ...entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(e.key, style: TextStyle(fontSize: 12, color: fg.withOpacity(0.9))),
                  const Spacer(),
                  Text('${(e.value * 100).toStringAsFixed(0)}%', style: TextStyle(fontSize: 12, color: fg.withOpacity(0.8), fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 3),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: e.value,
                    minHeight: 3,
                    backgroundColor: fg.withOpacity(0.16),
                    valueColor: AlwaysStoppedAnimation(fg.withOpacity(0.85)),
                  ),
                ),
              ]),
            )),
        const Spacer(),
        SizedBox(
          height: 40,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: daily.map((v) {
            final h = peak == 0 ? 0.0 : (v / peak) * 38;
            return Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: Container(height: h < 1 ? 1.0 : h, color: fg.withOpacity(0.28), margin: const EdgeInsets.only(right: 1))));
          }).toList()),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Text(bookLabel.isEmpty ? '不含金额与账户名' : bookLabel, style: TextStyle(fontSize: 10, color: fg.withOpacity(0.55))),
          const Spacer(),
          Text('3 秒一笔', style: TextStyle(fontSize: 10, color: fg.withOpacity(0.55))),
        ]),
      ]),
    );
  }
}
