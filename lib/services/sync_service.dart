import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';

import '../data/ledger_repository.dart';
import '../ingest/email_view.dart';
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
    String? error;
    try {
      captures = await _drainNative();
    } catch (e) {
      error = e.toString();
    }
    try {
      emails = await _fetchEmail();
    } catch (e) {
      error = e.toString();
    }
    // Clear parse-failure items whose message has since parsed (a fixed parser),
    // including legacy items from before failures were reference-tracked.
    try {
      repo.pruneParseFailureQueue();
    } catch (_) {}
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

  Future<int> _drainNative() async {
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

  /// How many of the most recent issuer emails to consider each sync. About
  /// five months of the user's issuer mail, and the recovery window after a
  /// reinstall wipes the local store.
  static const int _fetchCap = 500;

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
      await client.connectToServer('imap.gmail.com', 993, isSecure: true);
      // Google displays the app password as four space-separated groups; accept
      // it however it was pasted.
      await client.login(address, password.replaceAll(RegExp(r'\s+'), ''));

      // Prefer Gmail's All Mail so archived issuer mail is included, not just
      // whatever is still in the inbox; fall back to the inbox otherwise.
      try {
        await client.selectMailboxByPath('[Gmail]/All Mail');
      } catch (_) {
        await client.selectInbox();
      }

      // Scope the fetch to the configured senders: search each, union the
      // matches, and keep the most recent [_fetchCap]. A higher UID is more
      // recent within a mailbox, so a descending UID sort is a recency sort.
      final uids = <int>{};
      for (final sender in senders) {
        try {
          final res =
              await client.uidSearchMessages(searchCriteria: 'FROM "$sender"');
          final seq = res.matchingSequence;
          if (seq != null && seq.isNotEmpty) uids.addAll(seq.toList());
        } catch (_) {
          // One sender's search failing must not sink the whole sync.
        }
      }
      if (uids.isEmpty) return 0;
      final recent = uids.toList()..sort((a, b) => b.compareTo(a));
      final top = recent.take(_fetchCap).toList();

      // A cheap header pass decides which of those need a body fetch: a
      // message-id not yet archived (new), or one archived before any parser
      // ran on it (needs a re-parse). Everything already parsed is skipped, so a
      // steady-state sync does not re-download hundreds of bodies.
      final headers = await client.uidFetchMessages(
        MessageSequence.fromIds(top, isUid: true),
        'BODY.PEEK[HEADER.FIELDS (MESSAGE-ID)]',
      );
      final needsBody = <int>[];
      for (final m in headers.messages) {
        final uid = m.uid;
        if (uid == null) continue;
        final mid = m.getHeaderValue('message-id') ?? 'uid:$uid';
        if (!repo.db.rawExists('gmail', mid) ||
            repo.db.gmailRawIdIfReparsable(mid) != null) {
          needsBody.add(uid);
        }
      }
      if (needsBody.isEmpty) return 0;

      final fetch = await client.uidFetchMessages(
        MessageSequence.fromIds(needsBody, isUid: true),
        'BODY.PEEK[]',
      );
      for (final message in fetch.messages) {
        if (_archiveMessage(message, senders, registry)) archived++;
      }
    } finally {
      try {
        await client.logout();
      } catch (_) {}
    }
    return archived;
  }

  /// Archives one fetched message, or re-parses it if it was archived before a
  /// parser existed. Returns true when a new message was stored.
  bool _archiveMessage(
      MimeMessage message, Set<String> senders, ParserRegistry registry) {
    final from = (message.from?.isNotEmpty ?? false)
        ? message.from!.first.email.toLowerCase()
        : '';
    if (from.isEmpty || !senders.contains(from)) return false;

    final externalId = message.getHeaderValue('message-id') ??
        'uid:${message.uid ?? message.sequenceId}';
    final raw = Uint8List.fromList(utf8.encode(message.renderMessage()));
    final view = EmailView(
      fromAddress: from,
      subject: message.decodeSubject() ?? '',
      text: bodyTextForParsing(message),
      date: message.decodeDate() ?? DateTime.now(),
    );
    if (repo.ingestEmail(
      externalId: externalId,
      rawBytes: raw,
      email: view,
      registry: registry,
    )) {
      return true;
    }
    // Already archived: re-parse if it was never parsed or failed before, so a
    // fixed or newly added parser gets another shot at it.
    final rawId = repo.db.gmailRawIdIfReparsable(externalId);
    if (rawId != null) repo.reapplyEmail(rawId, view, registry);
    return false;
  }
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
/// can still read line and row structure. Shared with the ingest re-parse path.
String normalizeBodyText(String s) {
  var t = s.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  t = t.replaceAll(RegExp(r'[ \t\x0B\f]+'), ' ');
  t = t.replaceAll(RegExp(r' *\n *'), '\n');
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

String _stripHtml(String html) {
  var s = html.replaceAll(
      RegExp(r'<(script|style)[^>]*>.*?</\1>',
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
  s = s
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"');
  return s;
}
