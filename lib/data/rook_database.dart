import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

/// The on-device store, hand-written over sqlite3 (no codegen).
///
/// Everything Rook knows lives in this single sqlite file on the phone. The
/// schema mirrors the original backend design; datetimes are stored as UTC
/// milliseconds and booleans as 0/1. Access is synchronous, which is fine for a
/// personal-scale ledger.
class RookDatabase {
  RookDatabase._(this._db, this.path);

  final Database _db;

  /// The on-disk path of the SQLite file, so it can be exported as a backup.
  final String path;

  /// Flushes the write-ahead log into the main database file, so a copy of that
  /// single file is a complete, consistent backup.
  void checkpoint() => _db.execute('PRAGMA wal_checkpoint(TRUNCATE)');

  static Future<RookDatabase> open({String? overridePath}) async {
    await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    final String path;
    if (overridePath != null) {
      path = overridePath;
    } else {
      final dir = await getApplicationDocumentsDirectory();
      path = p.join(dir.path, 'rook.sqlite');
    }
    final db = sqlite3.open(path);
    db.execute('PRAGMA foreign_keys = ON');
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA busy_timeout = 5000');
    final store = RookDatabase._(db, path);
    store._migrate();
    store._applyMigrations();
    return store;
  }

  void dispose() => _db.dispose();

