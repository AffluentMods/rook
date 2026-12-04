import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/categorize.dart';
import '../core/dedupe.dart';
import '../core/merchants.dart';
import '../core/reconcile.dart';
import '../core/transfers.dart';
import '../core/txn_view.dart';
import '../ingest/email_view.dart';
import '../ingest/parser.dart';
import '../ingest/parsers/amazon_enrichment.dart';
import '../ingest/push.dart';
import '../ingest/registry.dart';
import '../models/account.dart';
import '../models/balance_entry.dart';
import '../models/category.dart';
import '../models/health.dart';
import '../models/queue_item.dart';
import '../models/reconcile_result.dart';
import '../models/spend_summary.dart';
import '../models/transaction.dart';
import 'rook_database.dart';

/// The on-device ledger: screen-facing queries returning domain models, plus
/// the ingest pipeline (dedupe write-through, event-driven reconciliation, and
/// transfer matching) built on the core engine.
class LedgerRepository {
  LedgerRepository(this.db);

  final RookDatabase db;

  /// Reconcile results produced since the last drain, so a foreground sync can
  /// present the result sheet for anything that changed. Background syncs simply
  /// never drain it.
  final List<ReconcileResult> _reconcileBuffer = [];

  /// Returns and clears the buffered reconcile results, keeping only the most
  /// recent per account: a sync that back-fills months of balance mail would
  /// otherwise queue a sheet for every historical week.
  List<ReconcileResult> drainReconcileResults() {
    final latest = <int, ReconcileResult>{};
    for (final r in _reconcileBuffer) {
      final prev = latest[r.accountId];
      if (prev == null || !r.windowEnd.isBefore(prev.windowEnd)) {
        latest[r.accountId] = r;
      }
    }
    _reconcileBuffer.clear();
    return latest.values.toList();
  }

  // ── Screen-facing reads ─────────────────────────────────────────
  List<Account> accountsWithBalances() {
    final now = DateTime.now().toUtc();
    return [for (final r in db.allAccountRows()) _accountFromRow(r, now)];
  }

  List<LedgerTransaction> transactions({
    int? accountId,
    bool includeTransfers = false,
    String? status,
    DateTime? from,
    DateTime? to,
  }) {
    final rows = db.queryTxns(
      accountId: accountId,
      includeTransfers: includeTransfers,
      status: status,
      from: from,
      to: to,
    );
    return [for (final r in rows) _txnFromRow(r)];
  }

  SpendSummary spendSummary({DateTime? from, DateTime? to}) {
    final now = DateTime.now();
    final start = from ?? DateTime(now.year, now.month, 1);
    final end = to ?? now;
    final rows = db.queryTxns(
        from: start, to: end, includeTransfers: false, limit: 5000);
    final byCategory = <String?, int>{};
    var total = 0;
    for (final r in rows) {
      final amount = r['amount_cents'] as int;
      if (amount >= 0) continue; // spending only
      final category = r['category'] as String?;
      // Transfers and reconciliation drift are not spending.
      if (category == Category.transfer.slug ||
          category == Category.unattributed.slug) {
        continue;
      }
      byCategory[category] = (byCategory[category] ?? 0) + amount;
      total += amount;
    }
    final categories = [
      for (final e in byCategory.entries)
        SpendCategory(category: e.key, amountCents: e.value)
    ];
    return SpendSummary(
      currency: 'USD',
      totalCents: total,
      categories: categories,
      from: start,
      to: end,
    );
  }

  List<QueueItem> openQueue() {
    return [
      for (final r in db.openQueueRows())
        QueueItem(
          id: r['id'] as int,
          kind: QueueKind.fromSlug(r['kind'] as String?),
          summary: r['summary'] as String,
          createdAt: _dt(r['created_at']),
          accountId: r['account_id'] as int?,
          payload: _decodePayload(r['payload'] as String?),
        )
    ];
  }

  void resolveQueue(int id) => db.resolveQueue(id);

  /// Renames an account, so an auto-created name ("Capital One ••1234") can be
  /// changed to whatever the user calls it.
  void renameAccount(int id, String name) => db.setAccountName(id, name);

  // ── Manual edits ────────────────────────────────────────────────
  // What the person corrects by hand follows the same rule as everything else
  // in the ledger: a correction is a new row, never an overwrite.

  /// An account's recorded balances, newest first, each with the adjustment
  /// its reconcile booked.
  List<BalanceEntry> balanceHistory(int accountId, {int limit = 50}) => [
        for (final r in db.observationsFor(accountId, limit: limit))
          BalanceEntry(
            id: r['id'] as int,
            balanceCents: r['balance_cents'] as int,
            asOf: _dt(r['as_of']),
            source: r['source'] as String,
            applied: r['reconciled_at'] != null,
            adjustmentCents: r['drift_cents'] as int?,
            isOpening: (r['is_opening'] as int) == 1,
          )
      ];

  /// Records a balance the person read from their bank, as of now. Like a
  /// balance email it is a new observation: it reconciles against the one
  /// before, and any difference is booked as an adjustment, so the ledger still
  /// adds up and the account shows exactly what was entered. [statedCents] is
  /// the figure as the bank states it, so for a card it is what is owed.
  /// [asOf] defaults to now. Returns the adjustment booked, zero when the
  /// ledger already agreed.
  int setBalance(int accountId, int statedCents, {DateTime? asOf}) {
    final row = db.accountRowById(accountId);
    if (row == null) throw ArgumentError('no account $accountId');
    final isCredit = (row['account_type'] as String?) == 'credit';
    final stored =
        storedBalanceCents(isCredit: isCredit, statedCents: statedCents);
    // What the person enters is the newest word on the balance. An email can
    // state a date later than the moment it lands (statement dates sit at
    // noon), so a balance set the same morning goes just after it rather than
    // being filed as history.
    var when = (asOf ?? DateTime.now()).toUtc();
    final latest = db.latestReconciledObservation(accountId);
    if (latest != null) {
      final latestAt = _dt(latest['as_of']);
      if (!when.isAfter(latestAt)) {
        when = latestAt.add(const Duration(seconds: 1));
      }
    }
    final obsId = db.insertObservation(
      accountId: accountId,
      balanceCents: stored,
      asOf: when,
      asOfIsExact: true,
      source: 'manual',
    );
    return _reconcileAccount(accountId, obsId, stored, when, manual: true);
  }

