import '../email_view.dart';
import '../parser.dart';

/// Synchrony (Prime Store Card) purchase alerts and monthly statement emails.
///
/// The purchase alert is a labeled key/value table, so values are read by their
/// labels rather than by prose. Two things this template gets wrong if parsed
/// naively: it states the amount twice (in a heading and in the table), so the
/// table label is the stable surface; and it is sent the evening before the
/// stated purchase date, so the Purchase Date, not the email date, is authored.
/// The statement arrives from a different sender and prints its balance with a
/// space after the dollar sign, so the shared amount fragment is required.
class SynchronyParser implements MailParser {
  @override
  String get institution => 'synchrony';
  @override
  int get version => 3;

  static final RegExp _amount = RegExp(
    r'Purchase Amount:\s*\$\s*([\d,]+\.\d{2})',
    caseSensitive: false,
  );
  // Fallback: the alert's heading states the amount and merchant in prose when
  // the labeled table does not survive the HTML-to-text conversion.
  static final RegExp _heading = RegExp(
    r'made a purchase of\s*\$\s*([\d,]+\.\d{2})\s+from\s+([^.\n]{2,60})',
    caseSensitive: false,
  );
  static final RegExp _date = RegExp(
    r'Purchase Date:\s*(\d{2}/\d{2}/\d{4})',
    caseSensitive: false,
  );
  static final RegExp _merchant = RegExp(
    r'Merchant Info:\s*([^\n]+)',
    caseSensitive: false,
  );
  static final RegExp _acct =
      RegExp(r'Account ending in:\s*(\d+)', caseSensitive: false);
  static final RegExp _balance =
      RegExp(r'Your Balance:\s*' + amountFragment, caseSensitive: false);

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    final last4 = _acct.firstMatch(email.text)?.group(1);

    if (kind == ParseKind.txn) {
      final table = _amount.firstMatch(email.text);
      final heading = _heading.firstMatch(email.text);
      final amountStr = table?.group(1) ?? heading?.group(1);
      if (amountStr == null) throw ParseError('no Synchrony purchase amount');
      final dateMatch = _date.firstMatch(email.text);
      final merchant = _merchant.firstMatch(email.text)?.group(1)?.trim() ??
          heading?.group(2)?.trim();
      return ParseResult(transactions: [
        ParsedTransaction(
          last4: last4,
          amountCents: -centsFromString(amountStr),
          occurredAt: dateMatch != null
              ? parseAlertDate(dateMatch.group(1)!)
              : email.date,
          merchantRaw: merchant,
          isPending: true, // nothing marks these posted
        ),
      ]);
    }

    final bal = _balance.firstMatch(email.text);
    if (bal == null) throw ParseError('no Synchrony statement balance');
    return ParseResult(balances: [
      ParsedBalance(
        last4: last4,
        statedCents: statedCentsFromMatch(bal),
        asOf: email.date, // no closing date stated; ingest applies close day
        asOfIsExact: false,
      ),
    ]);
  }
}
