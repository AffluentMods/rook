/// Lightweight value type shared by the on-device ledger engine.
///
/// A [TxnView] is a plain snapshot of the fields the algorithms need, decoupled
/// from the local database rows so the logic (dedupe, reconcile, transfers)
/// stays pure and unit testable. The store maps its rows to these.
class TxnView {
  const TxnView({
    required this.id,
    required this.accountId,
    required this.amountCents,
    required this.occurredAt,
    this.merchant,
    this.source = 'email',
    this.status = 'provisional',
    this.isTransfer = false,
    this.transferGroupId,
    this.postedAt,
  });

  final int id;
  final int accountId;
  final int amountCents;
  final DateTime occurredAt;
  final String? merchant;

  /// One of: email, push, import, manual, unattributed.
  final String source;

  /// One of: provisional, confirmed, voided.
  final String status;

  final bool isTransfer;
  final int? transferGroupId;
  final DateTime? postedAt;
}
