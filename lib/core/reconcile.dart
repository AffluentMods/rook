import 'txn_view.dart';

/// Reconciliation.
///
/// Event driven, per account: a balance observation lands, that account
/// reconciles against it. The invariant is expected(t2) = balance(t1) + sum of
/// amounts in (t1, t2]. Drift is observed minus expected, resolved so it never
/// compounds across weeks. Ported from the backend.

/// Transactions within this of a window edge are ambiguous, because the issuer
/// stated moment and the alert arrival time do not align.
const Duration boundaryTolerance = Duration(hours: 24);

class ReconcileInput {
  const ReconcileInput({
    required this.prevBalanceCents,
    required this.prevAsOf,
    required this.observationBalanceCents,
    required this.observationAsOf,
    required this.windowTxns,
    required this.alertFloorCents,
    this.floorToleranceMultiplier = 10,
    this.allowBoundaryShift = true,
  });

  final int prevBalanceCents;
  final DateTime prevAsOf;
  final int observationBalanceCents;
  final DateTime observationAsOf;
  final List<TxnView> windowTxns;
  final int alertFloorCents;
  final int floorToleranceMultiplier;

  /// False for a balance the person entered: it must hold exactly as typed,
  /// so no transaction is moved across its edge to explain a difference.
  final bool allowBoundaryShift;
}

class ReconcileOutcome {
  const ReconcileOutcome({
    required this.expectedCents,
    required this.driftCents,
    required this.resolution,
    this.unattributedCents = 0,
    this.boundaryTxnId,
    this.boundaryAmbiguous = false,
    this.largeUnattributed = false,
    this.confirmTxnIds = const [],
  });

  final int expectedCents;
  final int driftCents;

  /// How the drift was resolved: zero, boundary_shift, floor, or unattributed.
  final String resolution;
  final int unattributedCents;
  final int? boundaryTxnId;
  final bool boundaryAmbiguous;
  final bool largeUnattributed;
  final List<int> confirmTxnIds;
}

ReconcileOutcome computeReconciliation(ReconcileInput inp) {
  final expected = inp.prevBalanceCents +
      inp.windowTxns.fold<int>(0, (sum, t) => sum + t.amountCents);
  final drift = inp.observationBalanceCents - expected;

  if (drift == 0) {
    return ReconcileOutcome(
      expectedCents: expected,
      driftCents: 0,
      resolution: 'zero',
      confirmTxnIds: [for (final t in inp.windowTxns) t.id],
    );
  }

  // Step 6a: boundary shift. A transaction near either edge whose amount equals
  // the drift can be moved across the boundary to resolve it.
  final boundary = [for (final t in inp.windowTxns) if (_nearEdge(t, inp)) t];
  final matches = [
    for (final t in boundary) if (t.amountCents.abs() == drift.abs()) t
  ];
  if (inp.allowBoundaryShift && matches.length == 1) {
    return ReconcileOutcome(
      expectedCents: expected,
      driftCents: drift,
      resolution: 'boundary_shift',
      boundaryTxnId: matches.first.id,
      confirmTxnIds: [
        for (final t in inp.windowTxns) if (t.id != matches.first.id) t.id
      ],
    );
  }

  final boundaryAmbiguous = matches.length >= 2;

  // Step 6b/6c: floor attribution for small drift, otherwise book to
  // unattributed and flag it so the gap is visible.
  final floorTolerance = inp.alertFloorCents * inp.floorToleranceMultiplier;
  final withinFloor = inp.alertFloorCents > 0 && drift.abs() <= floorTolerance;

  return ReconcileOutcome(
    expectedCents: expected,
    driftCents: drift,
    resolution: withinFloor ? 'floor' : 'unattributed',
    unattributedCents: drift,
    boundaryAmbiguous: boundaryAmbiguous,
    largeUnattributed: !withinFloor,
    confirmTxnIds: [for (final t in inp.windowTxns) t.id],
  );
}

bool _nearEdge(TxnView txn, ReconcileInput inp) {
  return txn.occurredAt.difference(inp.observationAsOf).abs() <=
          boundaryTolerance ||
      txn.occurredAt.difference(inp.prevAsOf).abs() <= boundaryTolerance;
}
