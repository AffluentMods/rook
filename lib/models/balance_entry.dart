/// One recorded balance of an account: stated by an issuer email, or set by
/// the person. Balances are append only, so an account's history is the list
/// of these, newest first.
class BalanceEntry {
  const BalanceEntry({
    required this.id,
    required this.balanceCents,
    required this.asOf,
    required this.source,
    required this.applied,
    this.adjustmentCents,
    this.isOpening = false,
  });

  final int id;

  /// Signed cents, stored the way balances are: negative when money is owed.
  final int balanceCents;

  final DateTime asOf;

  /// Where the figure came from: 'email', 'push', or 'manual'.
  final String source;

  /// Whether the ledger reconciled against it. A balance older than one
  /// already applied is kept as history but does not move the current balance.
  final bool applied;

  /// The difference the reconcile booked, null until applied.
  final int? adjustmentCents;

  /// True for an account's first balance, whose adjustment stands for
  /// everything before tracking began.
  final bool isOpening;

  bool get isManual => source == 'manual';
}
