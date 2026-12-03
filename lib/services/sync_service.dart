import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';

import '../data/ledger_repository.dart';
import '../ingest/email_view.dart';
import '../ingest/parser.dart';
import '../ingest/registry.dart';
import 'capture_channel.dart';
import 'secure_store.dart';

class SyncResult {
  const SyncResult({
    required this.ok,
    this.emailsArchived = 0,
    this.capturesDrained = 0,
    this.error,
  });

  final bool ok;
  final int emailsArchived;
  final int capturesDrained;
  final String? error;
}

/// Runs the two on-device ingest paths: draining the native push-capture buffer
/// and fetching issuer emails from Gmail over IMAP. Both feed the same store and
/// dedupe, so overlap between a push and its email collapses to one row.
class SyncService {
  SyncService(this.repo, this.store, this.capture);

  final LedgerRepository repo;
  final SecureStore store;
  final CaptureChannel capture;

  Future<SyncResult> syncAll() async {
    var captures = 0;
    var emails = 0;
    final errors = <String>[];
    try {
      captures = await _drainNative();
    } catch (e) {
      errors.add(e.toString());
    }
    // Before fetching, so back-filled history lands ahead of newly arrived mail.
    try {
      repo.reparseArchived(ParserRegistry(), _decodeArchived);
      repo.reparsePushes();
    } catch (e) {
      errors.add(e.toString());
    }
    try {
      emails = await _fetchEmail();
    } catch (e) {
      errors.add(e.toString());
    }
    // Clear parse-failure items whose message has since parsed (a fixed parser),
    // including legacy items from before failures were reference-tracked.
    try {
      repo.pruneParseFailureQueue();
    } catch (_) {}
    final error = errors.isEmpty ? null : errors.join('; ');
    if (error == null) {
      await store.writeLastSynced(DateTime.now());
    }
    return SyncResult(
      ok: error == null,
      emailsArchived: emails,
      capturesDrained: captures,
      error: error,
    );
  }

  /// Fast, offline-safe sync triggered when a new issuer push notification is
  /// captured. Drains Room and updates the ledger without touching IMAP.
  Future<SyncResult> syncPushOnly() async {
    var captures = 0;
    String? error;
    try {
      captures = await _drainNative();
      repo.reparsePushes();
      repo.pruneParseFailureQueue();
    } catch (e) {
      error = e.toString();
    }
    return SyncResult(
      ok: error == null,
      capturesDrained: captures,
      error: error,
    );
  }

  Future<int> _drainNative() async {
    // Notifications still in the shade first, then everything buffered.
    await capture.captureActive();
    final captures = await capture.drainCaptures();
    final captureIds = <int>[];
    for (final c in captures) {
      repo.ingestPush(c);
      final id = c['id'];
      if (id is int) captureIds.add(id);
    }
    await capture.ackCaptures(captureIds);

    final gaps = await capture.drainGaps();
    final gapIds = <int>[];
    for (final g in gaps) {
      repo.ingestGap(g);
      final id = g['id'];
      if (id is int) gapIds.add(id);
    }
    await capture.ackGaps(gapIds);

    return captures.length;
  }

  /// How many of the most recent issuer emails to consider on a full backfill,
  /// and the per-sender cap so a chatty sender (like Amazon) cannot crowd out
  /// quieter issuers.
  static const int _fetchCap = 500;
  static const int _perSenderCap = 150;
  static const int _headerChunkSize = 100;
  static const int _bodyChunkSize = 50;

  static const Duration _connectTimeout = Duration(seconds: 20);
  static const Duration _cmdTimeout = Duration(seconds: 25);
  static const Duration _fetchTimeout = Duration(seconds: 45);
  static const Duration _logoutTimeout = Duration(seconds: 5);

  static const String _metaMailbox = 'imap_mailbox';
  static const String _metaUidValidity = 'imap_uidvalidity';
  static const String _metaLastUid = 'imap_last_uid';
  static const String _metaSyncedSenders = 'imap_synced_senders';

