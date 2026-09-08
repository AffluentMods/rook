import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'merchants.dart';
import 'txn_view.dart';

/// Deduplication.
///
/// A single purchase can arrive up to three times: push, then the email, then
/// later a file import. Each arrival is matched to any existing transaction and
/// the higher precedence source upgrades the existing row in place rather than
/// inserting a second one. Ported from the backend so the on-device pipeline
/// behaves identically.

const Duration dedupeWindow = Duration(hours: 6);
const Duration settlementWindow = Duration(days: 3);

/// import outranks email outranks push. manual sits with email; unattributed is
/// the lowest, a reconciliation placeholder.
const Map<String, int> sourcePrecedence = {
  'unattributed': 0,
  'push': 1,
  'email': 2,
  'manual': 2,
  'import': 3,
};

/// Stable key for a transaction, bucketing the time to the hour so two arrivals
/// of the same purchase collapse under the unique (account, key) constraint.
String dedupeKey(
  int accountId,
  int amountCents,
  DateTime occurredAt,
  String? merchantNorm,
) {
  final utc = occurredAt.toUtc();
  final bucket = DateTime.utc(utc.year, utc.month, utc.day, utc.hour);
  final raw =
      '$accountId|$amountCents|${bucket.toIso8601String()}|${merchantNorm ?? ''}';
  return sha256.convert(utf8.encode(raw)).toString();
}

/// Stable key from a stable issuer reference (a Citi confirmation number, a
/// Sound CU ACH id). When present it is preferred over the time-bucketed key,
/// so a re-sent alert collapses onto one row regardless of timing.
String dedupeKeyExternal(int accountId, String externalId) =>
    sha256.convert(utf8.encode('$accountId|ext|$externalId')).toString();

int precedence(String source) => sourcePrecedence[source] ?? 0;

/// Whether an incoming source should upgrade the existing row. A tie never
/// upgrades, so a later push does not overwrite an equal-ranked earlier row.
bool sourceWins(String incoming, String existing) =>
    precedence(incoming) > precedence(existing);

/// Whether two transactions look like the same purchase from two sources.
bool isCandidateMatch(TxnView a, TxnView b) {
  if (a.accountId != b.accountId) return false;
  if (a.amountCents != b.amountCents) return false;
  if (a.occurredAt.difference(b.occurredAt).abs() > dedupeWindow) return false;
  final ma = normalizeMerchant(a.merchant);
  final mb = normalizeMerchant(b.merchant);
  if (ma == null || mb == null) return true;
  return ma == mb;
}

/// Whether an incoming import is the settlement of an existing authorization
/// (same merchant, within three days, different amount).
bool isSettlement(TxnView existing, TxnView incoming) {
  if (incoming.source != 'import') return false;
  if (existing.amountCents == incoming.amountCents) return false;
  if (existing.occurredAt.difference(incoming.occurredAt).abs() >
      settlementWindow) {
    return false;
  }
  final me = normalizeMerchant(existing.merchant);
  final mi = normalizeMerchant(incoming.merchant);
  return me != null && me == mi;
}
