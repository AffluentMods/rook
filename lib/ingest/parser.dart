import 'email_view.dart';

/// Raised on any ambiguity by a written parser. Routes the message to the
/// review queue rather than dropping a transaction silently.
class ParseError implements Exception {
  ParseError(this.message);
  final String message;
  @override
  String toString() => 'ParseError: $message';
}

class ParsedTransaction {
  const ParsedTransaction({
    this.last4,
    required this.amountCents, // signed, net worth convention
    required this.occurredAt,
    this.merchantRaw,
    this.descriptionRaw,
    this.isPayment = false,
    this.isPending = true,
    this.externalId,
    this.paysInstitution,
  });

  /// The account's last four (or full short number the issuer prints). The
  /// institution comes from the parser and the account is resolved or created
  /// from the two, so no account identity is hardcoded.
  final String? last4;
  final int amountCents;
  final DateTime occurredAt;
  final String? merchantRaw;

  /// The raw issuer memo, kept for the category engine (an ACH memo carries the
  /// income signal) and never shown as the merchant. Null for card purchases.
  final String? descriptionRaw;

  /// A payment to a card. Feeds transfer matching and is booked as a transfer.
  final bool isPayment;

  /// The issuer stated an authorization rather than a posted amount, so the
  /// settled figure may differ. Posted rows arrive confirmed; pending rows stay
  /// provisional until reconciliation.
  final bool isPending;

  /// A stable issuer reference (a confirmation number, an ACH id) where one
  /// exists. Strengthens the dedupe key so a re-send collapses onto one row.
  final String? externalId;

  /// For a bank withdrawal that pays a card: the card's institution (the ACH
  /// originator named it). The withdrawal is a transfer, not spending, and
  /// ingest books or links the card's side of it.
  final String? paysInstitution;
}

class ParsedBalance {
  const ParsedBalance({
    this.last4,
    required this.statedCents,
    required this.asOf,
    required this.asOfIsExact,
  });

  final String? last4;

  /// The balance exactly as the issuer printed it, magnitude with the stated
  /// sign (a printed credit balance of -$180.48 is -18048). The credit-account
  /// flip is applied centrally at ingest, per the sign rule, not here.
  final int statedCents;

  /// The moment the balance is as of. For a statement this is the closing date
  /// when the body states one, otherwise the message date as a fallback that
  /// ingest may replace with the account's configured closing day.
  final DateTime asOf;

  /// True only when the body stated an exact as-of (Citi's closing date). A
  /// false value invites ingest to substitute a configured closing day.
  final bool asOfIsExact;
}

class ParseResult {
  const ParseResult({this.transactions = const [], this.balances = const []});
  final List<ParsedTransaction> transactions;
  final List<ParsedBalance> balances;

  bool get isEmpty => transactions.isEmpty && balances.isEmpty;
}

/// Display names and account types for the institutions Rook parses. Adding a
/// new issuer means adding its parser plus an entry here; there is no per-user
/// account data in the source.
const Map<String, String> institutionDisplayNames = {
  'capital_one': 'Capital One',
  'amex': 'American Express',
  'citi': 'Citi',
  'synchrony': 'Synchrony',
  'sound_cu': 'Sound Credit Union',
};

const Map<String, String> institutionAccountTypes = {
  'capital_one': 'credit',
  'amex': 'credit',
  'citi': 'credit',
  'synchrony': 'credit',
  'sound_cu': 'depository',
};

String institutionDisplayName(String institution) =>
    institutionDisplayNames[institution] ?? institution;

String institutionAccountType(String institution) =>
    institutionAccountTypes[institution] ?? 'credit';

/// Which template the router matched, so a parser extracts the right thing and
/// can raise a precise error when that extraction fails.
enum ParseKind { txn, payment, balance }

/// A per-issuer parser. Pure extraction: no store access, no dedupe. Bumping
/// [version] forces a re-parse of that institution's archived messages.
abstract class MailParser {
  String get institution;
  int get version;

  /// Extract the [kind] the router matched, or raise [ParseError] when the
  /// expected data is missing or ambiguous so the message routes to the review
  /// queue. Returning an empty result is reserved for a template that
  /// legitimately carries no data yet (an Amex statement before the balance
  /// preference is enabled); it must never paper over a failed extraction.
  ParseResult parse(EmailView email, ParseKind kind);
}