  Future<int> _fetchEmail() async {
    final address = await store.readGmailAddress();
    final password = await store.readAppPassword();
    if (address == null || address.isEmpty || password == null || password.isEmpty) {
      return 0;
    }
    final senders = (await store.readSenders())
        .map((s) => s.toLowerCase().trim())
        .where((s) => s.isNotEmpty)
        .toSet();
    if (senders.isEmpty) {
      // Nothing to archive until the issuer senders are configured, so the sync
      // never pulls in unrelated mail.
      return 0;
    }

    final registry = ParserRegistry();
    final client = ImapClient(isLogEnabled: false);
    var archived = 0;
    try {
      await client
          .connectToServer('imap.gmail.com', 993, isSecure: true)
          .timeout(_connectTimeout);
      // Google displays the app password as four space-separated groups; accept
      // it however it was pasted.
      await client
          .login(address, password.replaceAll(RegExp(r'\s+'), ''))
          .timeout(_cmdTimeout);

      // Prefer Gmail's All Mail so archived issuer mail is included, not just
      // whatever is still in the inbox; fall back to the inbox otherwise.
      Mailbox mailbox;
      try {
        mailbox = await client
            .selectMailboxByPath('[Gmail]/All Mail')
            .timeout(_cmdTimeout);
      } catch (_) {
        mailbox = await client.selectInbox().timeout(_cmdTimeout);
      }

      final mailboxPath = mailbox.encodedPath;
      final uidValidity = mailbox.uidValidity?.toString() ?? '';
      final storedLastUid = int.tryParse(repo.db.metaValue(_metaLastUid) ?? '');
      final sameMailbox = uidValidity.isNotEmpty &&
          repo.db.metaValue(_metaMailbox) == mailboxPath &&
          repo.db.metaValue(_metaUidValidity) == uidValidity &&
          storedLastUid != null;
      final previouslySynced = sameMailbox
          ? _decodeSenderSet(repo.db.metaValue(_metaSyncedSenders))
          : <String>{};

      // Scope the fetch to the configured senders. Senders already backfilled
      // in this mailbox only scan UIDs above the watermark; new senders (or a
      // fresh mailbox) backfill up to [_perSenderCap] newest UIDs each so one
      // chatty sender cannot crowd out quieter issuers.
      final uids = <int>{};
      final succeededSenders = <String>{};
      var anySearchFailed = false;
      final uidNext = mailbox.uidNext;

      for (final sender in senders) {
        final isIncremental = sameMailbox && previouslySynced.contains(sender);
        if (isIncremental &&
            uidNext != null &&
            storedLastUid + 1 >= uidNext) {
          succeededSenders.add(sender);
          continue;
        }
        final criteria = isIncremental
            ? 'UID ${storedLastUid + 1}:* FROM "$sender"'
            : 'FROM "$sender"';
        try {
          final res = await client
              .uidSearchMessages(searchCriteria: criteria)
              .timeout(_cmdTimeout);
          succeededSenders.add(sender);
          final seq = res.matchingSequence;
          if (seq != null && seq.isNotEmpty) {
            final matched = seq.toList();
            if (isIncremental) {
              // RFC 3501 n:* returns the highest UID even when n > maxUid.
              uids.addAll(matched.where((u) => u > storedLastUid));
            } else {
              matched.sort((a, b) => b.compareTo(a));
              uids.addAll(matched.take(_perSenderCap));
            }
          }
        } catch (_) {
          // One sender's search failing must not sink the whole sync, but keep
          // the watermark conservative so we retry it next time.
          anySearchFailed = true;
        }
      }

      var maxSeenUid = sameMailbox ? storedLastUid : 0;
      if (uids.isNotEmpty) {
        final recent = uids.toList()..sort((a, b) => b.compareTo(a));
        final top = recent.take(_fetchCap).toList();
        if (top.first > maxSeenUid) maxSeenUid = top.first;

        // A cheap header pass decides which of those need a body fetch: only a
        // message-id not yet archived.
        final needsBody = <int>[];
        for (final chunk in _chunks(top, _headerChunkSize)) {
          final headers = await client
              .uidFetchMessages(
                MessageSequence.fromIds(chunk, isUid: true),
                'BODY.PEEK[HEADER.FIELDS (MESSAGE-ID)]',
              )
              .timeout(_cmdTimeout);
          for (final m in headers.messages) {
            final uid = m.uid;
            if (uid == null) continue;
            final mid = m.getHeaderValue('message-id') ?? 'uid:$uid';
            if (!repo.db.rawExists('gmail', mid)) needsBody.add(uid);
          }
        }

        if (needsBody.isNotEmpty) {
          // Fetch and ingest oldest first so transactions and earlier balances
          // land ahead of newer balance anchors.
          needsBody.sort();
          for (final chunk in _chunks(needsBody, _bodyChunkSize)) {
            final fetch = await client
                .uidFetchMessages(
                  MessageSequence.fromIds(chunk, isUid: true),
                  'BODY.PEEK[]',
                )
                .timeout(_fetchTimeout);
            final ordered = sortMessagesForIngest(fetch.messages, registry);
            for (final message in ordered) {
              if (_archiveMessage(message, senders, registry)) archived++;
            }
          }
        }
      }

      if (!anySearchFailed && uidValidity.isNotEmpty) {
        if (uidNext != null && uidNext - 1 > maxSeenUid) {
          maxSeenUid = uidNext - 1;
        }
        final updatedSynced =
            previouslySynced.union(succeededSenders).intersection(senders);
        repo.db.setMetaValue(_metaMailbox, mailboxPath);
        repo.db.setMetaValue(_metaUidValidity, uidValidity);
        repo.db.setMetaValue(_metaLastUid, maxSeenUid.toString());
        repo.db.setMetaValue(
            _metaSyncedSenders, jsonEncode(updatedSynced.toList()..sort()));
      }
    } finally {
      try {
        await client.logout().timeout(_logoutTimeout);
      } catch (_) {
        try {
          await client.disconnect();
        } catch (_) {}
      }
    }
    return archived;
  }

