import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'state/ledger_store.dart';
import 'ui/entry_sheet.dart';
import 'ui/home_page.dart';
import 'ui/list_page.dart';
import 'ui/report_page.dart';
import 'ui/widgets.dart';

class LedgerApp extends StatelessWidget {
  final LedgerStore store;
  const LedgerApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => MaterialApp(
        title: 'Ledger',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: store.themeMode,
        home: RootShell(store: store),
      ),
    );
  }
}

class RootShell extends StatefulWidget {
  final LedgerStore store;
  const RootShell({super.key, required this.store});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  // FAB 直达记账面板（L1）
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => showEntrySheet(context, widget.store),
        backgroundColor: Palette.of(context).primary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add, size: 26),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  HomePage(store: store, onOpenList: () => setState(() => _tab = 1), onOpenReport: () => setState(() => _tab = 2)),
                  ListPage(store: store),
                  ReportPage(store: store),
                ],
              ),
            ),
            UndoBar(
              key: ValueKey(store.pendingUndo?.txnId ?? 'none'),
              store: store,
              onRecat: () => showCategoryFixSheet(context, store),
            ),
            _NavBar(
              index: _tab,
              onTap: (i) => setState(() => _tab = i),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _NavBar({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    Widget item(int i, IconData icon, String label) {
      final on = index == i;
      return Expanded(
        child: InkWell(
          onTap: () => onTap(i),
          child: SizedBox(
            height: 56,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 22, color: on ? p.primary : p.text3),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 11, color: on ? p.primary : p.text3, fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(color: p.card, border: Border(top: BorderSide(color: p.border))),
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom),
      child: Row(children: [
        item(0, Icons.wb_sunny_outlined, '今天'),
        item(1, Icons.receipt_long_outlined, '账'),
        item(2, Icons.insights_outlined, '报表'),
      ]),
    );
  }
}