/// The shared amount fragment. Every issuer prints amounts as `$1,234.56`, and
/// some (Synchrony) put a space after the dollar sign, so the `\s*` is load
/// bearing. The optional leading minus is captured, never left outside the
/// match, so a credit balance keeps its sign. Named groups let a parser embed
/// this after a label: `RegExp('Statement\\s+balance:\\s*$amountFragment')`.
const String amountFragment = r'(?<sign>-?)\$\s*(?<amt>[\d,]+\.\d{2})';

/// Reads the [amountFragment] named groups from [m] into signed integer cents,
/// carrying the issuer's stated sign.
int statedCentsFromMatch(RegExpMatch m) {
  final magnitude = centsFromString(m.namedGroup('amt')!);
  return m.namedGroup('sign') == '-' ? -magnitude : magnitude;
}

/// The sign rule: store the issuer-stated figure, flipping the sign only for a
/// credit account (money owed is stored negative). Depository balances are not
/// negated. Zero passes through unchanged: a paid-off card is a real balance.
int storedBalanceCents({required bool isCredit, required int statedCents}) =>
    isCredit ? -statedCents : statedCents;

/// Resolves a statement closing date from the message date and a day-of-month.
/// If the close day is after the message's day, the statement closed in the
/// previous month. The day is clamped to the last day of short months (a close
/// day of 31 in February becomes the 28th or 29th). Returns local noon.
DateTime resolveClosingDate(DateTime messageDate, int closeDay) {
  var year = messageDate.year;
  var month = messageDate.month;
  if (closeDay > messageDate.day) {
    month -= 1;
    if (month == 0) {
      month = 12;
      year -= 1;
    }
  }
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = closeDay > lastDay ? lastDay : closeDay;
  return DateTime(year, month, day, 12);
}

const Map<String, int> _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

/// Parses the date formats issuers use into local time at noon (issuer alerts
/// state a date without a reliable zone, so noon avoids day-boundary drift).
DateTime parseAlertDate(String raw) {
  final s = raw.trim();

  final slash = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(s);
  if (slash != null) {
    return DateTime(int.parse(slash.group(3)!), int.parse(slash.group(1)!),
        int.parse(slash.group(2)!), 12);
  }

  // Optional weekday prefix ("Fri, "), then "Mon[.] D, YYYY".
  final stripped = s.replaceFirst(RegExp(r'^[A-Za-z]{3,9},\s*'), '');
  final named =
      RegExp(r'([A-Za-z]{3,9})\.?\s+(\d{1,2}),\s+(\d{4})').firstMatch(stripped);
  if (named != null) {
    final month = _months[named.group(1)!.substring(0, 3).toLowerCase()];
    if (month != null) {
      return DateTime(
          int.parse(named.group(3)!), month, int.parse(named.group(2)!), 12);
    }
  }
  throw ParseError('unrecognized date: $raw');
}

/// Parses a date an issuer states without a year ("Thu, Nov 14"), placing it
/// in the year that puts it at or before [messageDate]: a snapshot sent on
/// January 2 for December 29 belongs to the previous year. A stated year wins.
/// Returns local noon, like [parseAlertDate].
DateTime parseYearlessDate(String raw, DateTime messageDate) {
  final s = raw.trim().replaceFirst(RegExp(r'^[A-Za-z]{3,9},\s*'), '');
  final m = RegExp(r'^([A-Za-z]{3,9})\.?\s+(\d{1,2})(?:,\s+(\d{4}))?')
      .firstMatch(s);
  final month =
      m == null ? null : _months[m.group(1)!.substring(0, 3).toLowerCase()];
  if (m == null || month == null) throw ParseError('unrecognized date: $raw');
  final day = int.parse(m.group(2)!);
  final year = m.group(3);
  if (year != null) return DateTime(int.parse(year), month, day, 12);
  final sameYear = DateTime(messageDate.year, month, day, 12);
  // A couple of days of slack for time zones and delayed sends.
  return sameYear.isAfter(messageDate.add(const Duration(days: 2)))
      ? DateTime(messageDate.year - 1, month, day, 12)
      : sameYear;
}

/// Converts a currency amount string like "1,234.56" to integer cents with no
/// floating point anywhere in the path. Splits on the decimal point and parses
/// the dollar and cent parts as integers, so rounding can never bite.
int centsFromString(String amount) {
  final cleaned = amount.replaceAll(',', '').trim();
  final dot = cleaned.indexOf('.');
  if (dot < 0) {
    return int.parse(cleaned) * 100;
  }
  final dollars = int.parse(cleaned.substring(0, dot));
  final fractional = cleaned.substring(dot + 1).padRight(2, '0');
  final cents = int.parse(fractional.substring(0, 2));
  return dollars * 100 + cents;
}