  static Set<String> _decodeSenderSet(String? raw) {
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => e.toString().toLowerCase())
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  static Iterable<List<T>> _chunks<T>(List<T> items, int size) sync* {
    for (var i = 0; i < items.length; i += size) {
      final end = i + size < items.length ? i + size : items.length;
      yield items.sublist(i, end);
    }
  }

  /// Orders fetched messages oldest first so transactions and earlier balance
  /// anchors land before newer balances. On equal timestamps, non-balance
  /// messages (transactions, payments) go ahead of balance snapshots.
  static List<MimeMessage> sortMessagesForIngest(
      List<MimeMessage> messages, ParserRegistry registry) {
    final ordered = List<MimeMessage>.from(messages);
    ordered.sort((a, b) {
      final da = a.decodeDate()?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final db = b.decodeDate()?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final byDate = da.compareTo(db);
      if (byDate != 0) return byDate;
      final aBal = _isBalanceMessage(a, registry) ? 1 : 0;
      final bBal = _isBalanceMessage(b, registry) ? 1 : 0;
      if (aBal != bBal) return aBal.compareTo(bBal);
      return (a.uid ?? 0).compareTo(b.uid ?? 0);
    });
    return ordered;
  }

  static bool _isBalanceMessage(MimeMessage m, ParserRegistry registry) {
    final from = (m.from?.isNotEmpty ?? false)
        ? m.from!.first.email.toLowerCase()
        : '';
    if (from.isEmpty) return false;
    final match = registry.route(from, m.decodeSubject() ?? '');
    return match?.kind == ParseKind.balance;
  }

  /// Archives and parses one fetched message. Returns true when a new message
  /// was stored.
  bool _archiveMessage(
      MimeMessage message, Set<String> senders, ParserRegistry registry) {
    final from = (message.from?.isNotEmpty ?? false)
        ? message.from!.first.email.toLowerCase()
        : '';
    if (from.isEmpty || !senders.contains(from)) return false;

    final externalId = message.getHeaderValue('message-id') ??
        'uid:${message.uid ?? message.sequenceId}';
    final raw = Uint8List.fromList(utf8.encode(message.renderMessage()));
    return repo.ingestEmail(
      externalId: externalId,
      rawBytes: raw,
      email: emailViewOf(message, from),
      registry: registry,
    );
  }

  /// Turns a stored raw message back into what a parser sees, for re-parsing
  /// the archive after the parsers change.
  static EmailView? _decodeArchived(Uint8List raw) {
    final message = MimeMessage.parseFromData(raw);
    final from = (message.from?.isNotEmpty ?? false)
        ? message.from!.first.email.toLowerCase()
        : '';
    return from.isEmpty ? null : emailViewOf(message, from);
  }
}

/// What a parser sees of a message: sender, subject, date, and body text, plus
/// the HTML part's text when the plain part was preferred and reads
/// differently. Shared by fetching, re-parsing from the archive, and the
/// fixture harness, so all three read a message identically.
EmailView emailViewOf(MimeMessage message, String fromAddress) {
  final text = bodyTextForParsing(message);
  final html = htmlBodyText(message);
  return EmailView(
    fromAddress: fromAddress,
    subject: message.decodeSubject() ?? '',
    text: text,
    date: message.decodeDate() ?? DateTime.now(),
    alternateText: html == null || html == text ? null : html,
  );
}

