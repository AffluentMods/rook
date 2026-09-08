import '../email_view.dart';
import '../parser.dart';

/// American Express "Large Purchase Approved" alerts.
///
/// Three traps this template sets. The account number is five digits, so any
/// four-character assumption rejects every message. The $2.00 in the
/// body is the alert threshold, not the amount, so the amount must be anchored
/// on the trailing asterisk that only the purchase figure carries. The merchant
/// sits on its own line above the amount with no label, so it is read as the
/// last non-empty line before the asterisked figure.
class AmexParser implements MailParser {
  @override
  String get institution => 'amex';
  @override
  int get version => 2;

  static final RegExp _acct =
      RegExp(r'Account Ending:\s*(\d+)', caseSensitive: false);
  static final RegExp _amount = RegExp(r'\$\s*([\d,]+\.\d{2})\*');
  static final RegExp _date =
      RegExp(r'[A-Za-z]{3,9},\s+([A-Za-z]{3,9}\s+\d{1,2},\s+\d{4})');

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    // The statement-ready email carries no balance until the account's balance
    // preference is enabled, so it legitimately produces nothing. This is not a
    // failure and must not raise a queue item.
    if (kind == ParseKind.balance) return const ParseResult();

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
        last4: _acct.firstMatch(email.text)?.group(1),
        amountCents: -centsFromString(amount.group(1)!),
        occurredAt:
            dateMatch != null ? parseAlertDate(dateMatch.group(1)!) : email.date,
        merchantRaw: merchant,
        isPending: true, // the asterisk footnote states the figure may not be final
      ),
    ]);
  }
}
