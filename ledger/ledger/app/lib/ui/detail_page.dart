import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;

import '../core/money.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../state/ledger_store.dart';
import 'widgets.dart';

class DetailPage extends StatelessWidget {
  final LedgerStore store;
  final String txnId;
  const DetailPage({super.key, required this.store, required this.txnId});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final t = store.txns.firstWhere((x) => x.id == txnId);
        final p = Palette.of(context);
        final cat = store.categoryOf(t.categoryId);
        final acc = store.accountOf(t.accountId);
        final deleted = !t.isLive;

        return Scaffold(
          appBar: AppBar(
            title: const Text('明细'),
            actions: [
              IconButton(
                tooltip: '编辑',
                onPressed: deleted ? null : () => _edit(context, t),
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (deleted)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(AppTheme.radiusTag)),
                  child: Row(children: [
                    Icon(Icons.info_outline, size: 16, color: p.accent),
                    const SizedBox(width: 8),
                    const Expanded(child: Text('已删除，可恢复', style: TextStyle(fontSize: 13))),
                    TextButton(onPressed: () => store.restoreTxn(t.id), child: const Text('恢复')),
                  ]),
                ),
              LCard(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.type == 'income' ? '收入' : t.type == 'transfer' ? '转账' : (t.isRefund ? '退款（冲减原单）' : '支出'), style: TextStyle(fontSize: 11, color: p.text3)),
                  const SizedBox(height: 4),
                  Text(
                    '${t.type == 'income' || t.isRefund ? '+' : '−'}${Money.format(t.amountCents, symbol: true)}',
                    style: TextStyle(
                      fontSize: Money.fit(t.amountCents, 34), height: 1.15, fontWeight: FontWeight.w600,
                      color: t.type == 'income' || t.isRefund ? p.income : p.text,
                      letterSpacing: -0.8, fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    CatBadge(icon: cat?.icon ?? '📦', colorValue: cat?.colorValue ?? 0xFF9E9E9E, size: 28),
                    const SizedBox(width: 8),
                    Text(cat?.name ?? '未分类', style: TextStyle(fontSize: 13, color: p.text2)),
                    if (t.isAuto) ...[const SizedBox(width: 6), Pill('自动入账', color: p.primary, bg: p.primarySoft)],
                    if (t.status == 'pending') ...[const SizedBox(width: 6), Pill('待提交', color: p.text3, bg: p.bg)],
                  ]),
                ]),
              ),
              const SizedBox(height: 12),
              LCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  _row(p, '账户', acc?.name ?? '—'),
                  _row(p, '时间', '${t.occurredAt.year}-${t.occurredAt.month.toString().padLeft(2, '0')}-${t.occurredAt.day.toString().padLeft(2, '0')} ${t.occurredAt.hour.toString().padLeft(2, '0')}:${t.occurredAt.minute.toString().padLeft(2, '0')}'),
                  _row(p, '备注', t.note.isEmpty ? '—' : t.note),
                  _row(p, '账本', store.activeBook.name),
                  if (t.tags.isNotEmpty) _row(p, '标签', t.tags.join('、')),
                  if (t.parentTxnId != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(children: [
                        Text('关联原单', style: TextStyle(fontSize: 13, color: p.text3)),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            final pid = t.parentTxnId!;
                            if (store.txns.any((x) => x.id == pid)) {
                              Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => DetailPage(store: store, txnId: pid)));
                            }
                          },
                          child: const Text('查看原单'),
                        ),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              // 报销：只是标记，不影响任何统计口径
              LCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(children: [
                  Icon(Icons.receipt_outlined, size: 18, color: p.text2),
                  const SizedBox(width: 8),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('可报销', style: TextStyle(fontSize: 13, color: p.text)),
                    Text('仅作标记，不改统计口径', style: TextStyle(fontSize: 11, color: p.text3)),
                  ])),
                  DropdownButton<String>(
                    value: t.reimburseStatus,
                    underline: const SizedBox(),
                    items: const [
                      DropdownMenuItem(value: 'none', child: Text('不报销', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'pending', child: Text('待报销', style: TextStyle(fontSize: 13))),
                      DropdownMenuItem(value: 'done', child: Text('已报销', style: TextStyle(fontSize: 13))),
                    ],
                    onChanged: deleted ? null : (v) {
                      if (v == null) return;
                      store.toggleReimburseTo(t.id, v);
                    },
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              // 四处动作的收口：编辑 / 退款 / 标签 / 删除
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: deleted ? null : () => _edit(context, t), icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('编辑'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: deleted || t.type != 'expense' || t.isRefund ? null : () => _refund(context, t), icon: const Icon(Icons.undo, size: 16), label: const Text('退款'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: deleted ? null : () => _tag(context, t), icon: const Icon(Icons.sell_outlined, size: 16), label: const Text('标签'))),
              ]),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: deleted ? null : () => _delete(context, t),
                icon: Icon(Icons.delete_outline, size: 16, color: p.accent),
                label: Text('删除这笔', style: TextStyle(color: p.accent)),
              ),
              const SizedBox(height: 8),
              Center(child: Text('删除是软删除，之后可在列表或备份里恢复', style: TextStyle(fontSize: 11, color: p.text3))),
            ],
          ),
        );
      },
    );
  }

  Widget _row(Palette p, String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 64, child: Text(k, style: TextStyle(fontSize: 13, color: p.text3))),
        Expanded(child: Text(v, style: TextStyle(fontSize: 13, color: p.text))),
      ]),
    );
  }

  Future<void> _edit(BuildContext context, Txn t) async {
    final amountCtrl = TextEditingController(text: Money.format(t.amountCents, group: false, symbol: false));
    final noteCtrl = TextEditingController(text: t.note);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('编辑'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: amountCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '金额')),
          TextField(controller: noteCtrl, maxLength: 200, decoration: const InputDecoration(labelText: '备注')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('保存')),
        ],
      ),
    );
    if (ok == true) {
      final cents = Money.parse(amountCtrl.text);
      if (cents > 0) {
        await store.replaceTxn(t.copyWith(amountCents: cents, note: noteCtrl.text, version: t.version + 1));
      }
    }
    amountCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _refund(BuildContext context, Txn t) async {
    final p = Palette.of(context);
    final refunded = store.txns.where((x) => x.parentTxnId == t.id && x.isRefund && x.isLive).fold(0, (s, x) => s + x.amountCents);
    final ctrl = TextEditingController(text: Money.format((t.amountCents - refunded).clamp(0, t.amountCents) as int, group: false, symbol: false));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('这笔有退款'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('原单 ${Money.format(t.amountCents, symbol: true)}，已退 ${Money.format(refunded, symbol: true)}。退款冲减原单分类，按发生日入账。', style: TextStyle(fontSize: 11, color: p.text3)),
          const SizedBox(height: 8),
          TextField(controller: ctrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: '退款金额', prefixText: '¥ ')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('确认退款')),
        ],
      ),
    );
    if (ok == true) {
      final cents = Money.parse(ctrl.text);
      if (cents > 0) await store.addRefund(parentId: t.id, cents: cents);
    }
    ctrl.dispose();
  }

  Future<void> _tag(BuildContext context, Txn t) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('打标签'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (t.tags.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Wrap(spacing: 4, children: t.tags.map((x) => Chip(label: Text(x), visualDensity: VisualDensity.compact)).toList())),
          TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(hintText: '例如：出差、装修')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('打上')),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null) await store.addTagTo({t.id}, name);
  }

  Future<void> _delete(BuildContext context, Txn t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('删除这笔？'),
        content: const Text('删除后可从列表「已删除」恢复，或从最近备份恢复。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('删除')),
        ],
      ),
    );
    if (ok == true) await store.deleteTxn(t.id);
  }
}