/// The HTML part as parser text, or null when the message has none.
String? htmlBodyText(MimeMessage message) {
  final html = message.decodeTextHtmlPart();
  return html == null ? null : normalizeBodyText(_stripHtml(html));
}

/// Plain-text body for parsing: prefers the text/plain part, falls back to the
/// HTML part with tags stripped. Intra-line whitespace is collapsed to single
/// spaces, but line breaks are preserved, because several issuer templates are
/// tables whose meaning lives in the row and cell structure (Amex puts the
/// merchant on its own line, Sound CU renders one deposit per row).
/// The text a parser sees for a message. Public so a fixture harness can run
/// the exact same extraction the app uses.
String bodyTextForParsing(MimeMessage message) {
  final plain = message.decodeTextPlainPart();
  final String raw;
  if (plain != null && plain.trim().isNotEmpty) {
    raw = plain;
  } else {
    final html = message.decodeTextHtmlPart();
    raw = html != null ? _stripHtml(html) : (message.decodeContentText() ?? '');
  }
  return normalizeBodyText(raw);
}

/// Collapses spaces and tabs within a line while keeping newlines, so a parser
/// can still read line and row structure.
String normalizeBodyText(String s) {
  var t = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  // Marketing templates pad text with invisible characters (zero-width spaces
  // and joiners, soft hyphens, the grapheme joiner, byte-order marks) that
  // split words a parser expects whole, and with non-breaking and typographic
  // spaces that a literal space in a pattern does not match. Drop the first,
  // flatten the second.
  t = t.replaceAll(RegExp('[\u200B-\u200D\u2060\uFEFF\u00AD\u034F]'), '');
  t = t.replaceAll(RegExp('[\u00A0\u2000-\u200A\u202F\u205F\u3000]'), ' ');
  t = t.replaceAll(RegExp(r'[ \t\x0B\f]+'), ' ');
  t = t.replaceAll(RegExp(r' *\n *'), '\n');
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

String _stripHtml(String html) {
  var s = html.replaceAll(
      RegExp(r'<!--.*?-->|<(script|style|head)\b[^>]*>.*?</\1>',
          caseSensitive: false, dotAll: true),
      ' ');
  // Turn block and row boundaries into newlines, and cell boundaries into a
  // separator, before dropping the remaining tags, so table rows survive as
  // lines rather than melting into one paragraph.
  s = s.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  s = s.replaceAll(
      RegExp(r'</(p|div|tr|li|h[1-6]|table|ul|ol|thead|tbody)>',
          caseSensitive: false),
      '\n');
  s = s.replaceAll(RegExp(r'</t[dh]>', caseSensitive: false), ' ');
  s = s.replaceAll(RegExp(r'<[^>]+>'), ' ');
  return _decodeEntities(s);
}

/// Named character references seen in issuer templates. Numeric references
/// are decoded generically.
const Map<String, String> _namedEntities = {
  'nbsp': '\u00A0',
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'dollar': r'$',
  'lsquo': '\u2018',
  'rsquo': '\u2019',
  'ldquo': '\u201C',
  'rdquo': '\u201D',
  'ndash': '\u2013',
  'mdash': '\u2014',
  'hellip': '\u2026',
  'bull': '\u2022',
  'middot': '\u00B7',
  'reg': '\u00AE',
  'copy': '\u00A9',
  'trade': '\u2122',
  'zwnj': '\u200C',
  'zwj': '\u200D',
  'shy': '\u00AD',
  'ensp': '\u2002',
  'emsp': '\u2003',
  'thinsp': '\u2009',
};

/// Decodes character references in a single pass, so an escaped reference
/// ("&amp;#36;") stays literal. Marketing platforms encode currency signs,
/// apostrophes, and spaces this way, and a parser matching a literal "$" never
/// sees "&#36;".
String _decodeEntities(String s) => s.replaceAllMapped(
      RegExp(r'&(#[xX][0-9a-fA-F]+|#\d+|[a-zA-Z]+);'),
      (m) {
        final ref = m.group(1)!;
        if (ref.startsWith('#')) {
          final hex = ref[1] == 'x' || ref[1] == 'X';
          final code =
              int.tryParse(ref.substring(hex ? 2 : 1), radix: hex ? 16 : 10);
          final valid = code != null &&
              code > 0 &&
              code <= 0x10FFFF &&
              (code < 0xD800 || code > 0xDFFF);
          return valid ? String.fromCharCode(code) : m[0]!;
        }
        return _namedEntities[ref.toLowerCase()] ?? m[0]!;
      },
    );
