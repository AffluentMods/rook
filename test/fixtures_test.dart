import 'dart:io';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';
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

      final result = match!.parser.parse(emailViewOf(message, from), match.kind);
      expect(result.isEmpty, isFalse,
          reason: '$name routed as ${match.kind} but extracted nothing');
    });
  }

  group('body text extraction', () {
    MimeMessage htmlOnly(String html) {
      final raw = [
        'From: alerts@info6.citi.com',
        'Subject: Your weekly account balance alert',
        'Date: Fri, 4 Sep 2026 09:00:00 -0700',
        'MIME-Version: 1.0',
        'Content-Type: text/html; charset=utf-8',
        '',
        html,
      ].join('\r\n');
      return MimeMessage.parseFromText(raw);
    }

    test('numeric and named character references are decoded', () {
      final text = bodyTextForParsing(htmlOnly(
          '<p>Card&nbsp;ending&nbsp;in&#160;4444</p>'
          '<p>Your account balance as of September 4, 2026 is &#36;62.39</p>'
          '<p>Don&rsquo;t reply &amp; &#x24;1.00 &amp;#36;</p>'));
      expect(text, contains('Card ending in 4444'));
      expect(text, contains(r'is $62.39'));
      expect(text, contains('Don\u2019t reply & \$1.00'));
      expect(text, contains('&#36;'), reason: 'decoded once, not twice');
    });

    test('invisible padding does not split words or amounts', () {
      final text = bodyTextForParsing(htmlOnly(
          '<div style="display:none">&zwnj;&nbsp;&zwnj;&nbsp;</div>'
          '<p>Card ending\u200B in 4444</p>'
          '<p>Your account balance as of September\u00A04, 2026 is \$\u200C62.39</p>'));
      expect(text, contains('Card ending in 4444'));
      expect(text, contains(r'September 4, 2026 is $62.39'));
    });

    test('comments and the head are not body text', () {
      final text = bodyTextForParsing(htmlOnly(
          '<html><head><title>Balance \$999.99</title></head>'
          '<body><!--[if mso]><p>\$888.88</p><![endif]-->'
          '<header>Hello</header><p>\$62.39</p></body></html>'));
      expect(text, isNot(contains('999.99')));
      expect(text, isNot(contains('888.88')));
      expect(text, contains('Hello'));
      expect(text, contains(r'$62.39'));
    });

    test('a hidden-reference weekly alert parses end to end', () {
      final message = htmlOnly(
          '<table><tr><td>Card&nbsp;ending&nbsp;in&nbsp;4444</td></tr>'
          '<tr><td>Your account balance as of September&nbsp;4,&nbsp;2026 is</td></tr>'
          '<tr><td>&#36;62.39</td></tr></table>');
      final from = message.from!.first.email;
      final match = registry.route(from, message.decodeSubject()!);
      final balance = match!.parser
          .parse(emailViewOf(message, from), match.kind)
          .balances
          .single;
      expect(balance.last4, '4444');
      expect(balance.statedCents, 6239);
    });
  });
}