  /// Adds a transaction the alerts missed, such as cash or a card that sends
  /// none. It is marked as added by the person and stays provisional until a
  /// balance confirms it. With no [category], the category engine decides, and
  /// money coming in counts as income unless a rule says otherwise. Returns
  /// the new row's id.
  int addTransaction({
    required int accountId,
    required int amountCents,
    required DateTime occurredAt,
    DateTime? observedAt,
    required String merchant,
    Category? category,
  }) {
    final name = merchant.trim();
    var cat = category;
    var source = CategorySource.user;
    if (cat == null) {
      final guess = categorize(normalizeMerchant(name), null,
          overrides: db.allMerchantOverrides());
      cat = guess.category;
      source = guess.source;
      if (amountCents > 0 && source == CategorySource.defaulted) {
        cat = Category.income;
        source = CategorySource.rule;
      }
    }
    final id = db.insertTxn(
      accountId: accountId,
      amountCents: amountCents,
      occurredAt: occurredAt,
      observedAt: observedAt,
      merchantRaw: name,
      merchant: name,
      category: cat.slug,
      categorySource: source.slug,
      source: 'manual',
      dedupeKey: _manualKey(accountId),
    );
    _matchTransfers(id);
    return id;
  }

  /// Corrects a transaction. A new name is a label, changed in place. A new
  /// amount or date corrects money, so the original is voided (kept, and still
  /// known to dedupe, so its alert cannot bring it back) and a corrected row
  /// replaces it. Returns the id of the row that now stands for it.
  int editTransaction(int id,
      {int? amountCents, DateTime? occurredAt, String? merchant}) {
    final r = db.txnById(id);
    if (r == null) throw ArgumentError('no transaction $id');
    final name = merchant?.trim();
    final renamed = name != null && name.isNotEmpty && name != r['merchant'];
    final amount = amountCents ?? r['amount_cents'] as int;
    final when = occurredAt ?? _dt(r['occurred_at']);
    final newAmount = amount != r['amount_cents'];
    final newDate =
        when.toUtc().millisecondsSinceEpoch != r['occurred_at'] as int;
    if (!newAmount && !newDate) {
      if (renamed) db.updateTxnFields(id, merchant: name);
      return id;
    }
    final accountId = r['account_id'] as int;
    db.setTxnStatus(id, 'voided');
    final newId = db.insertTxn(
      accountId: accountId,
      amountCents: amount,
      occurredAt: when,
      // The alert's time no longer applies once the date is corrected.
      observedAt: newDate ? null : _dtn(r['observed_at']),
      postedAt: _dtn(r['posted_at']),
      merchantRaw: r['merchant_raw'] as String?,
      merchant: renamed ? name : r['merchant'] as String?,
      category: r['category'] as String?,
      categorySource: r['category_source'] as String,
      detail: r['detail'] as String?,
      source: 'manual',
      dedupeKey: _manualKey(accountId),
      rawMessageId: r['raw_message_id'] as int?,
      isTransfer: (r['is_transfer'] as int) == 1,
      replacesId: id,
    );
    final group = r['transfer_group_id'] as int?;
    if (group != null) db.assignTransferGroup(newId, group);
    return newId;
  }

  /// Removes a transaction by voiding it: it stops counting everywhere but
  /// stays in the ledger, so [restoreTransaction] can bring it back, and dedupe
  /// still recognizes it if its alert arrives again. Returns its status before
  /// removal, for the undo.
  String removeTransaction(int id) {
    final r = db.txnById(id);
    if (r == null) throw ArgumentError('no transaction $id');
    db.setTxnStatus(id, 'voided');
    return r['status'] as String;
  }

  /// Undoes [removeTransaction], putting back the status it had.
  void restoreTransaction(int id, String status) => db.setTxnStatus(id, status);

  /// Explains a reconcile adjustment, in whole or in part, as money moved
  /// between two of the person's accounts. Most often it is a card payment
  /// from a bank account that no alert reported: the card's balance email
  /// shows less owed than expected, so the card books an unexplained
  /// difference, while the bank still counts the money as there.
  ///
  /// On the adjustment's account, [amountCents] of it becomes a transfer and
  /// any rest stays an adjustment, on the same date, so that balance does not
  /// move. The other account gets the matching leg. An unexplained adjustment
  /// there of exactly the opposite amount within a week is taken as that leg,
  /// since that balance already saw the money go. Otherwise a new transfer is
  /// recorded on the adjustment's date, which moves the other balance when
  /// the date is after that account's latest balance. The two legs are one
  /// transfer, never spending, and the review item the difference raised is
  /// answered. Returns the other leg's id.
  int explainAdjustmentAsTransfer(int adjustmentId,
      {required int otherAccountId, required int amountCents}) {
    final r = db.txnById(adjustmentId);
    if (r == null) throw ArgumentError('no transaction $adjustmentId');
    final total = r['amount_cents'] as int;
    final magnitude = amountCents.abs();
    if (total == 0 || magnitude == 0) {
      throw ArgumentError('nothing to explain');
    }
    final accountId = r['account_id'] as int;
    final here = db.accountRowById(accountId);
    final other = db.accountRowById(otherAccountId);
    if (here == null || other == null || accountId == otherAccountId) {
      throw ArgumentError('two different accounts are needed');
    }
    final when = _dt(r['occurred_at']);
    // The leg on this account keeps the adjustment's direction: money in to
    // a card that was paid, money out of a bank that paid.
    final leg = total > 0 ? magnitude : -magnitude;

    db.setTxnStatus(adjustmentId, 'voided');
    final hereLeg = _insertTransferLeg(accountId, leg, when,
        counterpart: other['display_name'] as String,
        status: 'confirmed',
        replacesId: adjustmentId);
    final rest = total - leg;
    if (rest != 0) {
      db.insertTxn(
        accountId: accountId,
        amountCents: rest,
        occurredAt: when,
        merchant: r['merchant'] as String?,
        category: 'unattributed',
        source: 'unattributed',
        status: 'confirmed',
        dedupeKey: _manualKey(accountId),
        replacesId: adjustmentId,
      );
    }

    final match = db.unexplainedAdjustmentNear(
        otherAccountId, -leg, when, const Duration(days: 7));
    final int otherLeg;
    if (match != null) {
      final matchId = match['id'] as int;
      db.setTxnStatus(matchId, 'voided');
      otherLeg = _insertTransferLeg(otherAccountId, -leg, _dt(match['occurred_at']),
          counterpart: here['display_name'] as String,
          status: 'confirmed',
          replacesId: matchId);
    } else {
      otherLeg = _insertTransferLeg(otherAccountId, -leg, when,
          counterpart: here['display_name'] as String, status: 'provisional');
    }
    final group = db.createTransferGroup(1.0, false);
    db.assignTransferGroup(hereLeg, group);
    db.assignTransferGroup(otherLeg, group);
    db.resolveOpenQueueForAccount('unattributed', accountId);
    return otherLeg;
  }

  /// One leg of a transfer the person recorded, named for the other account.
  int _insertTransferLeg(int accountId, int amountCents, DateTime when,
          {required String counterpart,
          required String status,
          int? replacesId}) =>
      db.insertTxn(
        accountId: accountId,
        amountCents: amountCents,
        occurredAt: when,
        merchant: counterpart,
        category: Category.transfer.slug,
        categorySource: CategorySource.user.slug,
        source: 'manual',
        status: status,
        dedupeKey: _manualKey(accountId),
        isTransfer: true,
        replacesId: replacesId,
      );

