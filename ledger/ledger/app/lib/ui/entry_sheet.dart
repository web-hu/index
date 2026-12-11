import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;
import '../core/ext.dart';

import '../core/money.dart';
import '../core/theme/app_theme.dart';
import '../data/models.dart';
import '../state/ledger_store.dart';
import 'widgets.dart';

Future<void> showEntrySheet(BuildContext context, LedgerStore store) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.28),
    builder: (_) => EntrySheet(store: store),
  );
}

/// 记账面板：单层 sheet，无二级页。金额键盘默认聚焦，数字区 ≥ 50% 高。
class EntrySheet extends StatefulWidget {
  final LedgerStore store;
  const EntrySheet({super.key, required this.store});

  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  String _amt = '';
  String? _cat;
  String _acc = '';
  String? _toAcc;
  String _note = '';
  String _type = 'expense';
  bool _adv = false;
  String _timeLabel = '现在';

  LedgerStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    final accounts = store.accounts;
    _acc = accounts.where((a) => a.type == 'alipay').firstOrNullX?.id ?? (accounts.isEmpty ? '' : accounts.first.id);
    _toAcc = accounts.where((a) => a.id != _acc).firstOrNullX?.id;
    _cat = _predict().firstOrNullX?.id ?? _recentCats().firstOrNullX?.id;
  }

  /// 最近 6 个分类
  List<Category> _recentCats() {
    final ids = <String>[];
    for (final t in store.txns) {
      if (t.categoryId != null && t.type == 'expense' && !ids.contains(t.categoryId)) ids.add(t.categoryId!);
      if (ids.length >= 6) break;
    }
    final list = ids.map((id) => store.categoryOf(id)).whereType<Category>().toList();
    if (list.length < 6) {
      for (final c in store.categories.where((c) => c.direction == 'expense')) {
        if (!list.any((x) => x.id == c.id)) list.add(c);
        if (list.length >= 6) break;
      }
    }
    return list;
  }

  /// 智能预测 2 个：按备注关键词 + 时段
  List<Category> _predict() {
    final out = <String>[];
    final hour = DateTime.now().hour;
    final note = _note;
    void add(String id) {
      if (!out.contains(id) && store.categoryOf(id) != null) out.add(id);
    }

    if (note.contains('地铁') || note.contains('打车') || note.contains('公交')) add('c_transport');
    if (note.contains('咖啡') || note.contains('拿铁') || note.contains('美式')) add('c_coffee');
    if (note.contains('饭') || note.contains('外卖') || note.contains('餐')) add('c_food');
    if (note.contains('房租') || note.contains('水电')) add('c_home');
    if (out.length < 2) {
      if (hour >= 6 && hour < 10) add('c_coffee');
      if (hour >= 11 && hour < 14) add('c_food');
      if (hour >= 17 && hour < 21) add('c_food');
      if (hour >= 21 || hour < 6) add('c_fun');
    }
    if (out.length < 2) add('c_food');
    if (out.length < 2) add('c_transport');
    return out.take(2).map(store.categoryOf).whereType<Category>().toList();
  }

  void _tapKey(String k) {
    setState(() {
      if (k == 'CLEAR_ALL') {
        _amt = '';
        return;
      }
      if (k == '⌫') {
        if (_amt.isNotEmpty) {
          if (_amt.endsWith('.') && _amt.length == 2) {
            _amt = '';
          } else {
            _amt = _amt.substring(0, _amt.length - 1);
          }
        }
        return;
      }
      if (k == '.') {
        if (_amt.contains('.')) return;
        _amt = _amt.isEmpty ? '0.' : '$_amt.';
        return;
      }
      if (_amt.contains('.')) {
        final dec = _amt.split('.')[1];
        if (dec.length >= 2) return;
        if (dec.isEmpty && k == '00') return;
      } else {
        final intPart = _amt.isEmpty ? '0' : _amt;
        if (intPart.replaceAll('.', '').length >= 7) return;
        if (_amt == '0') _amt = '';
      }
      _amt += k;
    });
  }

  int get _cents => Money.parse(_amt);
  bool get _canSave => _cents > 0 && _acc.isNotEmpty && (_type == 'transfer' ? _toAcc != null : _cat != null);

  Future<void> _save() async {
    if (!_canSave) return;
    await store.addTransaction(
      amountCents: _cents,
      categoryId: _cat ?? '',
      accountId: _acc,
      type: _type,
      note: _note,
      toAccountId: _type == 'transfer' ? _toAcc : null,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final h = MediaQuery.of(context).size.height;
    final wantDir = _type == 'income' ? 'income' : 'expense';
    final merged = <Category>[];
    for (final c in [...(_type == 'income' ? <Category>[] : _recentCats()), ..._predict(), ...store.categories.where((c) => c.direction == wantDir)]) {
      if (!merged.any((x) => x.id == c.id)) merged.add(c);
    }

    return Container(
      constraints: BoxConstraints(maxHeight: h * 0.94),
      decoration: BoxDecoration(color: p.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      child: SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 8),
          Container(width: 36, height: 4, decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(2))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(children: [
              Text('记一笔', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: p.text)),
              const Spacer(),
              _TypeTabs(value: _type, onChanged: (v) => setState(() {
                _type = v;
                final wantDir = v == 'income' ? 'income' : 'expense';
                if (store.categoryOf(_cat)?.direction != wantDir) {
                  _cat = store.categories.where((c) => c.direction == wantDir).firstOrNullX?.id;
                }
              })),
              IconButton(
                onPressed: () => setState(() => _adv = !_adv),
                icon: Icon(_adv ? Icons.keyboard_arrow_down : Icons.tune, size: 20, color: p.text3),
                tooltip: _adv ? '收起' : '更多',
              ),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (store.templates.isNotEmpty) _Templates(store: store, onPick: (tpl) {
                  setState(() {
                    if (tpl.amountCents != null) _amt = Money.format(tpl.amountCents!, symbol: false).replaceAll(',', '');
                    if (tpl.categoryId != null) _cat = tpl.categoryId;
                    if (tpl.accountId != null) _acc = tpl.accountId!;
                    _note = tpl.note ?? '';
                  });
                }),
                const SizedBox(height: 8),
                // 金额：右对齐大数字，等宽
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('¥', style: TextStyle(fontSize: 22, color: p.text3, height: 1.3)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      _amt.isEmpty ? '0' : _amt,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      style: TextStyle(fontSize: 34, height: 1.15, fontWeight: FontWeight.w600, color: _type == 'income' ? p.income : p.text, fontFeatures: const [FontFeature.tabularFigures()], letterSpacing: -0.8),
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 6, runSpacing: 6, children: merged.take(12).map((c) {
                  final on = c.id == _cat;
                  return InkWell(
                    onTap: () => setState(() => _cat = c.id),
                    borderRadius: BorderRadius.circular(AppTheme.radiusTag),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: on ? p.primarySoft : p.bg,
                        borderRadius: BorderRadius.circular(AppTheme.radiusTag),
                        border: Border.all(color: on ? p.primary : Colors.transparent),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(c.icon, style: const TextStyle(fontSize: 14, height: 1)),
                        const SizedBox(width: 4),
                        Text(c.name, style: TextStyle(fontSize: 13, color: on ? p.primary : p.text2, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                      ]),
                    ),
                  );
                }).toList()),
                const SizedBox(height: 10),
                // 高级字段：默认折叠，展开不新开页面
                Row(children: [
                  _FieldChip(icon: Icons.account_balance_wallet_outlined, label: store.accountOf(_acc)?.name ?? '选择账户', onTap: _pickAccount),
                  const SizedBox(width: 8),
                  _FieldChip(icon: Icons.edit_note, label: _note.isEmpty ? '备注' : _note, onTap: _editNote),
                  const SizedBox(width: 8),
                  if (_adv)
                    _FieldChip(icon: Icons.schedule, label: _timeLabel, onTap: _pickTime),
                ]),
                if (_type == 'transfer')
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _FieldChip(icon: Icons.swap_horiz, label: '转入：${store.accountOf(_toAcc)?.name ?? '未选择'}', onTap: _pickToAccount),
                  ),
                if (_catNamePredicted)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Icon(Icons.auto_awesome, size: 14, color: p.text3),
                      const SizedBox(width: 4),
                      Text('智能预测「${store.categoryOf(_cat)?.name}」，不对可在撤销条上改', style: TextStyle(fontSize: 11, color: p.text3)),
                    ]),
                  ),
                const SizedBox(height: 8),
              ]),
            ),
          ),
          _Keypad(onTap: _tapKey, canSave: _canSave, onSave: _save),
        ]),
      ),
    );
  }

  bool get _catNamePredicted => _predict().any((c) => c.id == _cat);

  Future<void> _pickAccount() async {
    final acc = await showModalBottomSheet<Account>(
      context: context,
      backgroundColor: Palette.of(context).card,
      builder: (c) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('选择账户', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
        ...store.accounts.map((a) => ListTile(
              leading: CatBadge(icon: a.type == 'credit' ? '💳' : a.type == 'cash' ? '👛' : a.type == 'invest' ? '📈' : '🏦', colorValue: Palette.of(c).primary.value, size: 32),
              title: Text(a.name),
              trailing: Text(Money.format(a.currentBalanceCents, symbol: true), style: TextStyle(fontSize: 13, color: Palette.of(c).text3)),
              onTap: () => Navigator.pop(c, a),
            )),
      ])),
    );
    if (acc != null) setState(() { _acc = acc.id; if (_toAcc == acc.id) _toAcc = store.accounts.where((x) => x.id != acc.id).firstOrNullX?.id; });
  }

  Future<void> _pickToAccount() async {
    final acc = await showModalBottomSheet<Account>(
      context: context,
      backgroundColor: Palette.of(context).card,
      builder: (c) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('转入账户', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
        ...store.accounts.where((a) => a.id != _acc).map((a) => ListTile(title: Text(a.name), onTap: () => Navigator.pop(c, a))),
      ])),
    );
    if (acc != null) setState(() => _toAcc = acc.id);
  }

  Future<void> _editNote() async {
    final ctrl = TextEditingController(text: _note);
    final v = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('备注'),
        content: TextField(controller: ctrl, autofocus: true, maxLength: 200, decoration: const InputDecoration(hintText: '比如：和同事吃午饭')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('确定')),
        ],
      ),
    );
    if (v != null) setState(() => _note = v);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    if (t != null) setState(() => _timeLabel = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
  }
}

