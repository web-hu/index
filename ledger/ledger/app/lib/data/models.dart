import '../core/money.dart';

class Book {
  final String id;
  final String name;
  final String type; // personal / family / travel / project
  final String currency;
  Book({required this.id, required this.name, this.type = 'personal', this.currency = 'CNY'});
}

class Account {
  final String id;
  final String bookId;
  final String type; // cash/debit/credit/alipay/wechat/huabei/invest/loan
  final String name;
  final int initialBalanceCents;
  int currentBalanceCents;
  final bool includeInNetWorth;
  final int? billingDay;
  final int? dueDay;
  final int? creditLimitCents;

  Account({
    required this.id,
    required this.bookId,
    required this.type,
    required this.name,
    required this.initialBalanceCents,
    this.currentBalanceCents = 0,
    this.includeInNetWorth = true,
    this.billingDay,
    this.dueDay,
    this.creditLimitCents,
  });
}

class Category {
  final String id;
  final String bookId;
  final String name;
  final String icon; // emoji 占位；正式版换成 1.5px 线性图标 key
  final int colorValue;
  final String direction; // income / expense

  Category({
    required this.id,
    required this.bookId,
    required this.name,
    required this.icon,
    required this.colorValue,
    required this.direction,
  });
}

class Txn {
  final String id;
  final String clientId;
  final String bookId;
  final String type; // expense / income / transfer
  final int amountCents; // 恒正；方向由 type + isRefund
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final DateTime occurredAt;
  final String note;
  final List<String> tags;
  final String status; // pending / posted
  final bool isRefund;
  final String? parentTxnId;
  final bool isAuto;
  final String reimburseStatus; // none/pending/done
  final DateTime createdAt;
  final DateTime? deletedAt;
  final int version;

  Txn({
    required this.id,
    required this.clientId,
    required this.bookId,
    required this.type,
    required this.amountCents,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    required this.occurredAt,
    this.note = '',
    this.tags = const [],
    this.status = 'posted',
    this.isRefund = false,
    this.parentTxnId,
    this.isAuto = false,
    this.reimburseStatus = 'none',
    DateTime? createdAt,
    this.deletedAt,
    this.version = 1,
  }) : createdAt = createdAt ?? occurredAt;

  bool get isLive => deletedAt == null && (status == 'posted' || status == 'pending');

  /// 支出增量：退款为负
  int get expenseDelta => (isLive && type == 'expense') ? (isRefund ? -amountCents : amountCents) : 0;
  int get incomeDelta => (isLive && type == 'income') ? (isRefund ? -amountCents : amountCents) : 0;

  Txn copyWith({
    int? amountCents,
    String? categoryId,
    String? accountId,
    String? note,
    String? status,
    String? reimburseStatus,
    DateTime? deletedAt,
    int? version,
  }) {
    return Txn(
      id: id, clientId: clientId, bookId: bookId, type: type,
      amountCents: amountCents ?? this.amountCents,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId,
      categoryId: categoryId ?? this.categoryId,
      occurredAt: occurredAt,
      note: note ?? this.note,
      tags: tags,
      status: status ?? this.status,
      isRefund: isRefund,
      parentTxnId: parentTxnId,
      isAuto: isAuto,
      reimburseStatus: reimburseStatus ?? this.reimburseStatus,
      createdAt: createdAt,
      deletedAt: deletedAt ?? this.deletedAt,
      version: version ?? this.version,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id, 'client_id': clientId, 'book_id': bookId, 'type': type,
        'amount_cents': amountCents, 'account_id': accountId, 'to_account_id': toAccountId,
        'category_id': categoryId, 'occurred_at': occurredAt.toUtc().toIso8601String(),
        'note': note, 'tags': tags.join(','), 'status': status,
        'is_refund': isRefund ? 1 : 0, 'parent_txn_id': parentTxnId,
        'is_auto': isAuto ? 1 : 0, 'reimburse_status': reimburseStatus,
        'created_at': createdAt.toUtc().toIso8601String(),
        'deleted_at': deletedAt?.toUtc().toIso8601String(),
        'version': version,
      };

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as String,
        clientId: m['client_id'] as String,
        bookId: m['book_id'] as String,
        type: m['type'] as String,
        amountCents: m['amount_cents'] as int,
        accountId: m['account_id'] as String?,
        toAccountId: m['to_account_id'] as String?,
        categoryId: m['category_id'] as String?,
        occurredAt: DateTime.parse(m['occurred_at'] as String).toLocal(),
        note: (m['note'] as String?) ?? '',
        tags: ((m['tags'] as String?) ?? '').isEmpty ? const [] : (m['tags'] as String).split(','),
        status: (m['status'] as String?) ?? 'posted',
        isRefund: (m['is_refund'] as int? ?? 0) == 1,
        parentTxnId: m['parent_txn_id'] as String?,
        isAuto: (m['is_auto'] as int? ?? 0) == 1,
        reimburseStatus: (m['reimburse_status'] as String?) ?? 'none',
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        deletedAt: m['deleted_at'] == null ? null : DateTime.parse(m['deleted_at'] as String).toLocal(),
        version: (m['version'] as int?) ?? 1,
      );
}

class Budget {
  final String id;
  final String bookId;
  final String scope;
  final String periodKey; // 2026-12
  final int amountCents;
  Budget({required this.id, required this.bookId, this.scope = 'total', required this.periodKey, required this.amountCents});
}

class Template {
  final String id;
  final String bookId;
  final String name;
  final int? amountCents;
  final String? categoryId;
  final String? accountId;
  final String? note;
  Template({required this.id, required this.bookId, required this.name, this.amountCents, this.categoryId, this.accountId, this.note});
}

class Tag {
  final String id;
  final String bookId;
  final String name;
  final int colorValue;
  Tag({required this.id, required this.bookId, required this.name, required this.colorValue});
}

class PendingItem {
  final String id;
  final String bookId;
  final String type; // recurring_due / overdue_card / conflict / draft
  final Map<String, Object?> payload;
  final DateTime createdAt;
  final String status;
  PendingItem({required this.id, required this.bookId, required this.type, this.payload = const {}, required this.createdAt, this.status = 'open'});
}

/// 只在 UI 层使用的白色小工具：颜色 hex → Color
int colorOf(String hex) => int.parse(hex.replaceFirst('#', ''), radix: 16) | 0xFF000000;

String labelOfAmount(int cents) => Money.format(cents, symbol: true);