  /// Folds account [fromId] into [intoId], for two accounts that are one card
  /// (typically one made from a message that printed no card number and one
  /// from a message that did). Transactions, balances and review items move
  /// over, the target takes the card number if it had none, and the emptied
  /// account is removed. Messages that failed because the issuer had two
  /// accounts to choose between get another look on the next sync. Returns how
  /// many transactions moved.
  int mergeAccounts(int fromId, int intoId) {
    if (fromId == intoId) return 0;
    final moved = db.mergeAccountInto(fromId, intoId);
    db.setMetaValue('parser_signature', '');
    db.setMetaValue('push_parser_signature', '');
    return moved;
  }

  var _manualSeq = 0;

  /// A dedupe key no alert can produce, for a row the person made.
  String _manualKey(int accountId) => dedupeKeyExternal(accountId,
      'manual:${DateTime.now().microsecondsSinceEpoch}:${_manualSeq++}');

  /// Checkpoints the write-ahead log and returns the ledger file path, ready to
  /// be shared out as a backup.
  String prepareExport() {
    db.checkpoint();
    return db.path;
  }

  /// The extracted text of an archived message, so a parse failure can be read
  /// in the app to fix or add a parser.
  String? failingEmailText(int rawMessageId) => db.rawBodyText(rawMessageId);

  /// Resolves stale parse-failure queue items whose message has since parsed
  /// (after a parser fix or a newly added sender), including legacy items that
  /// predate reference tracking by reading the raw message id from the payload.
  void pruneParseFailureQueue() {
    for (final r in db.openQueueRows()) {
      if (r['kind'] != 'parse_failure') continue;
      var rid = r['ref_id'] as int?;
      if (rid == null) {
        final payload = _decodePayload(r['payload'] as String?);
        final v = payload?['raw_message_id'];
        if (v is int) rid = v;
      }
      if (rid != null && db.rawParseOk(rid) == 1) {
        db.resolveQueue(r['id'] as int);
      }
    }
  }

  void updateTransaction(
    int id, {
    String? category,
    String? merchant,
    String? notes,
    bool? isTransfer,
  }) {
    db.updateTxnFields(id,
        category: category,
        merchant: merchant,
        notes: notes,
        isTransfer: isTransfer);
  }

  /// How many transactions carry [merchantNorm], for the live blast-radius count
  /// on the correction sheet.
  int merchantCorrectionCount(String merchantNorm) =>
      db.countTxnsForMerchant(merchantNorm);

  /// Applies a category correction. With [applyToMerchant] the correction is
  /// remembered as a merchant override that beats the rule table and updates
  /// every matching row; otherwise only this one transaction changes. Returns
  /// how many rows were affected.
  int correctCategory(
    int txnId,
    Category category, {
    required bool applyToMerchant,
    String? merchantNorm,
  }) {
    if (applyToMerchant && merchantNorm != null && merchantNorm.isNotEmpty) {
      db.upsertMerchantOverride(merchantNorm, category.slug);
      return db.recategorizeMerchant(merchantNorm, category.slug);
    }
    db.setTxnCategory(txnId, category.slug, CategorySource.user.slug);
    return 1;
  }

  /// Re-runs the rule table and overrides over rows that a rule or the default
  /// assigned, upgrading any that now match a more specific rule or override.
  /// User corrections and transfers are never touched, and a row is never
  /// downgraded to the default, so an ACH-memo income row survives a re-run.
  void recategorizeFromRules() {
    final overrides = db.allMerchantOverrides();
    for (final r in db.recategorizableTxns()) {
      if ((r['is_transfer'] as int) == 1) continue;
      final result = categorize(r['merchant'] as String?, null, overrides: overrides);
      if (result.source == CategorySource.defaulted) continue;
      final current = r['category'] as String?;
      if (current == result.category.slug) continue;
      db.setTxnCategory(r['id'] as int, result.category.slug, result.source.slug);
    }
  }

  /// Count of rows the catch-all categorized this calendar month, for the
  /// Settings rule-coverage line.
  int defaultedThisMonth() {
    final now = DateTime.now();
    return db.defaultedCountSince(DateTime(now.year, now.month, 1));
  }

  /// How many archived messages already exist from an address, for the live
  /// match count in the add-sender sheet.
  int archiveMatchCount(String address) => db.archiveCountFrom(address);

  static const Duration _senderSilenceThreshold = Duration(days: 14);

  /// Per-sender feed health for the configured senders, using the same status
  /// vocabulary as the rest of the app.
  List<SenderHealth> senderHealth(List<String> configured) {
    final stats = <String, Row>{};
    for (final r in db.senderStatsRows()) {
      stats[(r['addr'] as String)] = r;
    }
    final now = DateTime.now();
    return [
      for (final address in configured)
        _senderHealthFor(address, stats[address.toLowerCase()], now),
    ];
  }

  SenderHealth _senderHealthFor(String address, Row? row, DateTime now) {
    if (row == null) {
      return SenderHealth(
          address: address,
          state: SenderState.waiting,
          arrived: 0,
          parsed: 0,
          failed: 0);
    }
    final arrived = (row['arrived'] as int?) ?? 0;
    final parsed = (row['parsed'] as int?) ?? 0;
    final failed = (row['failed'] as int?) ?? 0;
    final lastReceived = _dtn(row['last_received']);
    SenderState state;
    int? silentDays;
    if (arrived == 0) {
      state = SenderState.waiting;
    } else if (parsed == 0 && failed > 0) {
      state = SenderState.failing;
    } else if (parsed == 0) {
      state = SenderState.waiting; // only marketing seen so far
    } else {
      final days = lastReceived == null ? 0 : now.difference(lastReceived).inDays;
      if (days > _senderSilenceThreshold.inDays) {
        state = SenderState.silent;
        silentDays = days;
      } else {
        state = SenderState.ok;
      }
    }
    return SenderHealth(
      address: address,
      state: state,
      arrived: arrived,
      parsed: parsed,
      failed: failed,
      lastActivity: lastReceived,
      silentDays: silentDays,
    );
  }

  /// The five figures that say whether the ledger can be trusted.
  LedgerHealth ledgerHealth() {
    final gap = db.lastCaptureGap();
    // Guard against a gap row stamped at (or near) the epoch, which the native
    // layer can emit with a zero timestamp and which otherwise renders as an
    // absurd "20000 days ago".
    var gapStart = gap == null ? null : _dt(gap['started_at']);
    if (gapStart != null && gapStart.isBefore(DateTime(2020))) gapStart = null;
    return LedgerHealth(
      unparsedBacklog: db.unparsedBacklogCount(),
      openQueue: db.openQueueCount(),
      defaultedThisMonth: defaultedThisMonth(),
      neverConfirmed: db.neverConfirmedCount(),
      lastGapStart: gapStart,
      lastGapEnd: gapStart == null ? null : _dtn(gap!['ended_at']),
    );
  }