class _TypeTabs extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _TypeTabs({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget t(String v, String label) {
      final on = value == v;
      return InkWell(
        onTap: () => onChanged(v),
        borderRadius: BorderRadius.circular(AppTheme.radiusTag),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: on ? p.primarySoft : Colors.transparent, borderRadius: BorderRadius.circular(AppTheme.radiusTag)),
          child: Text(label, style: TextStyle(fontSize: 13, color: on ? p.primary : p.text3, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
        ),
      );
    }

    return Row(mainAxisSize: MainAxisSize.min, children: [t('expense', '支出'), t('income', '收入'), t('transfer', '转账')]);
  }
}

class _Templates extends StatelessWidget {
  final LedgerStore store;
  final ValueChanged<Template> onPick;
  const _Templates({required this.store, required this.onPick});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: store.templates.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (c, i) {
          final t = store.templates[i];
          return InkWell(
            onTap: () => onPick(t),
            borderRadius: BorderRadius.circular(AppTheme.radiusTag),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppTheme.radiusTag), border: Border.all(color: p.border)),
              child: Row(children: [
                Icon(Icons.bolt, size: 12, color: p.primary),
                const SizedBox(width: 4),
                Text(t.name, style: TextStyle(fontSize: 12, color: p.text2)),
                if (t.amountCents != null) ...[
                  const SizedBox(width: 4),
                  Text(Money.format(t.amountCents!, symbol: false), style: TextStyle(fontSize: 12, color: p.text3)),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _FieldChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _FieldChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusTag),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(AppTheme.radiusTag)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: p.text3),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 96),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.text2)),
          ),
        ]),
      ),
    );
  }
}