  // ── Schema ──────────────────────────────────────────────────────
  void _migrate() {
    _db.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        slug TEXT NOT NULL UNIQUE,
        display_name TEXT NOT NULL,
        institution TEXT NOT NULL,
        account_type TEXT NOT NULL,
        last4 TEXT,
        alert_floor_cents INTEGER NOT NULL DEFAULT 0,
        expected_anchor_days INTEGER,
        statement_close_day INTEGER,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at INTEGER NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS raw_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source TEXT NOT NULL,
        from_address TEXT,
        external_id TEXT,
        body_sha256 TEXT NOT NULL,
        payload BLOB NOT NULL,
        body_text TEXT,
        received_at INTEGER NOT NULL,
        stored_at INTEGER NOT NULL,
        parser_name TEXT,
        parser_version INTEGER,
        parsed_at INTEGER,
        parse_ok INTEGER,
        parse_error TEXT,
        UNIQUE(source, external_id)
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL REFERENCES accounts(id),
        amount_cents INTEGER NOT NULL,
        occurred_at INTEGER NOT NULL,
        observed_at INTEGER,
        posted_at INTEGER,
        merchant_raw TEXT,
        merchant TEXT,
        category TEXT,
        category_source TEXT NOT NULL DEFAULT 'default',
        detail TEXT,
        source TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'provisional',
        dedupe_key TEXT NOT NULL,
        raw_message_id INTEGER,
        upgraded_from_id INTEGER,
        transfer_group_id INTEGER,
        is_transfer INTEGER NOT NULL DEFAULT 0,
        notes TEXT,
        replaces_id INTEGER,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        UNIQUE(account_id, dedupe_key)
      )''');
    _db.execute(
        'CREATE INDEX IF NOT EXISTS ix_txn_account_occurred ON transactions(account_id, occurred_at DESC)');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS balance_observations (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_id INTEGER NOT NULL REFERENCES accounts(id),
        balance_cents INTEGER NOT NULL,
        as_of INTEGER NOT NULL,
        as_of_is_exact INTEGER NOT NULL,
        source TEXT NOT NULL,
        raw_message_id INTEGER,
        reconciled_at INTEGER,
        drift_cents INTEGER,
        is_opening INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS transfer_groups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        confidence REAL NOT NULL,
        auto_matched INTEGER NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS capture_gaps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER,
        reason TEXT
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS queue_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        account_id INTEGER,
        ref_table TEXT,
        ref_id INTEGER,
        summary TEXT NOT NULL,
        payload TEXT,
        resolved_at INTEGER,
        created_at INTEGER NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS merchant_overrides (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        merchant_norm TEXT NOT NULL UNIQUE,
        category TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )''');
    _db.execute('''
      CREATE TABLE IF NOT EXISTS amazon_shipments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id TEXT,
        amount_cents INTEGER,
        item_title TEXT NOT NULL,
        extra_items INTEGER NOT NULL DEFAULT 0,
        ordered_at INTEGER NOT NULL,
        raw_message_id INTEGER,
        matched_txn_id INTEGER,
        created_at INTEGER NOT NULL,
        UNIQUE(raw_message_id, item_title)
      )''');
    _db.execute(
        'CREATE INDEX IF NOT EXISTS ix_shipment_unmatched ON amazon_shipments(amount_cents, ordered_at) WHERE matched_txn_id IS NULL');
    // Small key-value facts about the archive itself, such as which parser
    // signature it was last examined under.
    _db.execute('''
      CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''');
  }

  String? metaValue(String key) {
    final r = _db.select('SELECT value FROM meta WHERE key = ?', [key]);
    return r.isEmpty ? null : r.first['value'] as String;
  }

  void setMetaValue(String key, String value) => _db.execute(
      'INSERT INTO meta (key, value) VALUES (?, ?) '
      'ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value]);

  /// One-time data migrations, keyed on PRAGMA user_version so they run once and
  /// do not clobber later edits.
  void _applyMigrations() {
    final version = _db.select('PRAGMA user_version').first.values.first as int;
    // Columns added after the first release. New tables are handled by the
    // CREATE ... IF NOT EXISTS in _migrate, so only columns need an ALTER. Fresh
    // databases already have every column, so each _ensureColumn is a no-op.
    if (version < 2) {
      _ensureColumn(
          'transactions', 'category_source', "TEXT NOT NULL DEFAULT 'default'");
      _ensureColumn('transactions', 'detail', 'TEXT');
      _ensureColumn('accounts', 'statement_close_day', 'INTEGER');
      _ensureColumn(
          'balance_observations', 'is_opening', 'INTEGER NOT NULL DEFAULT 0');
      _db.execute('PRAGMA user_version = 2');
    }
    if (version < 3) {
      _ensureColumn('raw_messages', 'from_address', 'TEXT');
      _db.execute('PRAGMA user_version = 3');
    }
    if (version < 5) {
      // The alert's own timestamp, so same-day transactions have distinct,
      // real times instead of all sitting at noon.
      _ensureColumn('transactions', 'observed_at', 'INTEGER');
      _db.execute('PRAGMA user_version = 5');
    }
    if (version < 6) {
      // The extracted body text, so a message that fails to parse can be read
      // in the app to fix the parser.
      _ensureColumn('raw_messages', 'body_text', 'TEXT');
      _db.execute('PRAGMA user_version = 6');
    }
    if (version < 7) {
      // A corrected transaction is a new row; this points it at the voided
      // row it replaces, so the original stays in the ledger.
      _ensureColumn('transactions', 'replaces_id', 'INTEGER');
      _db.execute('PRAGMA user_version = 7');
    }
  }

  /// Adds a column only if it is missing, so the same migration is safe on a
  /// fresh database (where _migrate already created the column) and on an
  /// upgraded one (where the table predates it).
  void _ensureColumn(String table, String column, String ddl) {
    final cols = _db.select('PRAGMA table_info($table)');
    final exists = cols.any((r) => r['name'] == column);
    if (!exists) {
      _db.execute('ALTER TABLE $table ADD COLUMN $column $ddl');
    }
  }

  // ── Accounts ────────────────────────────────────────────────────
  // Accounts are not seeded: they are discovered from the user's own mail at
  // runtime (see createAccount), so no account identity lives in the source.
  ResultSet allAccountRows() =>
      _db.select('SELECT * FROM accounts ORDER BY id ASC');

  Row? accountRowById(int id) {
    final r = _db.select('SELECT * FROM accounts WHERE id = ?', [id]);
    return r.isEmpty ? null : r.first;
  }

  int? accountIdBySlug(String slug) {
    final r = _db.select('SELECT id FROM accounts WHERE slug = ?', [slug]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  /// An account matched by institution and the printed last4.
  int? accountIdByInstitutionLast4(String institution, String last4) {
    final r = _db.select(
        'SELECT id FROM accounts WHERE institution = ? AND last4 = ? LIMIT 1',
        [institution, last4]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  /// The first account of an institution, for messages that state no last4.
  int? accountIdByInstitution(String institution) {
    final r = _db.select(
        'SELECT id FROM accounts WHERE institution = ? ORDER BY id LIMIT 1',
        [institution]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  /// Every account Rook files under [institution].
  List<int> accountIdsForInstitution(String institution) => [
        for (final r in _db.select(
            'SELECT id FROM accounts WHERE institution = ? ORDER BY id',
            [institution]))
          r['id'] as int,
      ];

  /// Every account of [accountType] ('credit' or 'depository').
  List<int> accountIdsOfType(String accountType) => [
        for (final r in _db.select(
            'SELECT id FROM accounts WHERE account_type = ? ORDER BY id',
            [accountType]))
          r['id'] as int,
      ];

  int accountCountForInstitution(String institution) => _db.select(
      'SELECT COUNT(*) AS c FROM accounts WHERE institution = ?',
      [institution]).first['c'] as int;

  /// The institution's account when it has exactly one and that one has no
  /// card number yet.
  int? soleNumberlessAccount(String institution) {
    final r = _db.select(
        'SELECT id, last4 FROM accounts WHERE institution = ?', [institution]);
    if (r.length != 1) return null;
    final last4 = r.first['last4'] as String?;
    return (last4 == null || last4.isEmpty) ? r.first['id'] as int : null;
  }

  /// Gives a numberless account its card number. A name still at its default
  /// (the bare institution name) gains the number too; a name the person chose
  /// is kept.
  void adoptLast4(int accountId, String last4,
      {required String defaultName, required String numberedName}) {
    _db.execute(
      'UPDATE accounts SET last4 = ?, '
      'display_name = CASE WHEN display_name = ? THEN ? ELSE display_name END '
      'WHERE id = ?',
      [last4, defaultName, numberedName, accountId],
    );
  }

  /// Moves everything of account [fromId] onto [intoId] and deletes it, all or
  /// nothing. The target keeps its card number, or takes the other's if it had
  /// none. Dedupe keys hash in the account they were made for, so moved rows
  /// cannot collide with the target's. Returns how many transactions moved.
  int mergeAccountInto(int fromId, int intoId) {
    _db.execute('BEGIN');
    try {
      _db.execute('UPDATE transactions SET account_id = ? WHERE account_id = ?',
          [intoId, fromId]);
      final moved = _db.updatedRows;
      _db.execute(
          'UPDATE balance_observations SET account_id = ? WHERE account_id = ?',
          [intoId, fromId]);
      _db.execute('UPDATE queue_items SET account_id = ? WHERE account_id = ?',
          [intoId, fromId]);
      _db.execute(
        'UPDATE accounts SET last4 = (SELECT last4 FROM accounts WHERE id = ?) '
        "WHERE id = ? AND (last4 IS NULL OR last4 = '')",
        [fromId, intoId],
      );
      _db.execute('DELETE FROM accounts WHERE id = ?', [fromId]);
      _db.execute('COMMIT');
      return moved;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Creates an account discovered from an email. Defaults to a weekly anchor,
  /// which the account detail screen can change.
  int createAccount({
    required String slug,
    required String displayName,
    required String institution,
    required String accountType,
    String? last4,
    int alertFloorCents = 0,
    int? expectedAnchorDays = 7,
  }) {
    _db.execute(
      'INSERT INTO accounts (slug, display_name, institution, account_type, last4, alert_floor_cents, expected_anchor_days, is_active, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, 1, ?)',
      [
        slug,
        displayName,
        institution,
        accountType,
        last4,
        alertFloorCents,
        expectedAnchorDays,
        _nowMs(),
      ],
    );
    return _db.lastInsertRowId;
  }

  void setAccountName(int accountId, String displayName) {
    _db.execute('UPDATE accounts SET display_name = ? WHERE id = ?',
        [displayName, accountId]);
  }

  void setStatementCloseDay(int accountId, int? day) {
    _db.execute('UPDATE accounts SET statement_close_day = ? WHERE id = ?',
        [day, accountId]);
  }

  void setExpectedAnchorDays(int accountId, int? days) {
    _db.execute('UPDATE accounts SET expected_anchor_days = ? WHERE id = ?',
        [days, accountId]);
  }

  // ── Raw messages ────────────────────────────────────────────────
  bool rawExists(String source, String externalId) {
    final r = _db.select(
        'SELECT 1 FROM raw_messages WHERE source = ? AND external_id = ? LIMIT 1',
        [source, externalId]);
    return r.isNotEmpty;
  }

  /// Inserts a raw message. Returns the new id, or null if (source, externalId)
  /// already existed.
  int? insertRaw({
    required String source,
    String? fromAddress,
    String? externalId,
    required String bodySha256,
    required Uint8List payload,
    String? bodyText,
    required DateTime receivedAt,
  }) {
    if (externalId != null && rawExists(source, externalId)) return null;
    final now = _nowMs();
    _db.execute(
      'INSERT INTO raw_messages (source, from_address, external_id, body_sha256, payload, body_text, received_at, stored_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [source, fromAddress, externalId, bodySha256, payload, bodyText, _ms(receivedAt), now],
    );
    return _db.lastInsertRowId;
  }

  /// The extracted body text of an archived message, for viewing a parse
  /// failure in the app.
  String? rawBodyText(int id) {
    final r = _db.select('SELECT body_text FROM raw_messages WHERE id = ?', [id]);
    return r.isEmpty ? null : r.first['body_text'] as String?;
  }

  /// Per-sender archive statistics, keyed by lower-cased address, for the
  /// Settings feed-health rows. "parsed" counts messages a real parser handled,
  /// not marketing mail that was archived and skipped.
  ResultSet senderStatsRows() => _db.select('''
      SELECT LOWER(from_address) AS addr,
             COUNT(*) AS arrived,
             SUM(CASE WHEN parse_ok = 1 AND parser_name IS NOT NULL AND parser_name != 'no_route' THEN 1 ELSE 0 END) AS parsed,
             SUM(CASE WHEN parse_ok = 0 THEN 1 ELSE 0 END) AS failed,
             MAX(received_at) AS last_received,
             MAX(CASE WHEN parse_ok = 1 AND parser_name IS NOT NULL AND parser_name != 'no_route' THEN parsed_at ELSE NULL END) AS last_parsed
      FROM raw_messages WHERE from_address IS NOT NULL
      GROUP BY LOWER(from_address)''');

  int archiveCountFrom(String address) {
    final r = _db.select(
        'SELECT COUNT(*) AS c FROM raw_messages WHERE LOWER(from_address) = LOWER(?)',
        [address]);
    return r.first['c'] as int;
  }

  int unparsedBacklogCount() =>
      _db.select('SELECT COUNT(*) AS c FROM raw_messages WHERE parsed_at IS NULL')
          .first['c'] as int;

  int neverConfirmedCount() => _db.select('''
      SELECT COUNT(*) AS c FROM accounts WHERE is_active = 1 AND id NOT IN (
        SELECT account_id FROM balance_observations WHERE reconciled_at IS NOT NULL)
      ''').first['c'] as int;

  Row? lastCaptureGap() {
    final r = _db.select(
        'SELECT * FROM capture_gaps ORDER BY started_at DESC LIMIT 1');
    return r.isEmpty ? null : r.first;
  }

  ResultSet pendingRaw({int limit = 200}) => _db.select(
      'SELECT * FROM raw_messages WHERE parsed_at IS NULL ORDER BY received_at ASC LIMIT ?',
      [limit]);

  void markRawParsed(int id,
      {String? parserName, int? parserVersion, required bool ok, String? error}) {
    _db.execute(
      'UPDATE raw_messages SET parsed_at = ?, parse_ok = ?, parser_name = ?, parser_version = ?, parse_error = ? WHERE id = ?',
      [_nowMs(), ok ? 1 : 0, parserName, parserVersion, error, id],
    );
  }

  /// Archived Gmail messages worth parsing again once the parsers or routes
  /// change: never parsed, failed, skipped as a known issuer's unrecognized
  /// mail, or from a sender that had no parser. Oldest first, so balances and
  /// transactions land in the order they happened.
  List<int> reparseCandidateIds() => [
        for (final r in _db.select(
            "SELECT id FROM raw_messages WHERE source = 'gmail' "
            "AND (parse_ok IS NULL OR parse_ok = 0 OR parser_name IS NULL "
            "OR parser_name = 'no_route') "
            'ORDER BY received_at ASC, id ASC'))
          r['id'] as int,
      ];

  /// Captured notifications worth reading again after the notification parsers
  /// change: kept unread (no parser, or captured before parsing existed), or
  /// failed.
  List<int> pushReparseCandidateIds() => [
        for (final r in _db.select(
            "SELECT id FROM raw_messages WHERE source = 'push' "
            "AND (parse_ok IS NULL OR parse_ok = 0 OR parser_name IS NULL "
            "OR parser_name IN ('push', 'no_route')) "
            'ORDER BY received_at ASC, id ASC'))
          r['id'] as int,
      ];

  /// The stored raw message, exactly as it was fetched.
  Uint8List? rawPayload(int id) {
    final r = _db.select('SELECT payload FROM raw_messages WHERE id = ?', [id]);
    return r.isEmpty ? null : r.first['payload'] as Uint8List;
  }

  void setRawBodyText(int id, String text) => _db.execute(
      'UPDATE raw_messages SET body_text = ? WHERE id = ?', [text, id]);

  // ── Transactions ────────────────────────────────────────────────
  Row? txnByDedupe(int accountId, String key) {
    final r = _db.select(
        'SELECT * FROM transactions WHERE account_id = ? AND dedupe_key = ? LIMIT 1',
        [accountId, key]);
    return r.isEmpty ? null : r.first;
  }

  Row? txnById(int id) {
    final r = _db.select('SELECT * FROM transactions WHERE id = ?', [id]);
    return r.isEmpty ? null : r.first;
  }

  int insertTxn({
    required int accountId,
    required int amountCents,
    required DateTime occurredAt,
    DateTime? observedAt,
    DateTime? postedAt,
    String? merchantRaw,
    String? merchant,
    String? category,
    String categorySource = 'default',
    String? detail,
    required String source,
    String status = 'provisional',
    required String dedupeKey,
    int? rawMessageId,
    bool isTransfer = false,
    int? replacesId,
  }) {
    final now = _nowMs();
    _db.execute(
      'INSERT INTO transactions (account_id, amount_cents, occurred_at, observed_at, posted_at, merchant_raw, merchant, category, category_source, detail, source, status, dedupe_key, raw_message_id, is_transfer, replaces_id, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        accountId,
        amountCents,
        _ms(occurredAt),
        _msn(observedAt),
        _msn(postedAt),
        merchantRaw,
        merchant,
        category,
        categorySource,
        detail,
        source,
        status,
        dedupeKey,
        rawMessageId,
        isTransfer ? 1 : 0,
        replacesId,
        now,
        now,
      ],
    );
    return _db.lastInsertRowId;
  }

  void upgradeTxn(int id,
      {String? merchantRaw,
      String? merchant,
      required DateTime occurredAt,
      required String source,
      int? rawMessageId}) {
    _db.execute(
      'UPDATE transactions SET merchant_raw = ?, merchant = ?, occurred_at = ?, source = ?, raw_message_id = ?, updated_at = ? WHERE id = ?',
      [merchantRaw, merchant, _ms(occurredAt), source, rawMessageId, _nowMs(), id],
    );
  }

  void updateTxnFields(int id,
      {String? category, String? merchant, String? notes, bool? isTransfer}) {
    final sets = <String>[];
    final args = <Object?>[];
    if (category != null) {
      sets.add('category = ?');
      args.add(category);
    }
    if (merchant != null) {
      sets.add('merchant = ?');
      args.add(merchant);
    }
    if (notes != null) {
      sets.add('notes = ?');
      args.add(notes);
    }
    if (isTransfer != null) {
      sets.add('is_transfer = ?');
      args.add(isTransfer ? 1 : 0);
    }
    if (sets.isEmpty) return;
    sets.add('updated_at = ?');
    args.add(_nowMs());
    args.add(id);
    _db.execute('UPDATE transactions SET ${sets.join(', ')} WHERE id = ?', args);
  }

  // ── Categories and overrides ────────────────────────────────────
  void setTxnCategory(int id, String category, String categorySource) {
    _db.execute(
      'UPDATE transactions SET category = ?, category_source = ?, updated_at = ? WHERE id = ?',
      [category, categorySource, _nowMs(), id],
    );
  }

  void setTxnDetail(int id, String detail, String categorySource) {
    _db.execute(
      'UPDATE transactions SET detail = ?, category_source = ?, updated_at = ? WHERE id = ?',
      [detail, categorySource, _nowMs(), id],
    );
  }

  /// All saved merchant corrections, keyed by upper-cased normalized merchant
  /// so the category engine can look them up case-insensitively.
  Map<String, String> allMerchantOverrides() {
    final out = <String, String>{};
    for (final r in _db.select('SELECT merchant_norm, category FROM merchant_overrides')) {
      out[(r['merchant_norm'] as String).toUpperCase()] = r['category'] as String;
    }
    return out;
  }

  /// Writes or updates a correction. A second correction for the same merchant
  /// updates in place rather than inserting a duplicate.
  void upsertMerchantOverride(String merchantNorm, String category) {
    _db.execute(
      'INSERT INTO merchant_overrides (merchant_norm, category, created_at) VALUES (?, ?, ?) '
      'ON CONFLICT(merchant_norm) DO UPDATE SET category = excluded.category',
      [merchantNorm, category, _nowMs()],
    );
  }

  int countTxnsForMerchant(String merchantNorm) {
    final r = _db.select(
      "SELECT COUNT(*) AS c FROM transactions WHERE UPPER(merchant) = UPPER(?) AND status != 'voided'",
      [merchantNorm],
    );
    return r.first['c'] as int;
  }

  /// Applies a category to every row of a merchant, as a user correction.
  /// Returns how many rows changed.
  int recategorizeMerchant(String merchantNorm, String category) {
    _db.execute(
      "UPDATE transactions SET category = ?, category_source = 'user', updated_at = ? WHERE UPPER(merchant) = UPPER(?)",
      [category, _nowMs(), merchantNorm],
    );
    return _db.updatedRows;
  }

  /// Rows whose category came from a rule or the default, the only rows a rule
  /// table change may re-categorize. User corrections are never touched.
  ResultSet recategorizableTxns() => _db.select(
      "SELECT * FROM transactions WHERE category_source IN ('rule', 'default')");

  int defaultedCountSince(DateTime start) {
    final r = _db.select(
      "SELECT COUNT(*) AS c FROM transactions WHERE category_source = 'default' AND is_transfer = 0 AND status != 'voided' AND occurred_at >= ?",
      [_ms(start)],
    );
    return r.first['c'] as int;
  }

  // ── Amazon shipments (enrichment) ───────────────────────────────
  void insertShipment({
    String? orderId,
    int? amountCents,
    required String itemTitle,
    int extraItems = 0,
    required DateTime orderedAt,
    int? rawMessageId,
  }) {
    _db.execute(
      'INSERT OR IGNORE INTO amazon_shipments (order_id, amount_cents, item_title, extra_items, ordered_at, raw_message_id, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [orderId, amountCents, itemTitle, extraItems, _ms(orderedAt), rawMessageId, _nowMs()],
    );
  }

  /// Unmatched shipments with a stated amount, within a day window either side
  /// of [around], newest orders first. Shipments older than 30 days are ignored
  /// so matching does not retry forever.
  ResultSet unmatchedShipmentsNear(DateTime around, Duration window, DateTime cutoff) =>
      _db.select(
        'SELECT * FROM amazon_shipments WHERE matched_txn_id IS NULL AND amount_cents IS NOT NULL '
        'AND ordered_at >= ? AND ordered_at >= ? AND ordered_at <= ? ORDER BY ordered_at DESC',
        [_ms(cutoff), _ms(around.subtract(window)), _ms(around.add(window))],
      );

  void markShipmentMatched(int shipmentId, int txnId) {
    _db.execute('UPDATE amazon_shipments SET matched_txn_id = ? WHERE id = ?',
        [txnId, shipmentId]);
  }

  void setTxnStatus(int id, String status) {
    _db.execute(
        'UPDATE transactions SET status = ?, updated_at = ? WHERE id = ?',
        [status, _nowMs(), id]);
  }

  /// Moves a boundary transaction just past the observation edge so it falls
  /// into the next reconciliation window instead of this one. Updates
  /// observed_at when set so COALESCE(observed_at, occurred_at) shifts too.
  void shiftTxnOccurredAt(int id, DateTime occurredAt) {
    final ms = _ms(occurredAt);
    _db.execute(
        'UPDATE transactions SET occurred_at = ?, '
        'observed_at = CASE WHEN observed_at IS NOT NULL THEN ? ELSE NULL END, '
        'updated_at = ? WHERE id = ?',
        [ms, ms, _nowMs(), id]);
  }

  ResultSet queryTxns({
    int? accountId,
    bool includeTransfers = false,
    String? status,
    DateTime? from,
    DateTime? to,
    int limit = 500,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    if (accountId != null) {
      where.add('account_id = ?');
      args.add(accountId);
    }
    if (status != null) {
      where.add('status = ?');
      args.add(status);
    } else {
      // A removed (voided) row stays in the ledger but out of every list.
      where.add("status != 'voided'");
    }
    if (from != null) {
      where.add('occurred_at >= ?');
      args.add(_ms(from));
    }
    if (to != null) {
      where.add('occurred_at <= ?');
      args.add(_ms(to));
    }
    if (!includeTransfers) where.add('is_transfer = 0');
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    args.add(limit);
    // Order by the alert's real time where known, so same-day rows sort by when
    // they actually happened rather than all sitting at the stated date's noon.
    return _db.select(
        'SELECT * FROM transactions $clause ORDER BY COALESCE(observed_at, occurred_at) DESC LIMIT ?',
        args);
  }

  int sumAmounts(int accountId, {DateTime? after}) {
    final args = <Object?>[accountId];
    var sql =
        "SELECT COALESCE(SUM(amount_cents), 0) AS s FROM transactions WHERE account_id = ? AND status != 'voided'";
    if (after != null) {
      sql += ' AND COALESCE(observed_at, occurred_at) > ?';
      args.add(_ms(after));
    }
    return _db.select(sql, args).first['s'] as int;
  }

  DateTime? lastTxnAt(int accountId) {
    final r = _db.select(
        "SELECT MAX(COALESCE(observed_at, occurred_at)) AS m FROM transactions "
        "WHERE account_id = ? AND status != 'voided'",
        [accountId]);
    return _dt(r.first['m']);
  }

  ResultSet txnsBetween(int accountId, DateTime start, DateTime end) => _db.select(
      "SELECT * FROM transactions WHERE account_id = ? AND status != 'voided' "
      'AND COALESCE(observed_at, occurred_at) > ? AND COALESCE(observed_at, occurred_at) <= ?',
      [accountId, _ms(start), _ms(end)]);

  /// A reconcile adjustment on an account of exactly [amountCents], within
  /// [window] of [around], closest first. The opening balance is never one: it
  /// stands for history before tracking, not a movement.
  Row? unexplainedAdjustmentNear(
      int accountId, int amountCents, DateTime around, Duration window) {
    final r = _db.select(
      "SELECT * FROM transactions WHERE account_id = ? AND amount_cents = ? "
      "AND source = 'unattributed' AND status != 'voided' AND is_transfer = 0 "
      "AND (merchant IS NULL OR merchant != 'opening balance') "
      'AND occurred_at >= ? AND occurred_at <= ? '
      'ORDER BY ABS(occurred_at - ?) ASC LIMIT 1',
      [
        accountId,
        amountCents,
        _ms(around.subtract(window)),
        _ms(around.add(window)),
        _ms(around),
      ],
    );
    return r.isEmpty ? null : r.first;
  }

  /// Live transfer rows of exactly [amountCents] on any of [accountIds],
  /// within [window] of [around], closest first. Reconcile adjustments are not
  /// among them.
  ResultSet transferRowsNear(List<int> accountIds, int amountCents,
      DateTime around, Duration window) {
    if (accountIds.isEmpty) return _db.select('SELECT * FROM transactions WHERE 0');
    final marks = List.filled(accountIds.length, '?').join(', ');
    return _db.select(
      'SELECT * FROM transactions WHERE account_id IN ($marks) '
      "AND amount_cents = ? AND is_transfer = 1 AND status != 'voided' "
      "AND source != 'unattributed' "
      'AND occurred_at >= ? AND occurred_at <= ? '
      'ORDER BY ABS(occurred_at - ?) ASC',
      [
        ...accountIds,
        amountCents,
        _ms(around.subtract(window)),
        _ms(around.add(window)),
        _ms(around),
      ],
    );
  }

  /// The other live rows in transfer group [groupId].
  ResultSet transferPartners(int groupId, int excludingId) => _db.select(
        'SELECT * FROM transactions WHERE transfer_group_id = ? AND id != ? '
        "AND status != 'voided'",
        [groupId, excludingId],
      );

  /// Sets when a row was seen, which decides the reconcile window it falls in,
  /// leaving the date it happened alone.
  void setTxnObservedAt(int id, DateTime observedAt) {
    _db.execute(
        'UPDATE transactions SET observed_at = ?, updated_at = ? WHERE id = ?',
        [_ms(observedAt), _nowMs(), id]);
  }

  ResultSet transferPool(DateTime around, Duration window) => _db.select(
        "SELECT * FROM transactions WHERE transfer_group_id IS NULL AND is_transfer = 0 AND status != 'voided' AND occurred_at >= ? AND occurred_at <= ?",
        [_ms(around.subtract(window)), _ms(around.add(window))],
      );

  // ── Balance observations ────────────────────────────────────────
  bool observationExistsForRaw(int accountId, int rawMessageId) {
    final r = _db.select(
        'SELECT 1 FROM balance_observations WHERE account_id = ? AND raw_message_id = ? LIMIT 1',
        [accountId, rawMessageId]);
    return r.isNotEmpty;
  }

  bool hasMatchingObservation(
      int accountId, int balanceCents, DateTime asOf, Duration window) {
    final r = _db.select(
        'SELECT 1 FROM balance_observations '
        'WHERE account_id = ? AND balance_cents = ? AND ABS(as_of - ?) <= ? LIMIT 1',
        [accountId, balanceCents, _ms(asOf), window.inMilliseconds]);
    return r.isNotEmpty;
  }

  int insertObservation({
    required int accountId,
    required int balanceCents,
    required DateTime asOf,
    required bool asOfIsExact,
    required String source,
    int? rawMessageId,
  }) {
    _db.execute(
      'INSERT INTO balance_observations (account_id, balance_cents, as_of, as_of_is_exact, source, raw_message_id, created_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [accountId, balanceCents, _ms(asOf), asOfIsExact ? 1 : 0, source, rawMessageId, _nowMs()],
    );
    return _db.lastInsertRowId;
  }

  Row? latestObservation(int accountId) {
    final r = _db.select(
        'SELECT * FROM balance_observations WHERE account_id = ? ORDER BY as_of DESC, id DESC LIMIT 1',
        [accountId]);
    return r.isEmpty ? null : r.first;
  }

  /// Every balance recorded for an account, newest first: from email, and set
  /// by the person.
  ResultSet observationsFor(int accountId, {int limit = 50}) => _db.select(
        'SELECT * FROM balance_observations WHERE account_id = ? ORDER BY as_of DESC, id DESC LIMIT ?',
        [accountId, limit],
      );

  Row? latestReconciledObservation(int accountId) {
    final r = _db.select(
        'SELECT * FROM balance_observations WHERE account_id = ? AND reconciled_at IS NOT NULL ORDER BY as_of DESC LIMIT 1',
        [accountId]);
    return r.isEmpty ? null : r.first;
  }

  DateTime? lastReconciledAt(int accountId) {
    final r = _db.select(
        'SELECT MAX(reconciled_at) AS m FROM balance_observations WHERE account_id = ?',
        [accountId]);
    return _dt(r.first['m']);
  }

  void markObservationReconciled(int id, int driftCents) {
    _db.execute(
      'UPDATE balance_observations SET reconciled_at = ?, drift_cents = ? WHERE id = ?',
      [_nowMs(), driftCents, id],
    );
  }

  /// Flags an observation as the account's opening reconcile, so its adjustment
  /// is excluded from the drift baseline and labeled in history.
  void markObservationOpening(int id) {
    _db.execute(
        'UPDATE balance_observations SET is_opening = 1 WHERE id = ?', [id]);
  }

  /// Reconciled observations for an account, newest first, for the reconcile
  /// history view. Opening observations carry is_opening = 1.
  ResultSet reconcileHistory(int accountId, {int limit = 24}) => _db.select(
        'SELECT * FROM balance_observations WHERE account_id = ? AND reconciled_at IS NOT NULL '
        'ORDER BY as_of DESC LIMIT ?',
        [accountId, limit],
      );

  /// Non-opening drift figures for an account, newest first, for the rolling
  /// baseline. The opening adjustment is excluded so it cannot poison the mean.
  List<int> recentDrift(int accountId, {int limit = 12}) {
    final rows = _db.select(
      'SELECT drift_cents FROM balance_observations WHERE account_id = ? '
      'AND reconciled_at IS NOT NULL AND is_opening = 0 AND drift_cents IS NOT NULL '
      'ORDER BY as_of DESC LIMIT ?',
      [accountId, limit],
    );
    return [for (final r in rows) r['drift_cents'] as int];
  }

  // ── Transfer groups ─────────────────────────────────────────────
  int createTransferGroup(double confidence, bool autoMatched) {
    _db.execute(
      'INSERT INTO transfer_groups (confidence, auto_matched, created_at) VALUES (?, ?, ?)',
      [confidence, autoMatched ? 1 : 0, _nowMs()],
    );
    return _db.lastInsertRowId;
  }

  void assignTransferGroup(int txnId, int groupId) {
    _db.execute(
      'UPDATE transactions SET transfer_group_id = ?, is_transfer = 1, updated_at = ? WHERE id = ?',
      [groupId, _nowMs(), txnId],
    );
  }

  // ── Capture gaps ────────────────────────────────────────────────
  bool gapExists(String deviceId, DateTime startedAt) {
    final r = _db.select(
        'SELECT 1 FROM capture_gaps WHERE device_id = ? AND started_at = ? LIMIT 1',
        [deviceId, _ms(startedAt)]);
    return r.isNotEmpty;
  }

  void insertGap(
      {required String deviceId,
      required DateTime startedAt,
      DateTime? endedAt,
      String? reason}) {
    _db.execute(
      'INSERT INTO capture_gaps (device_id, started_at, ended_at, reason) VALUES (?, ?, ?, ?)',
      [deviceId, _ms(startedAt), _msn(endedAt), reason],
    );
  }

  // ── Queue ───────────────────────────────────────────────────────
  void insertQueue({
    required String kind,
    int? accountId,
    required String summary,
    String? payload,
    String? refTable,
    int? refId,
  }) {
    _db.execute(
      'INSERT INTO queue_items (kind, account_id, ref_table, ref_id, summary, payload, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [kind, accountId, refTable, refId, summary, payload, _nowMs()],
    );
  }

  /// Whether an unresolved queue item already points at this reference, so a
  /// repeated failure (a still-broken parser retried each sync) does not pile up
  /// duplicate items.
  bool hasOpenQueueRef(String kind, int refId) {
    final r = _db.select(
        'SELECT 1 FROM queue_items WHERE kind = ? AND ref_id = ? AND resolved_at IS NULL LIMIT 1',
        [kind, refId]);
    return r.isNotEmpty;
  }

  /// Resolves any open queue item pointing at this reference, e.g. a
  /// parse_failure that a fixed parser has now succeeded on.
  void resolveOpenQueueRef(String kind, int refId) {
    _db.execute(
      'UPDATE queue_items SET resolved_at = ? WHERE kind = ? AND ref_id = ? AND resolved_at IS NULL',
      [_nowMs(), kind, refId],
    );
  }

  ResultSet openQueueRows() => _db.select(
      'SELECT * FROM queue_items WHERE resolved_at IS NULL ORDER BY created_at DESC');

  /// The parse outcome flag of a raw message (1 ok, 0 failed, null unparsed).
  int? rawParseOk(int rawId) {
    final r = _db.select('SELECT parse_ok FROM raw_messages WHERE id = ?', [rawId]);
    return r.isEmpty ? null : r.first['parse_ok'] as int?;
  }

  bool hasOpenQueue(String kind, int accountId) {
    final r = _db.select(
        'SELECT 1 FROM queue_items WHERE kind = ? AND account_id = ? AND resolved_at IS NULL LIMIT 1',
        [kind, accountId]);
    return r.isNotEmpty;
  }

  /// Resolves an account's open items of [kind], once the person has answered
  /// what raised them.
  void resolveOpenQueueForAccount(String kind, int accountId) {
    _db.execute(
      'UPDATE queue_items SET resolved_at = ? WHERE kind = ? AND account_id = ? AND resolved_at IS NULL',
      [_nowMs(), kind, accountId],
    );
  }

  void resolveQueue(int id) {
    _db.execute(
        'UPDATE queue_items SET resolved_at = ? WHERE id = ? AND resolved_at IS NULL',
        [_nowMs(), id]);
  }

  int openQueueCount() =>
      _db.select('SELECT COUNT(*) AS c FROM queue_items WHERE resolved_at IS NULL')
          .first['c'] as int;

  // ── Helpers ─────────────────────────────────────────────────────
  static int _nowMs() => DateTime.now().toUtc().millisecondsSinceEpoch;
  static int _ms(DateTime dt) => dt.toUtc().millisecondsSinceEpoch;
  static int? _msn(DateTime? dt) => dt?.toUtc().millisecondsSinceEpoch;
  static DateTime? _dt(Object? v) {
    if (v == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
  }
}
