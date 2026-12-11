import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;
import '../core/money.dart';
import '../data/models.dart';
import '../core/theme/app_theme.dart';
import '../state/ledger_store.dart';

/// 卡片：不用阴影，浅色 1px 边框 / 深色 2A2A2A（见设计规范）
class LCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final VoidCallback? onTap;
  const LCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Material(
      color: color ?? p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCard), side: BorderSide(color: p.border)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(title, style: TextStyle(fontSize: 13, color: p.text2, fontWeight: FontWeight.w600, letterSpacing: .2)),
          const Spacer(),
          if (action != null)
            TextButton(onPressed: onAction, style: TextButton.styleFrom(minimumSize: const Size(44, 32), padding: const EdgeInsets.symmetric(horizontal: 8)), child: Text(action!, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String label;
  final Color? color;
  final Color? bg;
  final IconData? icon;
  final VoidCallback? onTap;
  const Pill(this.label, {super.key, this.color, this.bg, this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final c = color ?? p.text2;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusTag),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: bg ?? p.bg, borderRadius: BorderRadius.circular(AppTheme.radiusTag)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: c), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontSize: 11, height: 1.3, color: c, fontWeight: FontWeight.w500)),
        ]),
      ),
    );
  }
}

/// 分类圆形图标（emoji 占位，正式版替换为 1.5px 线性图标库）
class CatBadge extends StatelessWidget {
  final String icon;
  final int colorValue;
  final double size;
  const CatBadge({super.key, required this.icon, required this.colorValue, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final c = Color(colorValue);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.withOpacity(0.12), shape: BoxShape.circle),
      child: Text(icon, style: TextStyle(fontSize: size * 0.45, height: 1)),
    );
  }
}

class TxnRow extends StatelessWidget {
  final Txn t;
  final String catName;
  final String catIcon;
  final int catColor;
  final String accountName;
  final VoidCallback? onTap;
  final bool showDay;
  const TxnRow({super.key, required this.t, required this.catName, required this.catIcon, required this.catColor, required this.accountName, this.onTap, this.showDay = false});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final isIncome = t.type == 'income';
    final isTransfer = t.type == 'transfer';
    final amountColor = isIncome ? p.income : (t.isRefund ? p.income : p.text);
    final sign = isIncome ? '+' : (t.isRefund ? '+' : (isTransfer ? '' : '−'));
    final hm = '${t.occurredAt.hour.toString().padLeft(2, '0')}:${t.occurredAt.minute.toString().padLeft(2, '0')}';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            CatBadge(icon: isTransfer ? '⇄' : catIcon, colorValue: isTransfer ? p.primary.value : catColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(isTransfer ? '账户转账' : (t.note.isEmpty ? catName : t.note), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, color: p.text, fontWeight: FontWeight.w500))),
                  if (t.isRefund) ...[const SizedBox(width: 6), Pill('退款', color: p.income, bg: p.income.withOpacity(0.08))],
                  if (t.status == 'pending') ...[const SizedBox(width: 6), Pill('待提交', color: p.text3, bg: p.bg)],
                  if (t.isAuto) ...[const SizedBox(width: 6), Pill('自动', color: p.primary, bg: p.primarySoft)],
                ]),
                const SizedBox(height: 2),
                Text('$catName · $accountName', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.text3)),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              NumText('$sign${Money.format(t.amountCents)}', size: 16, color: amountColor),
              Text(showDay ? '${t.occurredAt.month}月${t.occurredAt.day}日 $hm' : hm, style: TextStyle(fontSize: 11, color: p.text3)),
            ]),
          ],
        ),
      ),
    );
  }
}

/// 撤销条：10 秒窗口，进度条实时收缩；点「撤销」= 本地删除
class UndoBar extends StatefulWidget {
  final LedgerStore store;
  final VoidCallback onRecat;
  const UndoBar({super.key, required this.store, required this.onRecat});

  @override
  State<UndoBar> createState() => _UndoBarState();
}

class _UndoBarState extends State<UndoBar> with SingleTickerProviderStateMixin {
  late AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 10))..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final u = widget.store.pendingUndo;
    if (u == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(color: p.text, borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radiusBtn),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(children: [
              Icon(Icons.check_circle_outline, size: 16, color: p.card),
              const SizedBox(width: 8),
              Expanded(child: Text(u.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.card))),
              if (u.canRecat)
                TextButton(
                  onPressed: widget.onRecat,
                  style: TextButton.styleFrom(foregroundColor: p.card, minimumSize: const Size(44, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
                  child: const Text('改分类', style: TextStyle(fontSize: 13, decoration: TextDecoration.underline)),
                ),
              TextButton(
                onPressed: widget.store.undoPending,
                style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(44, 36), padding: const EdgeInsets.symmetric(horizontal: 10)),
                child: const Text('撤销', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (c, _) => LinearProgressIndicator(
              value: 1 - _c.value,
              minHeight: 2,
              backgroundColor: p.card.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(p.primary),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 空态：极简线条小生物占位 + 一句话 + 主行动
class EmptyState extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.title, this.subtitle, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      CustomPaint(size: const Size(72, 72), painter: _CritterPainter(p.primary)),
      const SizedBox(height: 12),
      Text(title, style: TextStyle(fontSize: 16, color: p.text2, fontWeight: FontWeight.w500)),
      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.text3))),
      if (action != null) ...[
        const SizedBox(height: 12),
        TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ]);
  }
}

class _CritterPainter extends CustomPainter {
  final Color color;
  _CritterPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(c, size.width * 0.32, paint);
    canvas.drawCircle(c.translate(-8, -3), 1.6, paint..style = PaintingStyle.fill);
    canvas.drawCircle(c.translate(8, -3), 1.6, paint);
    canvas.drawArc(Rect.fromCircle(center: c.translate(0, 4), radius: 8), 0.3, 2.5, false, paint);
    canvas.drawLine(c.translate(-9, -14), c.translate(-5, -22), paint);
    canvas.drawLine(c.translate(9, -14), c.translate(5, -22), paint);
  }

  @override
  bool shouldRepaint(covariant _CritterPainter old) => old.color != color;
}

class ProgressRing extends StatelessWidget {
  final double value; // 0..1+
  final Color color;
  final double size;
  final double thickness;
  final Widget? child;
  const ProgressRing({super.key, required this.value, required this.color, this.size = 72, this.thickness = 6, this.child});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size,
          height: size,
          child: CircularProgressIndicator(
            value: value.clamp(0, 1),
            strokeWidth: thickness,
            backgroundColor: p.track,
            valueColor: AlwaysStoppedAnimation(color),
            strokeCap: StrokeCap.round,
          ),
        ),
        if (child != null) child!,
      ]),
    );
  }
}
