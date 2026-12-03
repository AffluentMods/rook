import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rook/data/ledger_repository.dart';
import 'package:rook/data/rook_database.dart';
import 'package:rook/ingest/email_view.dart';
import 'package:rook/ingest/registry.dart';
import 'package:rook/services/capture_channel.dart';
import 'package:rook/services/sync_service.dart';
import 'package:sqlite3/sqlite3.dart';

MimeMessage _mime({
  required String from,
  required String subject,
  required String dateHeader,
  required int uid,
}) {
  final raw = 'From: $from\r\n'
      'Subject: $subject\r\n'
      'Date: $dateHeader\r\n'
      'Message-ID: <msg-$uid@example.com>\r\n'
      '\r\n'
      'body\r\n';
  final msg = MimeMessage.parseFromText(raw);
  msg.uid = uid;
  return msg;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('same-day timestamp handling', () {
    late Directory dir;
    late RookDatabase db;
    late LedgerRepository repo;
    final registry = ParserRegistry();
    var seq = 0;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('rook_freshness_test');
      db = await RookDatabase.open(overridePath: '${dir.path}/ledger.sqlite');
      repo = LedgerRepository(db);
    });

    tearDown(() async {
      db.dispose();
      await dir.delete(recursive: true);
    });

    void ingest(EmailView email) {
      repo.ingestEmail(
        externalId: 'fresh-${seq++}',
        rawBytes: Uint8List.fromList(utf8.encode(email.text)),
        email: email,
        registry: registry,
      );
    }

    test('evening purchase after same-day noon balance counts and reconciles',
        () {
      // Balance summary dated Nov 14 sits at local 12:00 noon.
      ingest(EmailView(
        fromAddress: 'capitalone@notification.capitalone.com',
        subject: 'Your requested balance summary',
        text: 'Savor Credit Card...1234\n'
            'As of November 14, 2026, your Savor Credit Card balance is \$100.00.',
        date: DateTime(2026, 11, 14, 8, 0),
      ));

      // Purchase the same evening: date-only occurredAt is Nov 14 12:00,
      // observedAt is Nov 14 19:00.
      ingest(EmailView(
        fromAddress: 'capitalone@notification.capitalone.com',
        subject: 'A new transaction was charged to your account',
        text: 'Account ending in 1234\n'
            'On November 14, 2026, at CORNER BISTRO, a pending authorization '
            'or purchase in the amount of \$25.00 was placed on your card.',
        date: DateTime(2026, 11, 14, 19, 0),
      ));

      final id = db.accountIdByInstitutionLast4('capital_one', '1234')!;
      final acct = repo.accountsWithBalances().singleWhere((a) => a.id == id);
      expect(acct.currentBalanceCents, -12500);

      // Next week's balance matches $125.00 with zero drift.
      ingest(EmailView(
        fromAddress: 'capitalone@notification.capitalone.com',
        subject: 'Your requested balance summary',
        text: 'Savor Credit Card...1234\n'
            'As of November 21, 2026, your Savor Credit Card balance is \$125.00.',
        date: DateTime(2026, 11, 21, 8, 0),
      ));

      final history = repo.balanceHistory(id);
      expect(history.first.adjustmentCents, 0);
      expect(
        repo
            .transactions(accountId: id)
            .where((t) => t.category == 'unattributed' && t.merchant != 'opening balance'),
        isEmpty,
      );
    });

    test('morning purchase before manual setBalance is not double-counted', () {
      // Purchase at 8 AM; date-only occurredAt is noon, observedAt is 8 AM.
      ingest(EmailView(
        fromAddress: 'AmericanExpress@welcome.americanexpress.com',
        subject: 'Large Purchase Approved',
        text: 'Account Ending: 55555\n'
            'this purchase was more than \$2.00.\n'
            'MORNING COFFEE\n'
            '\$15.00*\n'
            'Sat, Nov 14, 2026',
        date: DateTime(2026, 11, 14, 8, 0),
      ));

      final id = db.accountIdByInstitutionLast4('amex', '55555')!;
      // User checks bank app at 10 AM (which already includes the $15 coffee)
      // and enters $115.00 owed.
      repo.setBalance(id, 11500, asOf: DateTime(2026, 11, 14, 10, 0));

      final acct = repo.accountsWithBalances().singleWhere((a) => a.id == id);
      expect(acct.currentBalanceCents, -11500);
    });

    test('push and email snapshots for the same balance dedupe and record rawMessageId',
        () {
      repo.ingestPush({
        'uuid': 'push-amex-1',
        'package': 'com.americanexpress.android.acctsvcs.us',
        'title': 'Account Snapshot',
        'text': 'Account Snapshot for your account ending in 55555. '
            'Nov 14, 2026 Recent Charges: \$45.67. Outstanding Balance: \$196.91',
        'postedAt': DateTime(2026, 11, 14, 10, 0).toUtc().millisecondsSinceEpoch,
        'capturedAt':
            DateTime(2026, 11, 14, 10, 0).toUtc().millisecondsSinceEpoch,
      });

      // Same-day email snapshot stating the same balance.
      ingest(EmailView(
        fromAddress: 'AmericanExpress@welcome.americanexpress.com',
        subject: "Here's your weekly account snapshot",
        text: 'Account Ending: 55555\n'
            'As of Sat, Nov 14\n'
            'Total balance: \$196.91',
        date: DateTime(2026, 11, 14, 11, 0),
      ));

      final id = db.accountIdByInstitutionLast4('amex', '55555')!;
      final obsRows = db.observationsFor(id);
      expect(obsRows, hasLength(1));
      expect(obsRows.first['raw_message_id'], isNotNull);
    });
  });

  test('sortMessagesForIngest orders oldest first and txns before balances', () {
    final registry = ParserRegistry();
    final newerBal = _mime(
      from: 'alerts@info6.citi.com',
      subject: 'Your weekly account balance alert',
      dateHeader: 'Sat, 14 Nov 2026 12:00:00 +0000',
      uid: 30,
    );
    final sameTimeBal = _mime(
      from: 'capitalone@notification.capitalone.com',
      subject: 'Your requested balance summary',
      dateHeader: 'Fri, 13 Nov 2026 12:00:00 +0000',
      uid: 20,
    );
    final sameTimeTxn = _mime(
      from: 'capitalone@notification.capitalone.com',
      subject: 'A new transaction was charged to your account',
      dateHeader: 'Fri, 13 Nov 2026 12:00:00 +0000',
      uid: 25,
    );
    final olderTxn = _mime(
      from: 'AmericanExpress@welcome.americanexpress.com',
      subject: 'Large Purchase Approved',
      dateHeader: 'Thu, 12 Nov 2026 12:00:00 +0000',
      uid: 10,
    );

    final ordered = SyncService.sortMessagesForIngest(
      [newerBal, sameTimeBal, sameTimeTxn, olderTxn],
      registry,
    );
    expect(ordered.map((m) => m.uid), [10, 25, 20, 30]);
  });

  test('CaptureChannel direct SQLite fallback drains and acks Room tables',
      () async {
    final dir = await Directory.systemTemp.createTemp('rook_capture_db_test');
    final dbPath = '${dir.path}/rook_capture.db';
    final rawDb = sqlite3.open(dbPath);
    try {
      rawDb.execute('''
        CREATE TABLE captures (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          uuid TEXT NOT NULL UNIQUE,
          packageName TEXT NOT NULL,
          title TEXT,
          text TEXT,
          bigText TEXT,
          subText TEXT,
          postedAt INTEGER NOT NULL,
          capturedAt INTEGER NOT NULL,
          status TEXT NOT NULL DEFAULT 'PENDING'
        )
      ''');
      rawDb.execute('''
        CREATE TABLE gap_markers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          deviceId TEXT NOT NULL,
          startedAt INTEGER NOT NULL,
          endedAt INTEGER,
          reason TEXT,
          uploaded INTEGER NOT NULL DEFAULT 0
        )
      ''');
      rawDb.execute(
        'INSERT INTO captures (uuid, packageName, title, text, postedAt, capturedAt) '
        "VALUES ('u-1', 'com.americanexpress.android.acctsvcs.us', 'Snapshot', 'Balance \$10.00', 1000, 1001)",
      );
      rawDb.execute(
        'INSERT INTO gap_markers (deviceId, startedAt, endedAt, reason, uploaded) '
        "VALUES ('dev-1', 100, 200, 'listener_disconnected', 0)",
      );
    } finally {
      rawDb.dispose();
    }

    try {
      final channel = CaptureChannel(overrideDbPath: dbPath);
      expect(await channel.pendingCount(), 1);

      final captures = await channel.drainCaptures();
      expect(captures, hasLength(1));
      expect(captures.first['uuid'], 'u-1');
      expect(captures.first['package'], 'com.americanexpress.android.acctsvcs.us');

      await channel.ackCaptures([captures.first['id'] as int]);
      expect(await channel.pendingCount(), 0);
      expect(await channel.drainCaptures(), isEmpty);

      final gaps = await channel.drainGaps();
      expect(gaps, hasLength(1));
      expect(gaps.first['deviceId'], 'dev-1');

      await channel.ackGaps([gaps.first['id'] as int]);
      expect(await channel.drainGaps(), isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
