import '../email_view.dart';
import '../parser.dart';

/// Capital One transaction alerts and statement-ready emails.
///
/// One sender, but potentially several cards, distinguished only by the last4 in
/// the body, never by the display name in the subject. Transaction alerts state
/// an authorization ("a pending authorization or purchase in the amount of
/// $59.07"); statements state a balance ("Statement balance: $910.72"). The two
/// templates share no distinguishing line, so trying both patterns is
/// unambiguous. A missing last4 is a ParseError, never a guess: attributing a
/// transaction to the wrong card would corrupt two accounts at once.
class CapitalOneParser implements MailParser {
  @override
  String get institution => 'capital_one';
  @override
  int get version => 3;

  static final RegExp _last4 = RegExp(r'ending in\s+(\d{4})', caseSensitive: false);
  static final RegExp _txn = RegExp(
    r'on\s+(?<date>[A-Za-z]{3,9}\.?\s+\d{1,2},\s+\d{4}),\s+at\s+(?<merchant>[^,\n]+?),'
    r'[\s\S]*?amount of\s+\$\s*(?<amt>[\d,]+\.\d{2})',
    caseSensitive: false,
  );
  // Two body forms from the same sender and subject shape: a labeled table and
  // prose ("statement balance is $0.00"). Try both.
  static final RegExp _balTable =
      RegExp(r'Statement\s+balance:\s*' + amountFragment, caseSensitive: false);
  static final RegExp _balProse =
      RegExp(r'statement balance is\s*' + amountFragment, caseSensitive: false);

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    final last4 = _last4.firstMatch(email.text)?.group(1);
    if (last4 == null) throw ParseError('no Capital One last4');

    if (kind == ParseKind.txn) {
      final txn = _txn.firstMatch(email.text);
      if (txn == null) throw ParseError('no Capital One transaction line');
      return ParseResult(transactions: [
        ParsedTransaction(
          last4: last4,
          amountCents: -centsFromString(txn.namedGroup('amt')!),
          occurredAt: parseAlertDate(txn.namedGroup('date')!),
          merchantRaw: txn.namedGroup('merchant')!.trim(),
          isPending: true,
        ),
      ]);
    }

    final bal = _balTable.firstMatch(email.text) ??
        _balProse.firstMatch(email.text);
    if (bal == null) throw ParseError('no Capital One statement balance');
    return ParseResult(balances: [
      ParsedBalance(
        last4: last4,
        statedCents: statedCentsFromMatch(bal), // zero is a valid balance
        asOf: email.date, // no closing date stated; ingest applies close day
        asOfIsExact: false,
      ),
    ]);
  }
}
