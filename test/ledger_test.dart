import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:rook/data/ledger_repository.dart';
import 'package:rook/data/rook_database.dart';
import 'package:rook/ingest/email_view.dart';
import 'package:rook/ingest/push.dart';
import 'package:rook/ingest/registry.dart';
import 'package:rook/models/account.dart';
import 'package:rook/models/transaction.dart';

// Ledger behavior over a real SQLite database in a temp directory, driven
// through the same ingest entry point sync uses. Fake card numbers and amounts.

final _longDate = DateFormat('MMMM d, y', 'en_US');

EmailView _citiWeekly(DateTime asOf, String amount) => EmailView(
      fromAddress: 'alerts@info6.citi.com',
      subject: 'Your weekly account balance alert',
      text: 'Card ending in 4444\n'
          'Your account balance as of ${_longDate.format(asOf)} is \$$amount',
      date: asOf.add(const Duration(hours: 9)),
    );

final _alertDate = DateFormat('EEE, MMM d, y', 'en_US');

EmailView _amexPurchase(String account, String amount, DateTime when) =>
    EmailView(
      fromAddress: 'AmericanExpress@welcome.americanexpress.com',
      subject: 'Large Purchase Approved',
      text: 'Account Ending: $account\n'
          'this purchase was more than \$2.00.\n'
          'TEST STORE\n'
          '\$$amount*\n'
          '${_alertDate.format(when)}',
      date: when,
    );

EmailView _citiStatement(DateTime closing, String amount, DateTime sent) =>
    EmailView(
      fromAddress: 'citicards@info6.citi.com',
      subject: 'Your statement is now available',
      text: 'Card ending in 4444\n'
          'Your statement ending on ${_longDate.format(closing)} is ready.\n'
          'Statement Balance: \$$amount',
      date: sent,
    );

final _slashDate = DateFormat('MM/dd/yyyy', 'en_US');

/// A Sound CU withdrawal alert, laid out as its HTML table extracts.
EmailView _soundWithdrawal(DateTime posted, String amount, String company,
        {String id = '1000000001', DateTime? sent}) =>
    EmailView(
      fromAddress: 'noreply@soundcu.com',
      subject: 'Large Withdrawal Alert for CASH BACK CHECKING',
      text: 'Large Withdrawal posted to CASH BACK CHECKING *0001\n'
          'Transaction Type Transaction Amount Description Date Posted Status\n'
          'WITHDRAWAL -\$$amount Withdrawal ACH $company TYPE: PAYMENT '
          'ID: $id CO: $company NAME: TEST PERSON '
          '${_slashDate.format(posted)} POSTED',
      date: sent ?? posted.add(const Duration(hours: 9)),
    );

EmailView _citiPaymentConfirmation(String amount, DateTime sent) => EmailView(
      fromAddress: 'citicards@info6.citi.com',
      subject: 'Your payment confirmation',
      text: 'Card ending in 4444\n'
          'We received the \$$amount payment and credited the account.',
      date: sent,
    );

