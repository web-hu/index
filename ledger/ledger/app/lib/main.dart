import 'package:flutter/material.dart';

import 'app.dart';
import 'data/db.dart';
import 'data/repository.dart';
import 'state/ledger_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await AppDb.open();
  final store = LedgerStore(Repository(db));
  await store.load();
  runApp(LedgerApp(store: store));
}
