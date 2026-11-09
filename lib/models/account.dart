import '../util/json.dart';

/// The kind of account, mirroring the server `account_type` enum.
enum AccountType {
  depository,
  credit,
  unknown;

  static AccountType fromSlug(String? slug) {
    switch (slug) {
      case 'depository':
        return AccountType.depository;
      case 'credit':
        return AccountType.credit;
      default:
        return AccountType.unknown;
    }
  }
}

/// Health of an account's data feed, derived on the server from how recently
/// transactions and balance anchors have arrived relative to what is expected.
///
///  - [live]: data is arriving on schedule.
///  - [stale]: an expected anchor is overdue but the feed is not yet silent.
///  - [silent]: no anchor in twice the expected interval; the feed may be off.
///  - [unconfigured]: no feed is set up for this account, for example Synchrony
///    before a real alert has been observed. Its balance must not be presented
///    as current.
enum FeedHealth {
  live,
  stale,
  silent,
  unconfigured;

  static FeedHealth fromSlug(String? slug) {
    switch (slug) {
      case 'live':
        return FeedHealth.live;
      case 'stale':
        return FeedHealth.stale;
      case 'silent':
        return FeedHealth.silent;
      default:
        return FeedHealth.unconfigured;
    }
  }
}

/// An account as returned by GET /v1/accounts, including its current balance
/// and feed health so the accounts screen can render honestly.
class Account {
  const Account({
    required this.id,
    required this.slug,
    required this.displayName,
    required this.institution,
    required this.accountType,
    required this.currency,
    required this.currentBalanceCents,
    required this.feedHealth,
    required this.isActive,
    this.last4,
    this.expectedAnchorDays,
    this.lastConfirmedAt,
    this.lastObservationAt,
    this.lastObservationManual = false,
  });

  final int id;
  final String slug;
  final String displayName;
  final String institution;
  final AccountType accountType;
  final String currency;

  /// Signed cents. Positive when in credit for depository accounts, negative
  /// when money is owed for credit accounts.
  final int currentBalanceCents;

  final FeedHealth feedHealth;
  final bool isActive;
  final String? last4;

  /// Expected days between balance anchors, null when the account has no
  /// established anchor cadence yet.
  final int? expectedAnchorDays;

  /// When a balance was last confirmed by reconciliation, null if never.
  final DateTime? lastConfirmedAt;

  /// When any balance observation last arrived, null if none.
  final DateTime? lastObservationAt;

  /// True when the latest balance is one the person set, not one an email
  /// stated.
  final bool lastObservationManual;

  bool get isConfigured => feedHealth != FeedHealth.unconfigured;

  /// Whether there is a balance to show: a feed is set up, or a balance has
  /// been recorded some other way (set by hand).
  bool get hasBalance => isConfigured || lastObservationAt != null;

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: Json.asInt(json['id']),
      slug: Json.asString(json['slug']),
      displayName: Json.asString(json['display_name']),
      institution: Json.asString(json['institution']),
      accountType: AccountType.fromSlug(Json.asStringOrNull(json['account_type'])),
      currency: Json.asString(json['currency'], fallback: 'USD'),
      currentBalanceCents: Json.asInt(json['current_balance_cents']),
      feedHealth: FeedHealth.fromSlug(Json.asStringOrNull(json['feed_health'])),
      isActive: Json.asBool(json['is_active'], fallback: true),
      last4: Json.asStringOrNull(json['last4']),
      expectedAnchorDays: Json.asIntOrNull(json['expected_anchor_days']),
      lastConfirmedAt: Json.asDateTimeOrNull(json['last_confirmed_at']),
      lastObservationAt: Json.asDateTimeOrNull(json['last_observation_at']),
    );
  }
}