class _Keypad extends StatelessWidget {
  final void Function(String) onTap;
  final bool canSave;
  final VoidCallback onSave;
  const _Keypad({required this.onTap, required this.canSave, required this.onSave});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget key(String label, {IconData? icon, VoidCallback? onLong}) {
      return Expanded(
        child: SizedBox(
          height: 52,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onTap(label),
              onLongPress: onLong,
              child: Center(
                child: icon != null
                    ? Icon(icon, size: 20, color: p.text2)
                    : Text(label, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.border))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(children: [
            Row(children: [key('1'), key('2'), key('3')]),
            Row(children: [key('4'), key('5'), key('6')]),
            Row(children: [key('7'), key('8'), key('9')]),
            Row(children: [key('.'), key('0'), key('00')]),
          ]),
        ),
        SizedBox(
          width: 84,
          child: Column(children: [
            SizedBox(
              height: 52,
              child: InkWell(
                onTap: () => onTap('⌫'),
                onLongPress: () {
                  // 长按清空
                  onTap('CLEAR_ALL');
                },
                child: Center(child: Icon(Icons.backspace_outlined, size: 20, color: p.text2)),
              ),
            ),
            SizedBox(
              height: 156,
              width: 84,
              child: Padding(
                padding: const EdgeInsets.only(left: 8, bottom: 4),
                child: FilledButton(
                  onPressed: canSave ? onSave : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: canSave ? p.primary : p.track,
                    foregroundColor: canSave ? Colors.white : p.text3,
                    minimumSize: const Size.fromHeight(148),
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
                  ),
                  child: const Text('保存', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// 撤销条上的「改分类」：就地一层 sheet，不进第二屏
Future<void> showCategoryFixSheet(BuildContext context, LedgerStore store) async {
  final p = Palette.of(context);
  await showModalBottomSheet(
    context: context,
    backgroundColor: p.card,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('改到哪个分类？', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: store.categories.where((x) => x.direction == 'expense').map((cat) => ActionChip(
                avatar: Text(cat.icon, style: const TextStyle(fontSize: 14)),
                label: Text(cat.name),
                onPressed: () async {
                  await store.recategorizePending(cat.id);
                  if (c.mounted) Navigator.pop(c);
                },
              )).toList()),
        ]),
      ),
    ),
  );
}
