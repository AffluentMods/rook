import 'package:flutter_test/flutter_test.dart';
import 'package:rook/ingest/email_view.dart';
import 'package:rook/ingest/parser.dart';
import 'package:rook/ingest/parsers/amex.dart';
import 'package:rook/ingest/parsers/capital_one.dart';
import 'package:rook/ingest/parsers/citi.dart';
import 'package:rook/ingest/parsers/sound_cu.dart';
import 'package:rook/ingest/parsers/synchrony.dart';
import 'package:rook/ingest/registry.dart';

// Synthetic fixtures: real issuer template shapes with fake amounts, merchants,
// dates, and card numbers so no real account data lands in the repo.

EmailView _email(String text, {DateTime? date}) => EmailView(
      fromAddress: 'test@example.com',
      subject: 'alert',
      text: text,
      date: date ?? DateTime(2026, 1, 1, 10),
    );

void main() {
  group('transactions', () {
    test('amex reads the account, merchant line, and asterisked amount', () {
      const text = 'Account Ending: 55555\n'
          'this purchase was more than \$2.00.\n'
          'FAKE MART\n'
          '\$12.34*\n'
          'Mon, Jan 5, 2026';
      final r = AmexParser().parse(_email(text), ParseKind.txn);
      final t = r.transactions.single;
      expect(t.last4, '55555'); // five digits, not four
      expect(t.amountCents, -1234); // not -200, the threshold
      expect(t.merchantRaw, 'FAKE MART');
      expect(t.occurredAt.day, 5);
      expect(t.isPending, isTrue);
    });

    test('amex throws when no account number is present', () {
      const text = 'this purchase was more than \$2.00.\n'
          'FAKE MART\n'
          '\$12.34*\n'
          'Mon, Jan 5, 2026';
      expect(() => AmexParser().parse(_email(text), ParseKind.txn),
          throwsA(isA<ParseError>()));
    });

    test('capital one emits each card by its last4', () {
      const cardA = 'About your Credit Card ending in 1111\n'
          'on Jan. 6, 2026, at Test Merchant, a pending authorization or '
          'purchase in the amount of \$56.78 was placed or charged.';
      final t1 = CapitalOneParser().parse(_email(cardA), ParseKind.txn).transactions.single;
      expect(t1.last4, '1111');
      expect(t1.amountCents, -5678);
      expect(t1.merchantRaw, 'Test Merchant');
      expect(t1.occurredAt.day, 6);

      const cardB = 'About your Credit Card ending in 2222\n'
          'on May 3, 2026, at Spotify, a pending authorization or purchase in '
          'the amount of \$7.72 was placed or charged.';
      final t2 = CapitalOneParser().parse(_email(cardB), ParseKind.txn).transactions.single;
      expect(t2.last4, '2222'); // a different card is a different account
      expect(t2.occurredAt.month, 5); // May, not abbreviated, still parses
    });

    test('capital one throws when no last4 is present', () {
      const text = 'About your Credit Card\n'
          'on Jan. 6, 2026, at X, a pending authorization or purchase in the '
          'amount of \$1.00 was placed.';
      expect(() => CapitalOneParser().parse(_email(text), ParseKind.txn),
          throwsA(isA<ParseError>()));
    });

    test('sound cu loops every deposit row and reads status and id', () {
      const text = 'Large Deposit Alert for CASH BACK CHECKING *000\n'
          'ACH_CREDIT \$99.99 Deposit ACH FOO TYPE: PAYROLL ID: 1364227403 CO: FOO 01/07/2026 POSTED\n'
          'ACH_CREDIT \$12.00 Deposit ACH BAR TYPE: MISC ID: 42 CO: BAR 01/07/2026 POSTED';
      final r = SoundCuParser().parse(_email(text), ParseKind.txn);
      expect(r.transactions, hasLength(2));
      final t = r.transactions.first;
      expect(t.amountCents, 9999); // ACH_CREDIT is positive
      expect(t.isPending, isFalse); // POSTED
      expect(t.externalId, '1364227403');
      expect(t.descriptionRaw, contains('PAYROLL'));
    });

    test('sound cu withdrawal rows name the card they pay', () {
      // As the alert's HTML table extracts: a minus on the amount, and cells
      // that can wrap onto their own lines.
      const text = 'Large Withdrawal posted to CASH BACK CHECKING *000\n'
          'Transaction Type Transaction Amount Description Date Posted Status\n'
          'WITHDRAWAL -\$692.21 Withdrawal ACH CAPITAL ONE TYPE: MOBILE PMT\n'
          'ID: 1234567890 CO: CAPITAL ONE NAME: TEST PERSON 11/27/2026 POSTED\n'
          'WITHDRAWAL -\$328.23 Withdrawal ACH CITI CARD ONLINE TYPE: PAYMENT '
          'ID: CITICTP CO: CITI CARD ONLINE NAME: TEST PERSON 11/27/2026 POSTED\n'
          'WITHDRAWAL -\$2.20 Withdrawal ACH PAYPAL TYPE: PURCHASE '
          'ID: PAYPALSI77 CO: PAYPAL NAME: TEST PERSON 11/27/2026 POSTED';
      final r = SoundCuParser().parse(_email(text), ParseKind.txn);
      expect(r.transactions.map((t) => t.amountCents), [-69221, -32823, -220]);
      expect(r.transactions.map((t) => t.paysInstitution),
          ['capital_one', 'citi', null]);
      expect(r.transactions.map((t) => t.merchantRaw),
          ['Capital One', 'Citi', 'Paypal']);
      expect(r.transactions.first.externalId, '1234567890');
      expect(r.transactions[1].externalId, isNull); // not a per-payment id
      expect(r.transactions.every((t) => t.last4 == '000'), isTrue);
      expect(r.transactions.every((t) => !t.isPending), isTrue);
    });

    test('synchrony parses the table, not the heading, and drops the city', () {
      const text = 'You made a purchase of \$9.99 from TEST STORE.\n'
          'Account ending in: 0000\n'
          'Purchase Amount: \$23.00\n'
          'Purchase Date: 01/08/2026\n'
          'Purchase Type: Card Not Present\n'
          'Merchant Info: TEST STORE\n'
          'SEATTLE, Washington';
      final t = SynchronyParser().parse(_email(text), ParseKind.txn).transactions.single;
      expect(t.amountCents, -2300); // the table amount, not the heading 9.99
      expect(t.merchantRaw, 'TEST STORE'); // no city appended
      expect(t.occurredAt.day, 8);
    });

    test('synchrony falls back to the heading when the table is absent', () {
      const text = 'You made a purchase of \$14.90 from AUTOZONE.\n'
          'Account ending in: 0000';
      final t = SynchronyParser()
          .parse(_email(text), ParseKind.txn)
          .transactions
          .single;
      expect(t.amountCents, -1490);
      expect(t.merchantRaw, 'AUTOZONE');
    });

    test('citi payment is a positive transfer with the confirmation as id', () {
      const text = 'Card ending in  4444\n'
          'We received the \$45.67 payment and credited the card account.\n'
          'Please keep this confirmation number for your records: 0542.';
      final t = CitiParser()
          .parse(_email(text, date: DateTime(2026, 1, 9, 10)), ParseKind.payment)
          .transactions
          .single;
      expect(t.amountCents, 4567);
      expect(t.isPayment, isTrue);
      expect(t.externalId, '0542');
      expect(t.occurredAt.day, 9);
    });
  });

  group('balances', () {
    test('capital one table form, minimum payment ignored', () {
      const text = 'About your Credit Card ending in 1111\n'
          'Statement balance:\n'
          '\$910.72\n'
          'Minimum payment: \$27.00\n'
          'Payment due date: September 17, 2026.';
      final b = CapitalOneParser().parse(_email(text), ParseKind.balance).balances.single;
      expect(b.last4, '1111');
      expect(b.statedCents, 91072); // not 2700
      expect(b.asOfIsExact, isFalse);
    });

    test('capital one prose form parses a zero balance', () {
      const text = 'About your Credit Card ending in 2222\n'
          'Your statement is available online. Your statement balance is \$0.00, '
          'and no payment is due at this time.';
      final b = CapitalOneParser().parse(_email(text), ParseKind.balance).balances.single;
      expect(b.last4, '2222');
      expect(b.statedCents, 0); // zero is a valid balance
    });

    test('capital one balance summary reads the dated prose', () {
      const text = 'Savor Credit Card...1111\n'
          'Your balance is \$23.45\n'
          'ALEX,\n'
          'As requested, we are notifying you that as of September 18, 2026, '
          'your Savor Credit\nCard balance is \$23.45. This balance does not '
          'reflect pending transactions.';
      final b = CapitalOneParser()
          .parse(_email(text, date: DateTime(2026, 9, 18, 11)), ParseKind.balance)
          .balances
          .single;
      expect(b.last4, '1111'); // from "Card...1111", no "ending in" present
      expect(b.statedCents, 2345);
      expect(b.asOfIsExact, isTrue);
      expect(b.asOf.month, 9);
      expect(b.asOf.day, 18);
    });

    test('capital one balance summary takes an ellipsis and a zero balance', () {
      final ellipsis = String.fromCharCode(0x2026);
      final text = 'Quicksilver Credit Card${ellipsis}2222\n'
          'Your balance is \$0.00\n'
          'as of September 18, 2026, your Quicksilver Credit Card balance is '
          '\$0.00.';
      final b = CapitalOneParser()
          .parse(_email(text), ParseKind.balance)
          .balances
          .single;
      expect(b.last4, '2222');
      expect(b.statedCents, 0);
    });

    test('capital one balance summary falls back to its headline', () {
      const text = 'Savor Credit Card...1111\n'
          'Your balance is \$23.45';
      final sent = DateTime(2026, 9, 18, 11);
      final b = CapitalOneParser()
          .parse(_email(text, date: sent), ParseKind.balance)
          .balances
          .single;
      expect(b.statedCents, 2345);
      expect(b.asOf, sent); // current as of the message, not a closing figure
      expect(b.asOfIsExact, isTrue); // so no statement close day is applied
    });

    test('capital one throws when neither balance form matches', () {
      const text = 'About your Credit Card ending in 1111\n'
          'Your statement is available online.';
      expect(() => CapitalOneParser().parse(_email(text), ParseKind.balance),
          throwsA(isA<ParseError>()));
    });

    test('citi keeps the stated minus and its exact closing date', () {
      const text = 'Card ending in  4444\n'
          'Your statement ending on Aug 27, 2026 is ready.\n'
          'Payment Due Date: Wednesday, September 23, 2026\n'
          'Statement Balance: -\$180.48\n'
          'Minimum Payment Due: \$0.00';
      final b = CitiParser()
          .parse(_email(text, date: DateTime(2026, 8, 29, 9)), ParseKind.balance)
          .balances
          .single;
      expect(b.statedCents, -18048); // sign captured; flip happens at ingest
      expect(b.asOfIsExact, isTrue);
      expect(b.asOf.month, 8);
      expect(b.asOf.day, 27);
    });

    test('citi weekly balance alert carries an exact as-of date', () {
      const text = 'Your weekly account balance alert\n'
          'Card ending in 4444\n'
          'Your account balance as of September 4, 2026 is\n\$62.39';
      final b = CitiParser().parse(_email(text), ParseKind.balance).balances.single;
      expect(b.statedCents, 6239); // stated positive; credit flip is at ingest
      expect(b.asOfIsExact, isTrue);
      expect(b.asOf.month, 9);
      expect(b.asOf.day, 4);
    });

    test('synchrony handles the space after the dollar sign', () {
      const text = 'Account ending in: 0000\n'
          'Your Balance: \$ 325.01\n'
          'Minimum Payment Due: \$ 29.00\n'
          'Payment Due Date: 09/25/2026';
      final b = SynchronyParser().parse(_email(text), ParseKind.balance).balances.single;
      expect(b.statedCents, 32501); // not the 29.00 minimum
    });

    test('sound cu weekly and low-balance share one pattern', () {
      const weekly = 'Balance Update for CASH BACK CHECKING *000\n'
          'Your current balance is \$383.39.';
      expect(
          SoundCuParser().parse(_email(weekly), ParseKind.balance).balances.single.statedCents,
          38339);

      const low = 'You requested to be notified when CASH BACK CHECKING *000 '
          'falls below \$100.00.\n'
          'The current balance is \$50.44.';
      expect(
          SoundCuParser().parse(_email(low), ParseKind.balance).balances.single.statedCents,
          5044); // not the 100.00 threshold
    });

    test('amex snapshot reads the total balance and its yearless date', () {
      const text = 'Account ending: 55555\n'
          'See your account at a glance\n'
          'As of Thu, Sep 17\n'
          'Statement balance:\n'
          '\$120.00\n'
          'closing date Mon, Sep 14\n'
          'Recent payments & credits:\n'
          '\$20.00\n'
          'Recent charges:\n'
          '\$45.50\n'
          'since Tue, Sep 15\n'
          'Total balance:\n'
          '\$145.50\n'
          'Payment due:\n'
          '\$0.00';
      final b = AmexParser()
          .parse(_email(text, date: DateTime(2026, 9, 18, 7)), ParseKind.balance)
          .balances
          .single;
      expect(b.last4, '55555');
      expect(b.statedCents, 14550); // the total, not the statement balance
      expect(b.asOf, DateTime(2026, 9, 17, 12));
      expect(b.asOfIsExact, isTrue);
    });

    test('amex snapshot without balances is a quiet no-op', () {
      const text = 'Account ending: 55555\n'
          'See your account at a glance\n'
          'Want to see your balance here? Update your alert preferences.';
      expect(
          AmexParser().parse(_email(text), ParseKind.balance).isEmpty, isTrue);
    });

    test('amex snapshot with a total label but no amount fails', () {
      const text = 'Account ending: 55555\nTotal balance:\nsee online';
      expect(() => AmexParser().parse(_email(text), ParseKind.balance),
          throwsA(isA<ParseError>()));
    });

    test('amex statement is a no-op until a balance is present', () {
      const text = 'Account Ending: 55555\n'
          'Payment due date:\n'
          'Sunday, September 27, 2026';
      final r = AmexParser().parse(_email(text), ParseKind.balance);
      expect(r.isEmpty, isTrue); // empty, and no throw
    });
  });

  group('routing', () {
    final registry = ParserRegistry();

    test('a transaction and a statement route to different kinds', () {
      final txn = registry.route('capitalone@notification.capitalone.com',
          'A new transaction was charged to your account');
      final bal = registry.route('capitalone@notification.capitalone.com',
          'Your Credit Card statement is ready');
      expect(txn?.kind, ParseKind.txn);
      expect(bal?.kind, ParseKind.balance);
    });

    test('the capital one balance summary routes as a balance', () {
      final m = registry.route('capitalone@notification.capitalone.com',
          'Your requested balance summary');
      expect(m?.kind, ParseKind.balance);
    });

    test('a failed plain rendering falls back to the HTML one', () {
      final m = registry.route(
          'alerts@info6.citi.com', 'Your weekly account balance alert')!;
      final email = EmailView(
        fromAddress: 'alerts@info6.citi.com',
        subject: 'Your weekly account balance alert',
        text: 'Card ending in 4444\nSign in to see your balance.',
        date: DateTime(2026, 9, 5, 9),
        alternateText: 'Card ending in 4444\n'
            'Your account balance as of September 4, 2026 is \$62.39',
      );
      expect(m.parse(email).balances.single.statedCents, 6239);
    });

    test('the first failure is reported when both renderings fail', () {
      final m = registry.route(
          'alerts@info6.citi.com', 'Your weekly account balance alert')!;
      final email = EmailView(
        fromAddress: 'alerts@info6.citi.com',
        subject: 'Your weekly account balance alert',
        text: 'plain part',
        date: DateTime(2026, 9, 5, 9),
        alternateText: 'html part',
      );
      expect(
          () => m.parse(email),
          throwsA(isA<ParseError>()
              .having((e) => e.message, 'message', 'no Citi balance')));
    });

    test('the amex snapshot routes as a balance, whatever the apostrophe', () {
      final curly = String.fromCharCode(0x2019);
      for (final subject in [
        "Here's your weekly account snapshot",
        'Here${curly}s your weekly account snapshot',
      ]) {
        final m = registry.route(
            'AmericanExpress@welcome.americanexpress.com', subject);
        expect(m?.kind, ParseKind.balance, reason: subject);
      }
    });

    test('the amex statement subject matches across a month change', () {
      for (final subject in [
        'Important Notice: Your October 2026 Statement',
        'Important Notice: Your November 2026 Statement',
        'Important Notice: Your December 2026 Statement',
      ]) {
        final m = registry.route(
            'AmericanExpress@welcome.americanexpress.com', subject);
        expect(m?.kind, ParseKind.balance, reason: subject);
      }
    });

    test('a known sender with an unknown subject is a no-op, not an error', () {
      const from = 'noreply@soundcu.com';
      expect(registry.route(from, 'A withdrawal was made'), isNull);
      expect(registry.senderKnown(from), isTrue);
    });

    test('the sound cu withdrawal alert routes as transactions', () {
      final m = registry.route('noreply@soundcu.com',
          'Large Withdrawal Alert for CASH BACK CHECKING');
      expect(m?.parser.institution, 'sound_cu');
      expect(m?.kind, ParseKind.txn);
    });

    test('an unknown sender is not known', () {
      expect(registry.senderKnown('someone@example.com'), isFalse);
    });
  });

  group('helpers', () {
    test('the sign rule flips only credit accounts', () {
      expect(storedBalanceCents(isCredit: true, statedCents: 91072), -91072);
      expect(storedBalanceCents(isCredit: true, statedCents: -18048), 18048);
      expect(storedBalanceCents(isCredit: false, statedCents: 38339), 38339);
      expect(storedBalanceCents(isCredit: true, statedCents: 0), 0);
    });

    test('closing date resolution selects the month and clamps short ones', () {
      // Email on the 3rd with a close day of 28 belongs to the previous month.
      final prev = resolveClosingDate(DateTime(2026, 9, 3, 9), 28);
      expect(prev.month, 8);
      expect(prev.day, 28);
      // A March email with a close day of 31 resolves to February and clamps
      // to the 28th (2026 is not a leap year).
      final feb = resolveClosingDate(DateTime(2026, 3, 3, 9), 31);
      expect(feb.month, 2);
      expect(feb.day, 28);
      // Close day at or before the email day stays in the same month.
      final same = resolveClosingDate(DateTime(2026, 9, 25, 9), 24);
      expect(same.month, 9);
      expect(same.day, 24);
    });

    test('a yearless date lands at or before the message', () {
      expect(parseYearlessDate('Thu, Sep 17', DateTime(2026, 9, 18, 7)),
          DateTime(2026, 9, 17, 12));
      // A January snapshot for late December belongs to the previous year.
      expect(parseYearlessDate('Tue, Dec 29', DateTime(2027, 1, 2, 7)),
          DateTime(2026, 12, 29, 12));
      // Sent the same morning: noon that day, not a year back.
      expect(parseYearlessDate('Nov 14', DateTime(2026, 11, 14, 6)),
          DateTime(2026, 11, 14, 12));
      // A stated year wins.
      expect(parseYearlessDate('Nov 14, 2025', DateTime(2026, 11, 14, 6)),
          DateTime(2025, 11, 14, 12));
    });

    test('cents parse without floating point error', () {
      expect(centsFromString('1,821.21'), 182121);
      expect(centsFromString('0.00'), 0);
      expect(centsFromString('325.01'), 32501);
    });
  });
}