  // ── Ingest pipeline ─────────────────────────────────────────────
  /// Archives an email and parses it. Returns true if a new message was stored
  /// (false if it was a duplicate).
  bool ingestEmail({
    required String externalId,
    required Uint8List rawBytes,
    required EmailView email,
    required ParserRegistry registry,
  }) {
    final rawId = db.insertRaw(
      source: 'gmail',
      fromAddress: email.fromAddress,
      externalId: externalId,
      bodySha256: sha256.convert(rawBytes).toString(),
      payload: rawBytes,
      bodyText: _viewableText(email),
      receivedAt: email.date,
    );
    if (rawId == null) return false; // duplicate
    _parseEmail(rawId, email, registry);
    return true;
  }

  /// What "View email" shows for a message: the text parsers read first and,
  /// when the message has another rendering, that one too, so a failure can be
  /// diagnosed from either.
  static String _viewableText(EmailView email) {
    final alternate = email.alternateText;
    if (alternate == null) return email.text;
    return '${email.text}\n\n[HTML version]\n\n$alternate';
  }

  /// Parses archived mail again from its stored copy when the parsers or the
  /// routing table changed since the archive was last examined (an update that
  /// fixed a template or added one). Skipped and failed messages get another
  /// look without a re-download, so a fix back-fills the months of mail already
  /// on the phone instead of applying only to what arrives after it. [decode]
  /// turns a stored raw message back into what a parser sees.
  void reparseArchived(
      ParserRegistry registry, EmailView? Function(Uint8List raw) decode) {
    final signature = registry.signature;
    if (db.metaValue('parser_signature') == signature) return;
    for (final id in db.reparseCandidateIds()) {
      // One unreadable message must not wedge the pass: the signature would
      // never be recorded and every later sync would repeat the whole pass.
      try {
        final payload = db.rawPayload(id);
        final view = payload == null ? null : decode(payload);
        if (view == null) continue;
        // Refresh the stored text too, so viewing a failure shows what the
        // current extraction produces.
        db.setRawBodyText(id, _viewableText(view));
        _parseEmail(id, view, registry);
      } catch (_) {}
    }
    db.setMetaValue('parser_signature', signature);
  }

  void _parseEmail(int rawId, EmailView email, ParserRegistry registry) {
    // Amazon order and shipment mail feeds enrichment, not the ledger.
    if (registry.isAmazonSender(email.fromAddress)) {
      _ingestAmazon(rawId, email);
      db.markRawParsed(rawId, parserName: 'amazon', ok: true);
      return;
    }

    final match = registry.route(email.fromAddress, email.subject);
    if (match == null) {
      // A known issuer's marketing or servicing mail (unrecognized subject) is
      // a quiet no-op. A sender we route for at all is marked parsed so it is
      // not retried; a sender with no parser keeps parser_name null so a later
      // run can pick it up.
      if (registry.senderKnown(email.fromAddress)) {
        db.markRawParsed(rawId, parserName: 'no_route', ok: true);
      } else {
        db.markRawParsed(rawId, ok: true);
      }
      return;
    }

    final parser = match.parser;
    try {
      final result = match.parse(email);
      _applyParseResult(result,
          institution: parser.institution,
          source: 'email',
          rawMessageId: rawId,
          observedAt: email.date);
      db.markRawParsed(rawId,
          parserName: parser.institution, parserVersion: parser.version, ok: true);
      // A previous failure on this message, if any, is now resolved.
      db.resolveOpenQueueRef('parse_failure', rawId);
    } on ParseError catch (e) {
      db.markRawParsed(rawId,
          parserName: parser.institution, ok: false, error: e.message);
      // One open item per message: a still-broken parser retried each sync must
      // not pile up duplicates.
      if (!db.hasOpenQueueRef('parse_failure', rawId)) {
        db.insertQueue(
          kind: 'parse_failure',
          refTable: 'raw_messages',
          refId: rawId,
          summary: 'Could not parse: ${email.subject}',
          payload: jsonEncode(
              {'subject': email.subject, 'reason': e.message, 'raw_message_id': rawId}),
        );
      }
    }
  }

  /// Parses an Amazon order or shipment email into shipment rows for later
  /// enrichment. Never creates a transaction: the card issuer makes the charge.
  void _ingestAmazon(int rawId, EmailView email) {
    var added = false;
    for (final s in AmazonEnrichmentParser().parse(email)) {
      db.insertShipment(
        orderId: s.orderId,
        amountCents: s.amountCents,
        itemTitle: s.itemTitle,
        extraItems: s.extraItems,
        orderedAt: s.orderedAt,
        rawMessageId: rawId,
      );
      added = true;
    }
    // A shipment can arrive after its charge, so retry recent Amazon rows that
    // are still without a detail line.
    if (added) _enrichRecentAmazonTxns();
  }