void main() {
  final registry = ParserRegistry();
  late Directory dir;
  late RookDatabase db;
  late LedgerRepository repo;
  var seq = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rook_ledger_test');
    db = await RookDatabase.open(overridePath: '${dir.path}/ledger.sqlite');
    repo = LedgerRepository(db);
  });

  tearDown(() async {
    db.dispose();
    await dir.delete(recursive: true);
  });

  bool ingest(EmailView email) => repo.ingestEmail(
        externalId: 'test-${seq++}',
        rawBytes: Uint8List.fromList(utf8.encode(email.text)),
        email: email,
        registry: registry,
      );

  int citiAccount() => db.accountIdByInstitutionLast4('citi', '4444')!;

  int openQueue(String kind) =>
      db.openQueueRows().where((r) => r['kind'] == kind).length;

  test('each card number gets its own account', () {
    ingest(_amexPurchase('55555', '12.00', DateTime(2026, 9, 14, 10)));
    ingest(_amexPurchase('66666', '30.00', DateTime(2026, 9, 14, 11)));

    final first = db.accountIdByInstitutionLast4('amex', '55555');
    final second = db.accountIdByInstitutionLast4('amex', '66666');
    expect(first, isNotNull);
    expect(second, isNotNull);
    expect(first, isNot(second));
    expect(db.sumAmounts(first!), -1200);
    expect(db.sumAmounts(second!), -3000);
  });

  test('a message naming no card is not guessed onto one of two', () {
    ingest(_citiWeekly(DateTime(2026, 9, 4), '10.00')); // card 4444
    ingest(EmailView(
      fromAddress: 'alerts@info6.citi.com',
      subject: 'Your weekly account balance alert',
      text: 'Card ending in 5555\n'
          'Your account balance as of September 4, 2026 is \$20.00',
      date: DateTime(2026, 9, 4, 9),
    ));
    // A payment confirmation that prints no card number.
    ingest(EmailView(
      fromAddress: 'citicards@info6.citi.com',
      subject: 'Your payment confirmation',
      text: 'We received the \$45.67 payment and credited the account.',
      date: DateTime(2026, 9, 8, 9),
    ));

    expect(openQueue('parse_failure'), 1);
    for (final last4 in ['4444', '5555']) {
      final id = db.accountIdByInstitutionLast4('citi', last4)!;
      // Nothing booked after the opening anchors on either card.
      expect(db.sumAmounts(id, after: DateTime(2026, 9, 5)), 0);
    }
  });

  test('a balance older than the latest reconciled one books no plug', () {
    ingest(_citiWeekly(DateTime(2026, 9, 4), '62.39'));
    // The statement closed before the weekly alert already applied.
    ingest(_citiStatement(
        DateTime(2026, 8, 27), '50.00', DateTime(2026, 9, 5, 9)));

    final id = citiAccount();
    // Only the opening plug exists; reconciling the statement against the
    // newer anchor would have booked the 12.39 difference on top of it.
    expect(db.sumAmounts(id), -6239);
    final account =
        repo.accountsWithBalances().singleWhere((a) => a.id == id);
    expect(account.currentBalanceCents, -6239);
  });

  test('archived mail is re-parsed once per parser signature', () {
    // A known issuer's mail skipped as unrecognized, and one that failed.
    ingest(EmailView(
      fromAddress: 'alerts@info6.citi.com',
      subject: 'A new look for your alerts',
      text: 'marketing',
      date: DateTime(2026, 8, 28, 9),
    ));
    ingest(EmailView(
      fromAddress: 'alerts@info6.citi.com',
      subject: 'Your weekly account balance alert',
      text: 'Card ending in 4444\nbroken template',
      date: DateTime(2026, 9, 4, 9),
    ));
    expect(openQueue('parse_failure'), 1);

    // After an update, the archive reads as the fixed parser now sees it.
    final fixed = {
      'marketing': _citiWeekly(DateTime(2026, 8, 28), '40.00'),
      'Card ending in 4444\nbroken template':
          _citiWeekly(DateTime(2026, 9, 4), '62.39'),
    };
    repo.reparseArchived(registry, (raw) => fixed[utf8.decode(raw)]);

    final id = citiAccount();
    final account =
        repo.accountsWithBalances().singleWhere((a) => a.id == id);
    expect(account.currentBalanceCents, -6239);
    expect(openQueue('parse_failure'), 0);
    expect(db.metaValue('parser_signature'), registry.signature);

    // Same signature: the pass does not run again.
    var decoded = 0;
    repo.reparseArchived(registry, (raw) {
      decoded++;
      return null;
    });
    expect(decoded, 0);
  });

  test('only the newest reconcile result per account is presented', () {
    for (final day in [21, 28]) {
      ingest(_citiWeekly(DateTime(2026, 8, day), '10.00'));
    }
    ingest(_citiWeekly(DateTime(2026, 9, 4), '12.00'));

    final results = repo.drainReconcileResults();
    expect(results, hasLength(1));
    // Stated dates sit at noon, the same as parsed alert dates everywhere.
    expect(results.single.windowEnd, DateTime(2026, 9, 4, 12));
    expect(repo.drainReconcileResults(), isEmpty);
  });

  test('a months-old drift is booked without a review item', () {
    ingest(_citiWeekly(DateTime(2026, 3, 6), '10.00'));
    ingest(_citiWeekly(DateTime(2026, 3, 13), '30.00'));
    expect(openQueue('unattributed'), 0);

    final recent = DateTime.now().subtract(const Duration(days: 3));
    ingest(_citiWeekly(DateTime(recent.year, recent.month, recent.day), '90.00'));
    expect(openQueue('unattributed'), 1);
  });

  group('manual edits', () {
    final now = DateTime.now();
    DateTime daysAgo(int d) => now.subtract(Duration(days: d));

    int amexAccount() => db.accountIdByInstitutionLast4('amex', '55555')!;
    Account account(int id) =>
        repo.accountsWithBalances().singleWhere((a) => a.id == id);
    List<int> listedIds(int id) =>
        [for (final t in repo.transactions(accountId: id)) t.id];

    test('a balance set by hand shows exactly as entered', () {
      ingest(_amexPurchase('55555', '12.00', daysAgo(4)));
      final id = amexAccount();
      expect(account(id).currentBalanceCents, -1200);

      // A card's balance is entered as what is owed, and stored as debt.
      expect(repo.setBalance(id, 50000, asOf: daysAgo(3)), -48800);
      expect(account(id).currentBalanceCents, -50000);
      expect(account(id).lastObservationManual, isTrue);

      repo.addTransaction(
          accountId: id,
          amountCents: -2000,
          occurredAt: daysAgo(2),
          merchant: 'Corner Store');
      expect(account(id).currentBalanceCents, -52000);

      // The second balance books only the new difference, labeled as set by
      // hand, and raises nothing to review: the person just did the review.
      expect(repo.setBalance(id, 51000, asOf: daysAgo(1)), 1000);
      expect(account(id).currentBalanceCents, -51000);
      final adjustment = repo
          .transactions(accountId: id)
          .firstWhere((t) => t.merchant == AdjustmentKind.manual);
      expect(adjustment.amountCents, 1000);
      expect(openQueue('unattributed'), 0);
      expect(repo.drainReconcileResults(), isEmpty);

      final history = repo.balanceHistory(id);
      expect(history.map((e) => e.balanceCents), [-51000, -50000]);
      expect(history.first.isManual, isTrue);
      expect(history.last.isOpening, isTrue);
    });

    test('a balance set by hand moves no transaction across its edge', () {
      ingest(_amexPurchase('55555', '12.00', daysAgo(4)));
      final id = amexAccount();
      repo.setBalance(id, 10000, asOf: daysAgo(3));
      // Near the next balance's edge, and the size of the coming difference:
      // an email balance would shift it past the edge instead of booking.
      repo.addTransaction(
          accountId: id,
          amountCents: -2500,
          occurredAt: now.subtract(const Duration(hours: 2)),
          merchant: 'Corner Store');
      repo.setBalance(id, 10000, asOf: now.subtract(const Duration(hours: 1)));
      expect(account(id).currentBalanceCents, -10000);
    });

    test('a balance set the same morning as an email balance applies', () {
      ingest(_citiWeekly(DateTime(now.year, now.month, now.day), '62.39'));
      final id = citiAccount();
      // The email states today's date, which sits at noon; set before then.
      repo.setBalance(id, 7000,
          asOf: DateTime(now.year, now.month, now.day, 9));
      expect(account(id).currentBalanceCents, -7000);
    });

    test('a removed transaction stops counting, and undo restores it', () {
      ingest(_amexPurchase('55555', '12.00', daysAgo(2)));
      final id = amexAccount();
      final txn = repo.transactions(accountId: id).single;

      final status = repo.removeTransaction(txn.id);
      expect(account(id).currentBalanceCents, 0);
      expect(listedIds(id), isEmpty);
      expect(repo.spendSummary(from: daysAgo(30)).totalCents, 0);

      repo.restoreTransaction(txn.id, status);
      expect(account(id).currentBalanceCents, -1200);
      expect(listedIds(id), [txn.id]);
    });

    test('a corrected amount replaces the row, and its alert cannot return it',
        () {
      final purchase = _amexPurchase('55555', '12.00', daysAgo(2));
      ingest(purchase);
      final id = amexAccount();
      final original = repo.transactions(accountId: id).single;

      final corrected = repo.editTransaction(original.id, amountCents: -1500);
      expect(corrected, isNot(original.id));
      expect(db.txnById(original.id)!['status'], 'voided');
      expect(db.txnById(corrected)!['replaces_id'], original.id);
      expect(account(id).currentBalanceCents, -1500);

      // The same alert delivered again still matches the voided original.
      ingest(purchase);
      expect(listedIds(id), [corrected]);
      expect(account(id).currentBalanceCents, -1500);
    });

    test('a new name is changed in place', () {
      ingest(_amexPurchase('55555', '12.00', daysAgo(2)));
      final id = amexAccount();
      final original = repo.transactions(accountId: id).single;

      expect(repo.editTransaction(original.id, merchant: 'Corner Store'),
          original.id);
      expect(repo.transactions(accountId: id).single.merchant, 'Corner Store');
    });

    test('an added transaction counts only after the latest balance', () {
      ingest(_amexPurchase('55555', '12.00', daysAgo(4)));
      final id = amexAccount();
      repo.setBalance(id, 10000, asOf: daysAgo(2));

      repo.addTransaction(
          accountId: id,
          amountCents: -500,
          occurredAt: daysAgo(3),
          merchant: 'Before');
      expect(account(id).currentBalanceCents, -10000);

      final refund = repo.addTransaction(
          accountId: id,
          amountCents: 700,
          occurredAt: daysAgo(1),
          merchant: 'Store refund');
      expect(account(id).currentBalanceCents, -9300);
      // Money in that no rule recognizes counts as income.
      final row = db.txnById(refund)!;
      expect(row['category'], 'income');
      expect(row['source'], 'manual');
    });
  });

  group('notifications', () {
    Map<String, dynamic> capture(String uuid, String text,
            {String package = 'com.americanexpress.android.acctsvcs.us',
            DateTime? postedAt}) =>
        {
          'uuid': uuid,
          'package': package,
          'title': 'Amex',
          'text': text,
          'postedAt': (postedAt ?? DateTime.now().subtract(
                      const Duration(hours: 1)))
                  .toUtc()
                  .millisecondsSinceEpoch,
          'capturedAt': DateTime.now().toUtc().millisecondsSinceEpoch,
        };
    const snapshot = 'Account Snapshot for your account ending in 55555. '
        'Nov 13, 2026 Recent Charges: \$45.67. Outstanding Balance: \$12.34';

    test('an amex snapshot sets the card balance, once', () {
      ingest(_amexPurchase(
          '55555', '20.00', DateTime.now().subtract(const Duration(days: 3))));
      final id = db.accountIdByInstitutionLast4('amex', '55555')!;

      expect(repo.ingestPush(capture('a', snapshot)), isTrue);
      final account =
          repo.accountsWithBalances().singleWhere((a) => a.id == id);
      expect(account.currentBalanceCents, -1234);
      expect(account.lastObservationManual, isFalse);
      expect(repo.balanceHistory(id).first.source, 'push');

      // The same notification read again (found in the shade on reconnect).
      expect(repo.ingestPush(capture('a', snapshot)), isFalse);
      expect(repo.balanceHistory(id), hasLength(1));
    });

    test('a notification no template knows is kept unread, then read later',
        () {
      repo.ingestPush(capture('b', 'Your statement is ready'));
      repo.ingestPush(capture('c', 'hello', package: 'com.example.chat'));
      expect(db.accountCountForInstitution('amex'), 0);
      expect(openQueue('parse_failure'), 0);

      // A snapshot that failed is queued, and read again after an update.
      repo.ingestPush(capture('d', 'Account Snapshot for your account ending '
          'in 55555. Nov 13, 2026 Recent Charges: \$45.67.'));
      expect(openQueue('parse_failure'), 1);
      repo.reparsePushes();
      expect(db.metaValue('push_parser_signature'),
          const PushRegistry().signature);
    });
  });

  group('card payments', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime daysAgo(int d) => today.subtract(Duration(days: d));
    int balance(int id) => repo
        .accountsWithBalances()
        .singleWhere((a) => a.id == id)
        .currentBalanceCents;
    LedgerTransaction unexplained(int accountId) => repo
        .transactions(accountId: accountId)
        .singleWhere((t) => t.merchant == AdjustmentKind.unexplained);

    late int bank;
    late int card;
    setUp(() {
      bank = db.createAccount(
          slug: 'sound_cu_0001',
          displayName: 'Checking',
          institution: 'sound_cu',
          accountType: 'depository',
          last4: '0001');
      card = db.createAccount(
          slug: 'citi_4444',
          displayName: 'Citi ••4444',
          institution: 'citi',
          accountType: 'credit',
          last4: '4444');
      repo.setBalance(bank, 100000, asOf: daysAgo(10));
      repo.setBalance(card, 50000, asOf: daysAgo(10)); // 500.00 owed
      // Paid off from the bank, and no alert said so: the card's next balance
      // shows nothing owed.
      ingest(_citiWeekly(daysAgo(3), '0.00'));
    });

    test('a payment no alert reported moves the bank balance too', () {
      final adjustment = unexplained(card);
      expect(adjustment.amountCents, 50000);
      expect(balance(bank), 100000);
      expect(openQueue('unattributed'), 1);

      repo.explainAdjustmentAsTransfer(adjustment.id,
          otherAccountId: bank, amountCents: 50000);

      expect(balance(card), 0);
      expect(balance(bank), 50000);
      expect(
          repo
              .transactions(accountId: card)
              .where((t) => t.merchant == AdjustmentKind.unexplained),
          isEmpty);
      final legs = [
        for (final id in [card, bank])
          ...repo.transactions(accountId: id, includeTransfers: true)
      ].where((t) => t.isTransfer).toList();
      expect(legs.map((t) => t.amountCents), unorderedEquals([50000, -50000]));
      expect(legs.map((t) => t.transferGroupId).toSet(), hasLength(1));
      expect(openQueue('unattributed'), 0);
      expect(repo.spendSummary(from: daysAgo(30)).totalCents, 0);
    });

    test('a bank balance that already saw the payment is not charged twice',
        () {
      // The bank's own balance came after the payment and booked the drop.
      repo.setBalance(bank, 50000, asOf: daysAgo(2));
      repo.explainAdjustmentAsTransfer(unexplained(card).id,
          otherAccountId: bank, amountCents: 50000);

      expect(balance(bank), 50000);
      expect(
          repo.transactions(accountId: bank).where((t) =>
              t.isAdjustment && t.merchant == AdjustmentKind.manual),
          isEmpty);
    });

    test('part of a difference can be the payment', () {
      repo.explainAdjustmentAsTransfer(unexplained(card).id,
          otherAccountId: bank, amountCents: 30000);

      expect(balance(card), 0);
      expect(balance(bank), 70000);
      expect(unexplained(card).amountCents, 20000);
    });
  });

  group('card payments from a bank alert', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime daysAgo(int d) => today.subtract(Duration(days: d));
    int balance(int id) => repo
        .accountsWithBalances()
        .singleWhere((a) => a.id == id)
        .currentBalanceCents;
    Iterable<LedgerTransaction> unexplained(int accountId) => repo
        .transactions(accountId: accountId)
        .where((t) => t.merchant == AdjustmentKind.unexplained);
    List<LedgerTransaction> transfers(int accountId) => repo
        .transactions(accountId: accountId, includeTransfers: true)
        .where((t) => t.isTransfer)
        .toList();

    late int bank;
    late int card;
    setUp(() {
      bank = db.createAccount(
          slug: 'sound_cu_0001',
          displayName: 'Checking',
          institution: 'sound_cu',
          accountType: 'depository',
          last4: '0001');
      card = db.createAccount(
          slug: 'citi_4444',
          displayName: 'Citi ••4444',
          institution: 'citi',
          accountType: 'credit',
          last4: '4444');
      repo.setBalance(bank, 100000, asOf: daysAgo(10));
      repo.setBalance(card, 50000, asOf: daysAgo(10)); // 500.00 owed
    });

    void expectOnePayment() {
      final legs = [...transfers(card), ...transfers(bank)];
      expect(legs.map((t) => t.amountCents), unorderedEquals([50000, -50000]));
      expect(legs.map((t) => t.transferGroupId).toSet(), hasLength(1));
      expect(legs.first.transferGroupId, isNotNull);
      expect(repo.spendSummary(from: daysAgo(30)).totalCents, 0);
    }

    test('the bank alert books the card side, and the card balance agrees', () {
      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE'));

      expect(balance(bank), 50000);
      expect(balance(card), 0);
      expectOnePayment();

      ingest(_citiWeekly(daysAgo(1), '0.00'));
      expect(balance(card), 0);
      expect(unexplained(card), isEmpty);
      expect(openQueue('unattributed'), 0);
    });

    test('a card balance that already showed the payment is explained by it',
        () {
      ingest(_citiWeekly(daysAgo(3), '0.00'));
      expect(unexplained(card).single.amountCents, 50000);
      expect(openQueue('unattributed'), 1);

      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE'));

      expect(unexplained(card), isEmpty);
      expect(balance(card), 0);
      expect(balance(bank), 50000);
      expect(openQueue('unattributed'), 0);
      expectOnePayment();
    });

    test('a card balance dated before a later-read bank alert counts it once',
        () {
      // One sync reads alerts before balances, so the bank alert lands first
      // even though the card balance is older and already shows the payment.
      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE'));
      ingest(_citiWeekly(daysAgo(3), '0.00'));

      expect(balance(card), 0);
      expect(unexplained(card), isEmpty);
      expect(openQueue('unattributed'), 0);
      expectOnePayment();
    });

    test('the issuer confirmation after the bank alert is one payment', () {
      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE'));
      ingest(_citiPaymentConfirmation('500.00', daysAgo(1)));

      expect(balance(card), 0);
      expect(balance(bank), 50000);
      expectOnePayment();
    });

    test('the bank alert after the issuer confirmation is one payment', () {
      ingest(_citiPaymentConfirmation('500.00', daysAgo(3)));
      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE'));

      expect(balance(card), 0);
      expect(balance(bank), 50000);
      expectOnePayment();
    });

    test('a bank balance that already saw the withdrawal is not charged twice',
        () {
      ingest(EmailView(
        fromAddress: 'noreply@soundcu.com',
        subject: 'Your weekly summary',
        text: 'CASH BACK CHECKING *0001\nYour current balance is \$500.00',
        date: daysAgo(1),
      ));
      expect(unexplained(bank).single.amountCents, -50000);

      ingest(_soundWithdrawal(daysAgo(2), '500.00', 'CITI CARD ONLINE',
          sent: today.add(const Duration(hours: 1))));

      expect(balance(bank), 50000);
      expect(unexplained(bank), isEmpty);
      expect(balance(card), 0);
    });

    test('a withdrawal to anyone else is not a card payment', () {
      ingest(_soundWithdrawal(daysAgo(2), '2.20', 'PAYPAL'));

      expect(balance(bank), 100000 - 220);
      expect(balance(card), -50000); // still owed
      expect(transfers(bank), isEmpty);
      final t =
          repo.transactions(accountId: bank).singleWhere((t) => !t.isAdjustment);
      expect(t.merchantRaw, 'Paypal');
    });
  });

  group('accounts', () {
    test('an issuer\'s numberless account takes the first card number seen',
        () {
      // A payment confirmation prints no card number, then a weekly alert does.
      ingest(EmailView(
        fromAddress: 'citicards@info6.citi.com',
        subject: 'Your payment confirmation',
        text: 'We received the \$45.67 payment and credited the account.',
        date: DateTime(2026, 9, 8, 9),
      ));
      expect(db.accountCountForInstitution('citi'), 1);
      ingest(_citiWeekly(DateTime(2026, 9, 11), '62.39'));

      expect(db.accountCountForInstitution('citi'), 1);
      final row = db.accountRowById(citiAccount())!;
      expect(row['display_name'], 'Citi ••4444');
    });

    test('merging folds one account into another', () {
      ingest(_amexPurchase('55555', '12.00', DateTime(2026, 9, 14, 10)));
      ingest(_amexPurchase('66666', '30.00', DateTime(2026, 9, 14, 11)));
      final from = db.accountIdByInstitutionLast4('amex', '66666')!;
      final into = db.accountIdByInstitutionLast4('amex', '55555')!;
      db.setMetaValue('parser_signature', registry.signature);

      expect(repo.mergeAccounts(from, into), 1);
      expect(db.accountRowById(from), isNull);
      expect(db.sumAmounts(into), -4200);
      // Mail that failed for want of a card number gets another look.
      expect(db.metaValue('parser_signature'), isNot(registry.signature));
    });
  });
}
