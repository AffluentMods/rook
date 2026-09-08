import 'package:flutter_test/flutter_test.dart';
import 'package:rook/core/merchants.dart';

void main() {
  test('worked examples from captured data', () {
    expect(normalizeMerchant('CHEWY COM'), 'Chewy');
    expect(normalizeMerchant('Chewy.com'), 'Chewy');
    expect(normalizeMerchant('AUTOZONE'), 'AutoZone');
    expect(normalizeMerchant('SPANKYBURGERANDB'), 'Spanky Burger');
    expect(normalizeMerchant('AMAZON MARKETPLACE'), 'Amazon');
    expect(normalizeMerchant('SAFEWAY'), 'Safeway');
    expect(normalizeMerchant('Spotify'), 'Spotify');
    expect(normalizeMerchant('SILVERWOOD THEME PARK'), 'Silverwood Theme Park');
  });

  test('two spellings of one merchant collapse so one rule matches both', () {
    expect(normalizeMerchant('CHEWY COM'), normalizeMerchant('Chewy.com'));
  });

  test('processor prefixes are stripped, real names are not', () {
    expect(normalizeMerchant('SQ *COFFEE BAR'), 'Coffee Bar');
    expect(normalizeMerchant('TST* PIZZA PLACE'), 'Pizza Place');
    // A real name that merely starts with a prefix's letters is left alone.
    expect(normalizeMerchant('SPANKYBURGERANDB'), 'Spanky Burger');
  });

  test('trailing store numbers and states are stripped', () {
    expect(normalizeMerchant('TARGET #1477'), 'Target');
    expect(normalizeMerchant('SAFEWAY 4471'), 'Safeway');
    expect(normalizeMerchant('FRED MEYER WA'), 'Fred Meyer');
  });

  test('the function is pure and null-safe', () {
    expect(normalizeMerchant(null), isNull);
    expect(normalizeMerchant('   '), isNull);
    expect(normalizeMerchant('SAFEWAY'), normalizeMerchant('SAFEWAY'));
  });
}
