import 'txn_view.dart';

/// Transfer matching.
///
/// Paying a card generates two alerts: a withdrawal on the funding account and
/// a payment posted on the card. Neither is spending, so matched transfers are
/// paired and excluded from spend. Ported from the backend.

const Duration matchWindow = Duration(days: 5);

/// Transactions that could be the opposite leg of a transfer with [txn]:
/// a different owned account, exactly the opposite amount, within the window,
/// and not already grouped. Because [others] holds only owned accounts, an
/// external flow like rent or salary has no counterpart here.
List<TxnView> findTransferCandidates(TxnView txn, List<TxnView> others) {
  final result = <TxnView>[];
  for (final other in others) {
    if (other.id == txn.id) continue;
    if (other.accountId == txn.accountId) continue;
    if (other.amountCents != -txn.amountCents) continue;
    if (other.occurredAt.difference(txn.occurredAt).abs() > matchWindow) {
      continue;
    }
    if (other.isTransfer || other.transferGroupId != null) continue;
    result.add(other);
  }
  return result;
}

/// The single unambiguous counterpart to auto pair with, or null. Auto pairing
/// happens only when exactly one candidate exists; multiple are left for manual
/// resolution, because a wrong pairing hides real spending.
TxnView? autoMatch(TxnView txn, List<TxnView> others) {
  final candidates = findTransferCandidates(txn, others);
  return candidates.length == 1 ? candidates.first : null;
}
