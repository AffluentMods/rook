import '../email_view.dart';
import '../parser.dart';

/// Sound Credit Union deposit and withdrawal alerts, and weekly balance
/// summaries.
///
/// A deposit alert renders a table and can carry more than one row, so every
/// row is looped rather than taking the first. The sign comes from the
/// transaction type, never from the subject, which varies. The Status column
/// drives whether a row is pending, and the ACH `ID:` is a stable external id.
/// The weekly summary states a single depository balance, which is not negated.
class SoundCuParser implements MailParser {
  @override
  String get institution => 'sound_cu';
  @override
  int get version => 2;

  static final RegExp _row = RegExp(
    r'(ACH_CREDIT|ACH_DEBIT|ACH_WITHDRAWAL|CREDIT|DEBIT|WITHDRAWAL|DEPOSIT)'
    r'\s+\$\s*([\d,]+\.\d{2})(.*?)(\d{2}/\d{2}/\d{4})\s+(POSTED|PENDING|SETTLED)',
    caseSensitive: false,
  );
  static final RegExp _type = RegExp(r'TYPE:\s*([A-Za-z]+)', caseSensitive: false);
  static final RegExp _extId = RegExp(r'ID:\s*(\d+)', caseSensitive: false);
  // The account renders as a name followed by "*NNN" (e.g. "CASH BACK CHECKING
  // *210"); the digits identify the account so a second Sound CU account routes
  // on its own.
  static final RegExp _account = RegExp(r'\*(\d{3,})');
  static final RegExp _balance = RegExp(
    r'current balance is\s*' + amountFragment,
    caseSensitive: false,
  );

  bool _isDebit(String type) {
    final t = type.toUpperCase();
    return t.contains('DEBIT') || t.contains('WITHDRAWAL');
  }

  @override
  ParseResult parse(EmailView email, ParseKind kind) {
    final last4 = _account.firstMatch(email.text)?.group(1);

    if (kind == ParseKind.txn) {
      final rows = _row.allMatches(email.text).toList();
      if (rows.isEmpty) throw ParseError('no Sound CU transaction rows');
      final txns = <ParsedTransaction>[];
      for (final m in rows) {
        final type = m.group(1)!;
        final magnitude = centsFromString(m.group(2)!);
        final memo = m.group(3)!.trim();
        final posted = m.group(5)!.toUpperCase() == 'POSTED';
        final typeLabel = _type.firstMatch(memo)?.group(1);
        txns.add(ParsedTransaction(
          last4: last4,
          amountCents: _isDebit(type) ? -magnitude : magnitude,
          occurredAt: parseAlertDate(m.group(4)!),
          merchantRaw: typeLabel != null ? _titleCase(typeLabel) : 'Deposit',
          descriptionRaw: '$type $memo',
          isPending: !posted,
          externalId: _extId.firstMatch(memo)?.group(1),
        ));
      }
      return ParseResult(transactions: txns);
    }

    final bal = _balance.firstMatch(email.text);
    if (bal == null) throw ParseError('no Sound CU balance line');
    return ParseResult(balances: [
      ParsedBalance(
        last4: last4,
        statedCents: statedCentsFromMatch(bal), // depository: not negated at ingest
        asOf: email.date,
        asOfIsExact: false,
      ),
    ]);
  }

  String _titleCase(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1).toLowerCase();
}
