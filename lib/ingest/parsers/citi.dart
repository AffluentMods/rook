import '../email_view.dart';
import '../parser.dart';

/// Citi credit card emails.
///
/// Payment confirmations and monthly statements arrive from
/// citicards@info6.citi.com; the weekly balance alert arrives from a different
/// sender (alerts@info6.citi.com) and states an exact as-of date. A payment
/// credits the card (positive) and is a transfer, pairing with the Sound CU
/// withdrawal. Balances are negated for the credit account at ingest, and Citi
/// prints a credit balance with a leading minus, which the shared fragment
/// captures.
class CitiParser implements MailParser {
  @override
  String get institution => 'citi';
  @override
  int get version => 3;

  static final RegExp _last4 =
      RegExp(r'Card ending in\s+(\d{4})', caseSensitive: false);
  // Robust to wording and markup: the first dollar amount shortly after
  // "received" is the payment ("We received the $361.84 payment ...").
  static final RegExp _payment = RegExp(
    r'received\b[\s\S]{0,30}?\$\s*([\d,]+\.\d{2})',
    caseSensitive: false,
  );
  static final RegExp _confirm = RegExp(
    r'confirmation number for your records:\s*(\d+)',
    caseSensitive: false,
  );
  // Weekly alert: "Your account balance as of September 4, 2026 is $62.39".
  static final RegExp _weeklyBalance = RegExp(
    r'account balance as of\s+([A-Za-z]{3,9}\.?\s+\d{1,2},\s+\d{4})\s+is\s*' +
        amountFragment,
    caseSensitive: false,
  );
  // Monthly statement.
  static final RegExp _closing = RegExp(
    r'statement ending on\s+([A-Za-z]{3,9}\.?\s+\d{1,2},\s+\d{4})',
    caseSensitive: false,
  );
  static final RegExp _statementBalance =
      RegExp(r'Statement\s+Balance:\s*' + amountFragment, caseSensitive: false);

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    final last4 = _last4.firstMatch(email.text)?.group(1);

    if (kind == ParseKind.payment) {
      final pay = _payment.firstMatch(email.text);
      if (pay == null) throw ParseError('no Citi payment amount');
      final confirm = _confirm.firstMatch(email.text)?.group(1);
      return ParseResult(transactions: [
        ParsedTransaction(
          last4: last4,
          amountCents: centsFromString(pay.group(1)!), // payment credits: positive
          occurredAt: email.date, // no date stated in the body
          merchantRaw: 'Payment',
          isPayment: true,
          isPending: false, // a posted payment, not an authorization
          externalId: confirm,
        ),
      ]);
    }

    // The weekly alert states an exact as-of date; the monthly statement does
    // not, so it falls back to the closing date or the message date.
    final weekly = _weeklyBalance.firstMatch(email.text);
    if (weekly != null) {
      return ParseResult(balances: [
        ParsedBalance(
          last4: last4,
          statedCents: statedCentsFromMatch(weekly),
          asOf: parseAlertDate(weekly.group(1)!),
          asOfIsExact: true,
        ),
      ]);
    }

    final bal = _statementBalance.firstMatch(email.text);
    if (bal == null) throw ParseError('no Citi balance');
    final closing = _closing.firstMatch(email.text);
    return ParseResult(balances: [
      ParsedBalance(
        last4: last4,
        statedCents: statedCentsFromMatch(bal),
        asOf: closing != null ? parseAlertDate(closing.group(1)!) : email.date,
        asOfIsExact: closing != null,
      ),
    ]);
  }
}
