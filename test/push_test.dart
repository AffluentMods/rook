import 'package:flutter_test/flutter_test.dart';
import 'package:rook/ingest/parser.dart';
import 'package:rook/ingest/push.dart';

// Notification templates, as issuer apps post them. Fake card numbers and
// amounts.

const _amex = 'com.americanexpress.android.acctsvcs.us';
const _snapshot = 'Account Snapshot for your account ending in 55555. '
    'Nov 13, 2026 Recent Charges: \$45.67. Outstanding Balance: \$12.34';

PushView _push(String text, {String package = _amex}) => PushView(
      package: package,
      title: 'Amex',
      text: text,
      postedAt: DateTime.utc(2026, 11, 13, 13, 32),
    );

void main() {
  const registry = PushRegistry();

  test('the amex snapshot states the outstanding balance as of its posting',
      () {
    final push = _push(_snapshot);
    final parser = registry.route(push)!;
    expect(parser.institution, 'amex');

    final balance = parser.parse(push).balances.single;
    expect(balance.last4, '55555');
    expect(balance.statedCents, 1234); // owed; recent charges are not read
    expect(balance.asOf, DateTime.utc(2026, 11, 13, 13, 32));
    expect(balance.asOfIsExact, isTrue);
  });

  test('a snapshot with a credit balance keeps its sign', () {
    final balance = registry
        .route(_push(_snapshot.replaceFirst('\$12.34', '-\$5.00')))!
        .parse(_push(_snapshot.replaceFirst('\$12.34', '-\$5.00')))
        .balances
        .single;
    expect(balance.statedCents, -500);
  });

  test('a snapshot without a balance is an error, not a guess', () {
    final push = _push('Account Snapshot for your account ending in 55555. '
        'Nov 13, 2026 Recent Charges: \$45.67.');
    expect(() => registry.route(push)!.parse(push),
        throwsA(isA<ParseError>()));
  });

  test('other notifications are kept unread', () {
    // An issuer's notification no template knows, and another app's.
    expect(registry.route(_push('Your statement is ready')), isNull);
    expect(registry.route(_push(_snapshot, package: 'com.example.chat')),
        isNull);
  });

  test('a capture is read from its expanded text when it has one', () {
    final view = PushView.fromCapture({
      'package': _amex,
      'title': 'Amex',
      'text': 'Account Snapshot for your account ending in 55555. Nov 13...',
      'bigText': _snapshot,
      'postedAt': DateTime.utc(2026, 11, 13).millisecondsSinceEpoch,
    })!;
    expect(view.text, _snapshot);
    expect(view.postedAt, DateTime.utc(2026, 11, 13));
    expect(PushView.fromCapture({'package': _amex, 'text': '  '}), isNull);
  });
}
