/// The outcome of one reconcile, carried to the UI so the result sheet can show
/// the arithmetic in full. The drift figure must be derivable from the lines
/// above it: observed - expected == drift, and expected == opening + activity.
class ReconcileResult {
  const ReconcileResult({
    required this.accountId,
    required this.accountName,
    required this.currency,
    required this.isOpening,
    required this.openingBalanceCents,
    required this.activityCents,
    required this.expectedCents,
    required this.observedCents,
    required this.driftCents,
    required this.confirmedCount,
    required this.unattributedCents,
    required this.needsReview,
    required this.windowStart,
    required this.windowEnd,
    required this.driftBaseline,
  });

  final int accountId;
  final String accountName;
  final String currency;

  /// The first reconcile on an account: a large one-off adjustment is expected,
  /// so it is presented neutrally, never as an alarm, and raises no queue item.
  final bool isOpening;

  final int openingBalanceCents;
  final int activityCents;
  final int expectedCents;
  final int observedCents;
  final int driftCents;
  final int confirmedCount;
  final int unattributedCents;

  /// Drift large enough to warrant review (never true for an opening reconcile).
  final bool needsReview;

  final DateTime windowStart;
  final DateTime windowEnd;

  /// Recent non-opening drift magnitudes for the baseline chart, newest last.
  final List<int> driftBaseline;

  /// A reconcile that changed nothing is never presented.
  bool get changedSomething =>
      isOpening || confirmedCount > 0 || unattributedCents != 0;

  int get windowDays => windowEnd.difference(windowStart).inDays;
}
