import '../email_view.dart';
import '../parser.dart';

/// American Express "Large Purchase Approved" alerts and the weekly account
/// snapshot.
///
/// Three traps the purchase alert sets. The account number is five digits, so
/// any four-character assumption rejects every message. The $2.00 in the
/// body is the alert threshold, not the amount, so the amount must be anchored
/// on the trailing asterisk that only the purchase figure carries. The merchant
/// sits on its own line above the amount with no label, so it is read as the
/// last non-empty line before the asterisked figure.
///
/// The snapshot states a balance and its date ("As of Thu, Nov 14" ... "Total
/// balance: $196.91"), the date without a year. The total, not the statement
/// balance, is the anchor: it includes charges and payments since the close.
class AmexParser implements MailParser {
  @override
  String get institution => 'amex';
  @override
  int get version => 4;

  static final RegExp _acct =
      RegExp(r'Account Ending:\s*(\d+)', caseSensitive: false);
  static final RegExp _amount = RegExp(r'\$\s*([\d,]+\.\d{2})\*');
  static final RegExp _date =
      RegExp(r'[A-Za-z]{3,9},\s+([A-Za-z]{3,9}\s+\d{1,2},\s+\d{4})');
  static final RegExp _totalLabel =
      RegExp(r'Total balance', caseSensitive: false);
  static final RegExp _total =
      RegExp(r'Total balance:?\s*' + amountFragment, caseSensitive: false);
  static final RegExp _asOf = RegExp(
      r'\bAs of\s+((?:[A-Za-z]{3,9},?\s+)?[A-Za-z]{3,9}\.?\s+\d{1,2}(?:,\s+\d{4})?)',
      caseSensitive: false);

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    if (kind == ParseKind.balance) return _balance(email);

    final amount = _amount.firstMatch(email.text);
    if (amount == null) throw ParseError('no Amex asterisked amount');

    // The merchant is the last non-empty line before the asterisked amount.
    final before = email.text.substring(0, amount.start);
    final lines = before
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) throw ParseError('no Amex merchant line');
    final merchant = lines.last;

    final dateMatch = _date.firstMatch(email.text);
    return ParseResult(transactions: [
      ParsedTransaction(
        last4: _account(email),
        amountCents: -centsFromString(amount.group(1)!),
        occurredAt:
            dateMatch != null ? parseAlertDate(dateMatch.group(1)!) : email.date,
        merchantRaw: merchant,
        isPending: true, // the asterisk footnote states the figure may not be final
      ),
    ]);
  }

  /// The card's account number, which every Amex alert prints. Required: one
  /// Amex login can hold several cards, and a message without it cannot be
  /// placed on any one of them.
  String _account(EmailView email) {
    final acct = _acct.firstMatch(email.text)?.group(1);
    if (acct == null) throw ParseError('no Amex account number');
    return acct;
  }

  /// The snapshot's total balance. Amex leaves balances out of its emails
  /// until the account's balance preference is on: then the statement email
  /// and the snapshot carry no figure, which legitimately produces nothing and
  /// must not raise a queue item. A "Total balance" label with no readable
  /// amount is a changed template, and does fail.
  ParseResult _balance(EmailView email) {
    final total = _total.firstMatch(email.text);
    if (total == null) {
      if (_totalLabel.hasMatch(email.text)) {
        throw ParseError('no Amex total balance amount');
      }
      return const ParseResult();
    }
    final asOf = _asOf.firstMatch(email.text);
    return ParseResult(balances: [
      ParsedBalance(
        last4: _account(email),
        statedCents: statedCentsFromMatch(total),
        // Without a stated date the figure is current as of the message, not a
        // statement's closing figure, so it is exact either way.
        asOf: asOf != null
            ? parseYearlessDate(asOf.group(1)!, email.date)
            : email.date,
        asOfIsExact: true,
      ),
    ]);
  }
}