  /// Attaches an Amazon item title to a card transaction when an unmatched
  /// shipment matches on amount and falls within five days. The merchant stays
  /// Amazon; the item title becomes the detail line. Idempotent: a matched
  /// shipment is skipped, and a transaction that already has a detail is left
  /// alone. Shipments older than 30 days are ignored so matching does not retry
  /// forever.
  void _enrichAmazonTxn(int txnId, int amountCents, DateTime occurredAt) {
    final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 30));
    final rows = db.unmatchedShipmentsNear(
        occurredAt, const Duration(days: 5), cutoff);
    for (final s in rows) {
      final shipmentAmount = s['amount_cents'] as int?;
      if (shipmentAmount == null) continue;
      if (shipmentAmount.abs() != amountCents.abs()) continue;
      // Store the item title as data; the "and N more" join for multi-item
      // shipments is composed at display time so it stays localizable.
      db.setTxnDetail(txnId, s['item_title'] as String, CategorySource.enrichment.slug);
      db.markShipmentMatched(s['id'] as int, txnId);
      return;
    }
  }

  void _enrichRecentAmazonTxns() {
    final now = DateTime.now();
    final rows = db.queryTxns(
        from: DateTime(now.year, now.month - 1, now.day),
        to: now,
        includeTransfers: false,
        limit: 500);
    for (final r in rows) {
      if (r['merchant'] != 'Amazon') continue;
      if ((r['detail'] as String?) != null) continue;
      _enrichAmazonTxn(
          r['id'] as int, r['amount_cents'] as int, _dt(r['occurred_at']));
    }
  }

  /// Archives a captured notification and reads it. One a parser knows (an
  /// Amex account snapshot states the balance) feeds the ledger like an email
  /// would; one no parser knows is kept unread, so a parser added later can
  /// read it. Returns true if the capture was new.
  bool ingestPush(Map<String, dynamic> capture,
      {PushRegistry registry = const PushRegistry()}) {
    final uuid = (capture['uuid'] ?? '').toString();
    if (uuid.isEmpty) return false;
    final payloadJson = jsonEncode(capture);
    final bytes = Uint8List.fromList(utf8.encode(payloadJson));
    final capturedAt = capture['capturedAt'];
    final received = capturedAt is int
        ? DateTime.fromMillisecondsSinceEpoch(capturedAt, isUtc: true)
        : DateTime.now().toUtc();
    final view = PushView.fromCapture(capture);
    final package = capture['package'];
    final rawId = db.insertRaw(
      source: 'push',
      fromAddress: package is String ? package : null,
      externalId: uuid,
      bodySha256: sha256.convert(bytes).toString(),
      payload: bytes,
      bodyText: view == null ? null : [?view.title, view.text].join('\n'),
      receivedAt: received,
    );
    if (rawId == null) return false;
    _parsePush(rawId, view, registry);
    return true;
  }

  void _parsePush(int rawId, PushView? push, PushRegistry registry) {
    final parser = push == null ? null : registry.route(push);
    if (push == null || parser == null) {
      db.markRawParsed(rawId, parserName: 'no_route', ok: true);
      return;
    }
    final name = '${parser.institution}_push';
    try {
      final result = parser.parse(push);
      _applyParseResult(result,
          institution: parser.institution,
          source: 'push',
          rawMessageId: rawId,
          observedAt: push.postedAt);
      db.markRawParsed(rawId,
          parserName: name, parserVersion: parser.version, ok: true);
      db.resolveOpenQueueRef('parse_failure', rawId);
    } on ParseError catch (e) {
      db.markRawParsed(rawId, parserName: name, ok: false, error: e.message);
      if (!db.hasOpenQueueRef('parse_failure', rawId)) {
        final subject =
            '${institutionDisplayName(parser.institution)} notification';
        db.insertQueue(
          kind: 'parse_failure',
          refTable: 'raw_messages',
          refId: rawId,
          summary: 'Could not parse: $subject',
          payload: jsonEncode(
              {'subject': subject, 'reason': e.message, 'raw_message_id': rawId}),
        );
      }
    }
  }

  /// Reads captured notifications again when the notification parsers
  /// changed: one kept unread, or one that failed, gets another look. Runs
  /// once per parser signature, like [reparseArchived] for mail.
  void reparsePushes({PushRegistry registry = const PushRegistry()}) {
    if (db.metaValue('push_parser_signature') == registry.signature) return;
    for (final id in db.pushReparseCandidateIds()) {
      try {
        final payload = db.rawPayload(id);
        if (payload == null) continue;
        final capture = jsonDecode(utf8.decode(payload));
        if (capture is! Map<String, dynamic>) continue;
        _parsePush(id, PushView.fromCapture(capture), registry);
      } catch (_) {
        // One unreadable capture must not stop the rest.
      }
    }
    db.setMetaValue('push_parser_signature', registry.signature);
  }

  /// Records a capture-gap marker uploaded by the native layer.
  void ingestGap(Map<String, dynamic> gap) {
    final deviceId = (gap['deviceId'] ?? 'device').toString();
    final startedMs = gap['startedAt'];
    if (startedMs is! int) return;
    final started = DateTime.fromMillisecondsSinceEpoch(startedMs, isUtc: true);
    if (db.gapExists(deviceId, started)) return;
    final endedMs = gap['endedAt'];
    db.insertGap(
      deviceId: deviceId,
      startedAt: started,
      endedAt: endedMs is int
          ? DateTime.fromMillisecondsSinceEpoch(endedMs, isUtc: true)
          : null,
      reason: gap['reason'] as String?,
    );
  }

  /// Resolves the account for a parsed row, creating one from the email if it is
  /// not yet known. This is what keeps account identity (last4s, names) out of
  /// the source: accounts are discovered from the user's own mail at runtime.
  int _resolveAccount(String institution, String? last4) {
    // With more than one card at an issuer, a message that names none cannot be
    // placed: guessing would book one card's activity on the other. It fails
    // instead, and the message waits in the queue.
    if (last4 == null && db.accountCountForInstitution(institution) > 1) {
      throw ParseError('no card number to tell $institution accounts apart');
    }
    final existing = last4 != null
        ? db.accountIdByInstitutionLast4(institution, last4)
        : db.accountIdByInstitution(institution);
    if (existing != null) return existing;
    if (last4 != null) {
      // An issuer's only account, made from a message that printed no card
      // number, is this card: it takes the number, rather than a second
      // account being made for the same card.
      final sole = db.soleNumberlessAccount(institution);
      if (sole != null) {
        db.adoptLast4(sole, last4,
            defaultName: institutionDisplayName(institution),
            numberedName: '${institutionDisplayName(institution)} ••$last4');
        return sole;
      }
    }
    final slug = last4 != null ? '${institution}_$last4' : institution;
    final name = last4 != null
        ? '${institutionDisplayName(institution)} ••$last4'
        : institutionDisplayName(institution);
    return db.createAccount(
      slug: slug,
      displayName: name,
      institution: institution,
      accountType: institutionAccountType(institution),
      last4: last4,
    );
  }

  void _applyParseResult(ParseResult result,
      {required String institution,
      required String source,
      required int rawMessageId,
      required DateTime observedAt}) {
    final overrides = db.allMerchantOverrides();
    for (final pt in result.transactions) {
      final accountId = _resolveAccount(institution, pt.last4);
      final merch = normalizeMerchant(pt.merchantRaw);
      // A stable issuer reference makes the strongest dedupe key; otherwise
      // bucket by the alert's real time, not the stated date's noon, so two
      // same-day same-amount purchases stay distinct while a push and its email
      // for one purchase (seconds apart) still collapse.
      final key = pt.externalId != null
          ? dedupeKeyExternal(accountId, pt.externalId!)
          : dedupeKey(accountId, pt.amountCents, observedAt, merch);

      // A payment is a transfer, categorized as such, from either side: the
      // card's payment or the bank's withdrawal that paid it. Everything else
      // runs the category engine over the normalized merchant and the raw
      // description.
      final paysCard = pt.paysInstitution != null;
      final String category;
      final String categorySource;
      if (pt.isPayment || paysCard) {
        category = Category.transfer.slug;
        categorySource = CategorySource.rule.slug;
      } else {
        final result = categorize(merch, pt.descriptionRaw, overrides: overrides);
        category = result.category.slug;
        categorySource = result.source.slug;
      }

      final existing = db.txnByDedupe(accountId, key);
      if (existing == null) {
        final id = db.insertTxn(
          accountId: accountId,
          amountCents: pt.amountCents,
          occurredAt: pt.occurredAt,
          observedAt: observedAt,
          postedAt: pt.isPending ? null : pt.occurredAt,
          merchantRaw: pt.merchantRaw,
          merchant: merch,
          category: category,
          categorySource: categorySource,
          source: source,
          status: pt.isPending ? 'provisional' : 'confirmed',
          dedupeKey: key,
          rawMessageId: rawMessageId,
          isTransfer: pt.isPayment || paysCard,
        );
        // A payment is already a transfer: link it to the other side when
        // that is known. Otherwise look for a matching leg.
        if (pt.isPayment) {
          _linkCardPaymentToBank(id);
        } else if (paysCard) {
          _linkBankPaymentToCard(id, pt.paysInstitution!);
        } else {
          _matchTransfers(id);
        }
        if (merch == 'Amazon') {
          _enrichAmazonTxn(id, pt.amountCents, pt.occurredAt);
        }
      } else if (sourceWins(source, existing['source'] as String)) {
        db.upgradeTxn(
          existing['id'] as int,
          merchantRaw: pt.merchantRaw,
          merchant: merch,
          occurredAt: pt.occurredAt,
          source: source,
          rawMessageId: rawMessageId,
        );
      }
    }
    for (final pb in result.balances) {
      final accountId = _resolveAccount(institution, pb.last4);
      final accountRow = db.accountRowById(accountId);
      final isCredit = (accountRow?['account_type'] as String?) == 'credit';
      final stored =
          storedBalanceCents(isCredit: isCredit, statedCents: pb.statedCents);
      // as_of resolution: an exact date from the body wins; otherwise a
      // configured closing day, applied to the right month; otherwise the
      // message date.
      final closeDay = accountRow?['statement_close_day'] as int?;
      final asOf = pb.asOfIsExact
          ? pb.asOf
          : (closeDay != null ? resolveClosingDate(pb.asOf, closeDay) : pb.asOf);

      if (db.observationExistsForRaw(accountId, rawMessageId)) continue;
      if (db.hasMatchingObservation(
          accountId, stored, asOf, const Duration(hours: 12))) {
        continue;
      }

      final obsId = db.insertObservation(
        accountId: accountId,
        balanceCents: stored,
        asOf: asOf,
        asOfIsExact: pb.asOfIsExact,
        source: source,
        rawMessageId: rawMessageId,
      );
      // A balance no newer than the account's latest reconciled one is
      // history: a statement whose closing date precedes a weekly alert already
      // applied, or mail back-filled after a parser fix. Reconciling it against
      // the newer anchor would book their difference as a bogus plug, and it
      // cannot change the current balance, so it is recorded but kept out of
      // the reconcile chain.
      final latest = db.latestReconciledObservation(accountId);
      if (latest != null && !asOf.isAfter(_dt(latest['as_of']))) continue;
      _reconcileAccount(accountId, obsId, stored, asOf);
    }
  }

  /// How far apart the two sides of a card payment may be dated: the card
  /// credits a payment the day it is made, the bank posts the ACH a few
  /// business days later.
  static const Duration _paymentLinkWindow = Duration(days: 7);

  /// Books or links the card's side of a bank withdrawal that paid a card of
  /// [cardInstitution]. Without this the payment reaches the card only as its
  /// next balance, less owed than expected, and shows as an unexplained
  /// difference there.
  ///
  /// First the bank's own side: if a bank balance already saw the money go,
  /// as an unexplained adjustment of exactly this amount within a week, the
  /// withdrawal is that movement, so the adjustment is voided and the
  /// withdrawal takes its place in that reconcile window.
  ///
  /// Then the card's side, the first that applies: the card's own payment row
  /// (a Citi payment confirmation) when exactly one is unlinked nearby; else
  /// an unexplained adjustment of exactly this amount on the card within a
  /// week (the card's balance already showed the payment), which becomes the
  /// payment on its date; else, when the issuer has one card, a new payment
  /// on the card, provisional until the card's next balance. An issuer with
  /// several cards and nothing to match leaves the card side alone, since the
  /// memo does not say which card.
  void _linkBankPaymentToCard(int bankTxnId, String cardInstitution) {
    final bank = db.txnById(bankTxnId);
    if (bank == null) return;
    final bankAccountId = bank['account_id'] as int;
    final amount = bank['amount_cents'] as int; // negative: money out
    if (amount >= 0) return;
    final paid = -amount;
    final when = _dt(bank['occurred_at']);
    final bankSeen = _dtn(bank['observed_at']) ?? when;

    final bankAdj = db.unexplainedAdjustmentNear(
        bankAccountId, amount, bankSeen, _paymentLinkWindow);
    if (bankAdj != null) {
      db.setTxnStatus(bankAdj['id'] as int, 'voided');
      db.setTxnObservedAt(bankTxnId, _dt(bankAdj['occurred_at']));
      db.resolveOpenQueueForAccount('unattributed', bankAccountId);
    }

    final cards = db.accountIdsForInstitution(cardInstitution);
    if (cards.isEmpty) return;

    final payments = [
      for (final r in db.transferRowsNear(cards, paid, when, _paymentLinkWindow))
        if (r['transfer_group_id'] == null && r['source'] != 'manual') r
    ];
    if (payments.length == 1) {
      final group = db.createTransferGroup(1.0, true);
      db.assignTransferGroup(bankTxnId, group);
      db.assignTransferGroup(payments.single['id'] as int, group);
      return;
    }
    if (payments.length > 1) return; // which one is ambiguous

    final adjustments = [
      for (final card in cards)
        if (db.unexplainedAdjustmentNear(card, paid, when, _paymentLinkWindow)
            case final adj?)
          adj
    ];
    final int cardLeg;
    if (adjustments.length == 1) {
      final adj = adjustments.single;
      final adjId = adj['id'] as int;
      final cardAccountId = adj['account_id'] as int;
      final at = _dt(adj['occurred_at']);
      db.setTxnStatus(adjId, 'voided');
      cardLeg = _insertCardSideOfBankPayment(cardAccountId, bank,
          occurredAt: at, observedAt: at, status: 'confirmed', replacesId: adjId);
      db.resolveOpenQueueForAccount('unattributed', cardAccountId);
    } else if (adjustments.isEmpty && cards.length == 1) {
      cardLeg = _insertCardSideOfBankPayment(cards.single, bank,
          occurredAt: when, observedAt: bankSeen, status: 'provisional');
    } else {
      return;
    }
    final group = db.createTransferGroup(1.0, true);
    db.assignTransferGroup(bankTxnId, group);
    db.assignTransferGroup(cardLeg, group);
  }

  /// The card's side of a payment learned from the bank's withdrawal, named
  /// for the bank account.
  int _insertCardSideOfBankPayment(int cardAccountId, Row bank,
      {required DateTime occurredAt,
      required DateTime observedAt,
      required String status,
      int? replacesId}) {
    final bankAccount = db.accountRowById(bank['account_id'] as int);
    return db.insertTxn(
      accountId: cardAccountId,
      amountCents: -(bank['amount_cents'] as int),
      occurredAt: occurredAt,
      observedAt: observedAt,
      merchantRaw: bank['merchant_raw'] as String?,
      merchant: bankAccount?['display_name'] as String?,
      category: Category.transfer.slug,
      categorySource: CategorySource.rule.slug,
      source: 'email',
      status: status,
      dedupeKey: _cardSideKey(cardAccountId, bank['id'] as int),
      rawMessageId: bank['raw_message_id'] as int?,
      isTransfer: true,
      replacesId: replacesId,
    );
  }

  /// The dedupe key of a card-side payment made from bank row [bankTxnId], so
  /// that row can be told apart from the issuer's own report of the payment.
  String _cardSideKey(int cardAccountId, int bankTxnId) =>
      dedupeKeyExternal(cardAccountId, 'paid-from:$bankTxnId');

  /// Moves into the window ending at [asOf] a card payment learned from a bank
  /// alert seen after it, of exactly [amountCents], within a week: the card's
  /// balance at [asOf] already counted it. True when one was moved.
  bool _pullBankPaymentInto(int accountId, int amountCents, DateTime asOf) {
    if (amountCents <= 0) return false;
    final candidates = [
      for (final r in db.transferRowsNear(
          [accountId], amountCents, asOf, _paymentLinkWindow))
        if (r['status'] == 'provisional' &&
            (_dtn(r['observed_at']) ?? _dt(r['occurred_at'])).isAfter(asOf) &&
            _isCardSideOfBankPayment(r))
          r
    ];
    if (candidates.length != 1) return false;
    db.setTxnObservedAt(candidates.single['id'] as int, asOf);
    return true;
  }

  /// Whether [r] is a card-side payment booked from a bank withdrawal.
  bool _isCardSideOfBankPayment(Row r) {
    final group = r['transfer_group_id'] as int?;
    if (group == null) return false;
    final accountId = r['account_id'] as int;
    return db.transferPartners(group, r['id'] as int).any((partner) =>
        r['dedupe_key'] == _cardSideKey(accountId, partner['id'] as int));
  }

  /// Links a card's own payment row (a Citi payment confirmation) to the bank
  /// withdrawal that paid it. When that withdrawal already booked the card's
  /// side, the issuer's row replaces that stand-in, so the payment is counted
  /// once. Otherwise a single unlinked card-payment withdrawal of the same
  /// amount on a bank account nearby is paired with it.
  void _linkCardPaymentToBank(int cardTxnId) {
    final card = db.txnById(cardTxnId);
    if (card == null) return;
    final accountId = card['account_id'] as int;
    final paid = card['amount_cents'] as int;
    if (paid <= 0) return;
    final when = _dt(card['occurred_at']);

    for (final r
        in db.transferRowsNear([accountId], paid, when, _paymentLinkWindow)) {
      final group = r['transfer_group_id'] as int?;
      if (group == null || r['id'] == cardTxnId) continue;
      if (_isCardSideOfBankPayment(r)) {
        db.setTxnStatus(r['id'] as int, 'voided');
        db.assignTransferGroup(cardTxnId, group);
        return;
      }
    }

    final banks = db.accountIdsOfType('depository');
    final withdrawals = [
      for (final r in db.transferRowsNear(banks, -paid, when, _paymentLinkWindow))
        if (r['transfer_group_id'] == null && r['source'] != 'manual') r
    ];
    if (withdrawals.length != 1) return;
    final group = db.createTransferGroup(1.0, true);
    db.assignTransferGroup(cardTxnId, group);
    db.assignTransferGroup(withdrawals.single['id'] as int, group);
  }

  void _matchTransfers(int txnId) {
    final row = db.txnById(txnId);
    if (row == null) return;
    final txn = _viewFromRow(row);
    if (txn.isTransfer || txn.transferGroupId != null) return;
    final pool = [for (final r in db.transferPool(txn.occurredAt, matchWindow)) _viewFromRow(r)];
    final match = autoMatch(txn, pool);
    if (match != null) {
      final group = db.createTransferGroup(1.0, true);
      db.assignTransferGroup(txn.id, group);
      db.assignTransferGroup(match.id, group);
      // Both legs are internal movement, not spending: the matcher overrides
      // whatever the category engine guessed for the debit side.
      db.setTxnCategory(txn.id, Category.transfer.slug, CategorySource.rule.slug);
      db.setTxnCategory(match.id, Category.transfer.slug, CategorySource.rule.slug);
      return;
    }
    if (findTransferCandidates(txn, pool).length >= 2) {
      db.insertQueue(
        kind: 'unmatched_transfer',
        accountId: txn.accountId,
        summary: 'Multiple possible transfer matches to resolve',
        payload: jsonEncode({'txn_id': txn.id}),
      );
    }
  }

  /// Reconciles an account against a new balance and returns the adjustment
  /// booked. A [manual] balance (one the person set) must come out exactly as
  /// entered: no boundary shift, the whole difference booked as one adjustment,
  /// and no review item or result sheet, since the person just did the review.
  int _reconcileAccount(
      int accountId, int obsId, int obsBalance, DateTime obsAsOf,
      {bool manual = false}) {
    final accountRow = db.accountRowById(accountId);
    if (accountRow == null) return 0;
    final floor = accountRow['alert_floor_cents'] as int;
    final prevObs = db.latestReconciledObservation(accountId);
    final prevBalance = prevObs == null ? 0 : prevObs['balance_cents'] as int;
    // The first anchor establishes the true balance; the gap to the few
    // captured transactions is uncaptured history, an opening balance rather
    // than an anomaly, so it is booked without raising a review item.
    final isFirstAnchor = prevObs == null;
    final prevAsOf = prevObs == null
        ? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : _dt(prevObs['as_of']);
    ReconcileOutcome reconcile() => computeReconciliation(ReconcileInput(
          prevBalanceCents: prevBalance,
          prevAsOf: prevAsOf,
          observationBalanceCents: obsBalance,
          observationAsOf: obsAsOf,
          windowTxns: [
            for (final r in db.txnsBetween(accountId, prevAsOf, obsAsOf))
              _viewFromRow(r)
          ],
          alertFloorCents: floor,
          allowBoundaryShift: !manual,
        ));

    var outcome = reconcile();
    // A card balance that already shows a payment the bank reported after it:
    // the payment belongs in this window, not after it, or it counts twice.
    if (!manual &&
        !isFirstAnchor &&
        outcome.resolution == 'unattributed' &&
        _pullBankPaymentInto(accountId, outcome.unattributedCents, obsAsOf)) {
      outcome = reconcile();
    }

    for (final id in outcome.confirmTxnIds) {
      db.setTxnStatus(id, 'confirmed');
    }

    if (outcome.resolution == 'boundary_shift' &&
        outcome.boundaryTxnId != null) {
      db.shiftTxnOccurredAt(
          outcome.boundaryTxnId!, obsAsOf.add(const Duration(seconds: 1)));
    } else if (outcome.unattributedCents != 0) {
      // Each manual balance books its own adjustment; an hour bucket would
      // merge two corrections of the same size made close together.
      final key = manual
          ? dedupeKeyExternal(accountId, 'balance:$obsId')
          : dedupeKey(
              accountId, outcome.unattributedCents, obsAsOf, 'unattributed');
      if (db.txnByDedupe(accountId, key) == null) {
        db.insertTxn(
          accountId: accountId,
          amountCents: outcome.unattributedCents,
          occurredAt: obsAsOf,
          merchant: isFirstAnchor
              ? AdjustmentKind.opening
              : (manual ? AdjustmentKind.manual : AdjustmentKind.unexplained),
          category: 'unattributed',
          source: 'unattributed',
          status: 'confirmed',
          dedupeKey: key,
        );
      }
    }
    final booked =
        outcome.resolution == 'boundary_shift' ? 0 : outcome.unattributedCents;

    // Only a recent anchor is a to-do. History that arrives in bulk (the first
    // sync after an install, or mail back-filled after a parser fix) is booked
    // and visible in the reconcile history, but a months-old drift is not
    // something to act on.
    final actionable = !manual &&
        DateTime.now().toUtc().difference(obsAsOf) <= const Duration(days: 14);
    if (outcome.boundaryAmbiguous && actionable) {
      db.insertQueue(
        kind: 'boundary_ambiguous',
        accountId: accountId,
        summary: 'Two boundary transactions could explain the drift',
      );
    }
    if (outcome.largeUnattributed && !isFirstAnchor && actionable) {
      db.insertQueue(
        kind: 'unattributed',
        accountId: accountId,
        summary: 'Large unexplained drift booked to unattributed',
      );
    }

    if (isFirstAnchor) db.markObservationOpening(obsId);
    db.markObservationReconciled(obsId, outcome.driftCents);

    final result = ReconcileResult(
      accountId: accountId,
      accountName: accountRow['display_name'] as String,
      currency: 'USD',
      isOpening: isFirstAnchor,
      openingBalanceCents: prevBalance,
      activityCents: outcome.expectedCents - prevBalance,
      expectedCents: outcome.expectedCents,
      observedCents: obsBalance,
      driftCents: outcome.driftCents,
      confirmedCount: outcome.confirmTxnIds.length,
      unattributedCents: outcome.unattributedCents,
      needsReview: outcome.largeUnattributed && !isFirstAnchor,
      windowStart: prevAsOf,
      windowEnd: obsAsOf,
      driftBaseline: db.recentDrift(accountId).reversed.toList(),
    );
    if (!manual && result.changedSomething) _reconcileBuffer.add(result);
    return booked;
  }

  // ── Mapping ─────────────────────────────────────────────────────
  Account _accountFromRow(Row r, DateTime now) {
    final id = r['id'] as int;
    final expectedAnchor = r['expected_anchor_days'] as int?;
    final lastObs = db.latestObservation(id);
    final lastObsAt = lastObs == null ? null : _dt(lastObs['as_of']);
    return Account(
      id: id,
      slug: r['slug'] as String,
      displayName: r['display_name'] as String,
      institution: r['institution'] as String,
      accountType: AccountType.fromSlug(r['account_type'] as String?),
      currency: 'USD',
      currentBalanceCents: _currentBalance(id, lastObs),
      feedHealth: _feedHealth(expectedAnchor, lastObsAt, db.lastTxnAt(id), now),
      isActive: (r['is_active'] as int) == 1,
      last4: r['last4'] as String?,
      expectedAnchorDays: expectedAnchor,
      lastConfirmedAt: db.lastReconciledAt(id),
      lastObservationAt: lastObsAt,
      lastObservationManual: lastObs?['source'] == 'manual',
    );
  }

  int _currentBalance(int accountId, Row? lastObs) {
    if (lastObs != null) {
      final base = lastObs['balance_cents'] as int;
      return base + db.sumAmounts(accountId, after: _dt(lastObs['as_of']));
    }
    return db.sumAmounts(accountId);
  }

  FeedHealth _feedHealth(
      int? expectedAnchor, DateTime? lastObsAt, DateTime? lastTxnAt, DateTime now) {
    // A null anchor means the account has no balance feed at all (Amex, until
    // its balance preference is enabled). It renders as having no anchor rather
    // than as overdue, even when transactions are arriving.
    if (expectedAnchor == null) return FeedHealth.unconfigured;
    if (lastObsAt != null) {
      final days = now.difference(lastObsAt).inDays;
      if (days <= expectedAnchor) return FeedHealth.live;
      if (days <= 2 * expectedAnchor) return FeedHealth.stale;
      return FeedHealth.silent;
    }
    // Anchor expected but none yet. If transactions are arriving, the feed is
    // active but unreconciled (stale); otherwise nothing is configured.
    if (lastTxnAt != null) return FeedHealth.stale;
    return FeedHealth.unconfigured;
  }

  LedgerTransaction _txnFromRow(Row r) {
    return LedgerTransaction(
      id: r['id'] as int,
      accountId: r['account_id'] as int,
      amountCents: r['amount_cents'] as int,
      currency: 'USD',
      occurredAt: _dt(r['occurred_at']),
      source: TxnSource.fromSlug(r['source'] as String?),
      status: TxnStatus.fromSlug(r['status'] as String?),
      isTransfer: (r['is_transfer'] as int) == 1,
      postedAt: _dtn(r['posted_at']),
      observedAt: _dtn(r['observed_at']),
      merchantRaw: r['merchant_raw'] as String?,
      merchant: r['merchant'] as String?,
      category: r['category'] as String?,
      categorySource: CategorySource.fromSlug(r['category_source'] as String?),
      detail: r['detail'] as String?,
      transferGroupId: r['transfer_group_id'] as int?,
      notes: r['notes'] as String?,
    );
  }

  TxnView _viewFromRow(Row r) {
    return TxnView(
      id: r['id'] as int,
      accountId: r['account_id'] as int,
      amountCents: r['amount_cents'] as int,
      occurredAt: _dtn(r['observed_at']) ?? _dt(r['occurred_at']),
      merchant: r['merchant'] as String?,
      source: r['source'] as String,
      status: r['status'] as String,
      isTransfer: (r['is_transfer'] as int) == 1,
      transferGroupId: r['transfer_group_id'] as int?,
      postedAt: _dtn(r['posted_at']),
    );
  }

  Map<String, dynamic>? _decodePayload(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static DateTime _dt(Object? v) =>
      DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
  static DateTime? _dtn(Object? v) =>
      v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int, isUtc: true);
}
