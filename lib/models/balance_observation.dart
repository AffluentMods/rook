import '../util/json.dart';

/// A balance anchor for an account, as returned by GET /v1/balances/{id}.
///
/// A balance is not a transaction. It is the checksum the ledger reconciles
/// against, and [driftCents] records how far the computed balance was from
/// this observation when it was reconciled.
class BalanceObservation {
  const BalanceObservation({
    required this.id,
    required this.accountId,
    required this.balanceCents,
    required this.asOf,
    required this.asOfIsExact,
    this.source,
    this.reconciledAt,
    this.driftCents,
  });

  final int id;
  final int accountId;

  /// Signed cents, negative for card debt.
  final int balanceCents;

  /// The moment the balance is stated for. When [asOfIsExact] is false this
  /// fell back to the message received time rather than an issuer stated time.
  final DateTime asOf;
  final bool asOfIsExact;

  final String? source;
  final DateTime? reconciledAt;

  /// Observed minus expected at reconciliation time. Null until reconciled.
  final int? driftCents;

  bool get isReconciled => reconciledAt != null;

  factory BalanceObservation.fromJson(Map<String, dynamic> json) {
    return BalanceObservation(
      id: Json.asInt(json['id']),
      accountId: Json.asInt(json['account_id']),
      balanceCents: Json.asInt(json['balance_cents']),
      asOf: Json.asDateTimeOrNull(json['as_of']) ?? DateTime.now(),
      asOfIsExact: Json.asBool(json['as_of_is_exact'], fallback: true),
      source: Json.asStringOrNull(json['source']),
      reconciledAt: Json.asDateTimeOrNull(json['reconciled_at']),
      driftCents: Json.asIntOrNull(json['drift_cents']),
    );
  }
}
