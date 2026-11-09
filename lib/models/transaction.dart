import '../util/json.dart';
import 'category.dart';

/// Reconciliation status of a transaction, mirroring the server `txn_status`.
enum TxnStatus {
  provisional,
  confirmed,
  voided;

  static TxnStatus fromSlug(String? slug) {
    switch (slug) {
      case 'confirmed':
        return TxnStatus.confirmed;
      case 'voided':
        return TxnStatus.voided;
      default:
        return TxnStatus.provisional;
    }
  }
}

/// Where a transaction was first captured, mirroring the server `txn_source`.
enum TxnSource {
  email,
  push,
  import,
  manual,
  unattributed,
  unknown;

  static TxnSource fromSlug(String? slug) {
    switch (slug) {
      case 'email':
        return TxnSource.email;
      case 'push':
        return TxnSource.push;
      case 'import':
        return TxnSource.import;
      case 'manual':
        return TxnSource.manual;
      case 'unattributed':
        return TxnSource.unattributed;
      default:
        return TxnSource.unknown;
    }
  }
}

/// What a reconcile adjustment stores as its merchant. Screens show a
/// localized title instead. The values are persisted, so they never change.
abstract final class AdjustmentKind {
  /// The first balance of an account: everything before tracking began.
  static const opening = 'opening balance';

  /// A difference an issuer's balance revealed that no transaction explains.
  static const unexplained = 'unattributed';

  /// The difference booked when the person set the balance by hand.
  static const manual = 'balance set';
}

/// A single ledger transaction.
///
/// Named [LedgerTransaction] rather than Transaction to avoid colliding with
/// database transaction types that other packages expose.
class LedgerTransaction {
  const LedgerTransaction({
    required this.id,
    required this.accountId,
    required this.amountCents,
    required this.currency,
    required this.occurredAt,
    required this.source,
    required this.status,
    required this.isTransfer,
    this.postedAt,
    this.observedAt,
    this.merchantRaw,
    this.merchant,
    this.category,
    this.categorySource = CategorySource.defaulted,
    this.detail,
    this.transferGroupId,
    this.notes,
  });

  final int id;
  final int accountId;

  /// Signed cents from a net worth perspective. Spending is negative, money
  /// entering is positive.
  final int amountCents;

  final String currency;
  final DateTime occurredAt;
  final TxnSource source;
  final TxnStatus status;

  /// True when the transaction is one leg of an internal transfer and is
  /// therefore excluded from spend totals.
  final bool isTransfer;

  /// Set once the transaction settles, null while it is still an authorization.
  final DateTime? postedAt;

  /// When the issuer's alert actually landed (its email timestamp), a close
  /// proxy for the real transaction time since the body states only a date.
  /// Used for display and same-day ordering; [occurredAt] drives reconciliation.
  final DateTime? observedAt;

  /// Best available real time for display: the alert time when known, else the
  /// stated date.
  DateTime get displayTime => observedAt ?? occurredAt;

  final String? merchantRaw;
  final String? merchant;
  final String? category;

  /// Where [category] came from. A defaulted category is rendered in italic so
  /// a rule gap is visible rather than hidden inside entertainment.
  final CategorySource categorySource;

  /// A second line under the merchant (an Amazon item title). Never used for
  /// matching or arithmetic.
  final String? detail;

  final int? transferGroupId;
  final String? notes;

  bool get isPending => postedAt == null;

  /// True for a row reconciliation booked to make the ledger match a stated
  /// balance, rather than something that happened at a store.
  bool get isAdjustment =>
      source == TxnSource.unattributed || category == 'unattributed';

  /// Whether to call it pending: a card authorization not yet posted. A row
  /// the person entered, or one reconciliation booked, never posts, so it is
  /// never pending.
  bool get showsAsPending =>
      isPending && !isAdjustment && source != TxnSource.manual;

  /// True when the category was assigned by the catch-all rather than a rule,
  /// override, or enrichment.
  bool get isDefaultedCategory => categorySource == CategorySource.defaulted;

  /// The best available human name for the merchant, falling back through the
  /// normalized name, the raw name, then nothing.
  String? get merchantDisplay {
    if (merchant != null && merchant!.isNotEmpty) return merchant;
    if (merchantRaw != null && merchantRaw!.isNotEmpty) return merchantRaw;
    return null;
  }

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) {
    return LedgerTransaction(
      id: Json.asInt(json['id']),
      accountId: Json.asInt(json['account_id']),
      amountCents: Json.asInt(json['amount_cents']),
      currency: Json.asString(json['currency'], fallback: 'USD'),
      occurredAt:
          Json.asDateTimeOrNull(json['occurred_at']) ?? DateTime.now(),
      source: TxnSource.fromSlug(Json.asStringOrNull(json['source'])),
      status: TxnStatus.fromSlug(Json.asStringOrNull(json['status'])),
      isTransfer: Json.asBool(json['is_transfer']),
      postedAt: Json.asDateTimeOrNull(json['posted_at']),
      observedAt: Json.asDateTimeOrNull(json['observed_at']),
      merchantRaw: Json.asStringOrNull(json['merchant_raw']),
      merchant: Json.asStringOrNull(json['merchant']),
      category: Json.asStringOrNull(json['category']),
      categorySource:
          CategorySource.fromSlug(Json.asStringOrNull(json['category_source'])),
      detail: Json.asStringOrNull(json['detail']),
      transferGroupId: Json.asIntOrNull(json['transfer_group_id']),
      notes: Json.asStringOrNull(json['notes']),
    );
  }
}
