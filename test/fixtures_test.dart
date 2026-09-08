import 'dart:io';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rook/ingest/email_view.dart';
import 'package:rook/ingest/registry.dart';
import 'package:rook/services/sync_service.dart';

// End-to-end regression harness. Every redacted .eml in test/fixtures/mail is
// run through the exact path the app uses: MIME decode, body-text extraction,
// routing, and parsing. When an issuer changes a template, drop in the new
// redacted sample here and this locks the fix in and guards the other issuers
// from regressing. Fixtures use fake amounts, merchants, and card numbers.

void main() {
  final registry = ParserRegistry();
  final dir = Directory('test/fixtures/mail');
  final fixtures = dir.existsSync()
      ? (dir.listSync().whereType<File>().where((f) => f.path.endsWith('.eml')).toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
      : <File>[];

  test('mail fixtures exist', () {
    expect(fixtures, isNotEmpty, reason: 'no .eml fixtures found');
  });

  for (final file in fixtures) {
    final name = file.uri.pathSegments.last;
    test('$name routes and parses', () {
      // Email headers are delimited by CRLF; normalize so a fixture stored with
      // LF line endings still parses.
      final raw = file
          .readAsStringSync()
          .replaceAll('\r\n', '\n')
          .replaceAll('\n', '\r\n');
      final message = MimeMessage.parseFromText(raw);
      final from = (message.from?.isNotEmpty ?? false)
          ? message.from!.first.email
          : '';
      final subject = message.decodeSubject() ?? '';

      final match = registry.route(from, subject);
      expect(match, isNotNull,
          reason: 'no route for subject "$subject" from $from');

      final email = EmailView(
        fromAddress: from,
        subject: subject,
        text: bodyTextForParsing(message),
        date: message.decodeDate() ?? DateTime(2026, 1, 1),
      );
      final result = match!.parser.parse(email, match.kind);
      expect(result.isEmpty, isFalse,
          reason: '$name routed as ${match.kind} but extracted nothing');
    });
  }
}
