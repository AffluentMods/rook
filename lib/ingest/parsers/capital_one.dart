import '../email_view.dart';
import '../parser.dart';

/// Capital One transaction alerts, statement-ready emails, and the weekly
/// balance summary.
///
/// One sender, but potentially several cards, distinguished only by the last4 in
/// the body, never by the display name in the subject. Transaction alerts state
/// an authorization ("a pending authorization or purchase in the amount of
/// $59.07"); statements state a balance ("Statement balance: $910.72"); the
/// balance summary states a balance with its date ("as of September 18, 2026,
/// your Savor Credit Card balance is $15.64"). The templates share no
/// distinguishing line, so trying each pattern is unambiguous. A missing last4
/// is a ParseError, never a guess: attributing a transaction to the wrong card
/// would corrupt two accounts at once.
class CapitalOneParser implements MailParser {
  @override
  String get institution => 'capital_one';
  @override
  int get version => 4;

  // "ending in 1234" in alerts and statements; "Savor Credit Card...1234" in the
  // balance summary, with three dots or an ellipsis character.
  static final RegExp _last4 = RegExp(
      r'(?:ending in\s+|(?:\.{3}|\u2026)\s*)(\d{4})\b',
      caseSensitive: false);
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
  // The balance summary: prose with an exact date, and its headline alone for a
  // rendering that words the prose differently.
  static final RegExp _summary = RegExp(
    r'as of\s+(?<date>[A-Za-z]{3,9}\.?\s+\d{1,2},\s+\d{4}),?\s+your\b[^$]{0,80}?\bbalance is\s*' +
        amountFragment,
    caseSensitive: false,
  );
  static final RegExp _headline =
      RegExp(r'your balance is\s*' + amountFragment, caseSensitive: false);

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

    final summary = _summary.firstMatch(email.text);
    if (summary != null) {
      return ParseResult(balances: [
        ParsedBalance(
          last4: last4,
          statedCents: statedCentsFromMatch(summary),
          asOf: parseAlertDate(summary.namedGroup('date')!),
          asOfIsExact: true,
        ),
      ]);
    }

    final bal = _balTable.firstMatch(email.text) ??
        _balProse.firstMatch(email.text);
    if (bal != null) {
      return ParseResult(balances: [
        ParsedBalance(
          last4: last4,
          statedCents: statedCentsFromMatch(bal), // zero is a valid balance
          asOf: email.date, // no closing date stated; ingest applies close day
          asOfIsExact: false,
        ),
      ]);
    }

    // A summary headline without its dated prose: the balance is current as of
    // the message, not a statement's closing figure, so no close day applies.
    final headline = _headline.firstMatch(email.text);
    if (headline == null) throw ParseError('no Capital One balance');
    return ParseResult(balances: [
      ParsedBalance(
        last4: last4,
        statedCents: statedCentsFromMatch(headline),
        asOf: email.date,
        asOfIsExact: true,
      ),
    ]);
  }
}
