import 'package:flutter_test/flutter_test.dart';
import 'package:rook/util/money.dart';

void main() {
  test('typed amounts parse to integer cents', () {
    expect(Money.parseCents('1,234.56'), 123456);
    expect(Money.parseCents('\$1,234.5'), 123450);
    expect(Money.parseCents(' 20 '), 2000);
    expect(Money.parseCents('.5'), 50);
    expect(Money.parseCents('7.'), 700);
    expect(Money.parseCents('-20'), -2000);
    expect(Money.parseCents('0.00'), 0);
  });

  test('anything else does not parse', () {
    for (final input in ['', '-', '.', '1.234', 'abc', '1.2.3', '12a', '--5']) {
      expect(Money.parseCents(input), isNull, reason: input);
    }
  });
}
