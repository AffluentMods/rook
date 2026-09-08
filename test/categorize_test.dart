import 'package:flutter_test/flutter_test.dart';
import 'package:rook/core/categorize.dart';
import 'package:rook/models/category.dart';

void main() {
  test('order matters: COSTCO GAS is transport, COSTCO is groceries', () {
    expect(categorize('Costco Gas', null).category, Category.transport);
    expect(categorize('Costco', null).category, Category.groceries);
  });

  test('every captured merchant categorizes without hitting the default', () {
    final cases = <String, Category>{
      'Chewy': Category.groceries,
      'AutoZone': Category.transport,
      'Amazon': Category.household,
      'Safeway': Category.groceries,
      'Spotify': Category.entertainment,
      'Silverwood Theme Park': Category.entertainment,
      'Spanky Burger': Category.entertainment,
    };
    cases.forEach((merchant, category) {
      final r = categorize(merchant, null);
      expect(r.category, category, reason: merchant);
      expect(r.source, CategorySource.rule, reason: merchant);
    });
  });

  test('rules match case-insensitively', () {
    expect(categorize('chewy', null).category, Category.groceries);
  });

  test('an ACH payroll memo categorizes as income', () {
    final r = categorize('Payroll', 'ACH_CREDIT Deposit TYPE: PAYROLL ID: 1');
    expect(r.category, Category.income);
    expect(r.source, CategorySource.rule);
  });

  test('an unmatched merchant defaults to entertainment, flagged', () {
    final r = categorize('Some Unknown Vendor', null);
    expect(r.category, Category.entertainment);
    expect(r.source, CategorySource.defaulted);
  });

  test('a user override beats a conflicting rule', () {
    final r = categorize('Chewy', null,
        overrides: {'CHEWY': Category.household.slug});
    expect(r.category, Category.household);
    expect(r.source, CategorySource.user);
  });

  test('categorize never returns transfer or unattributed', () {
    for (final m in ['Chewy', 'Some Vendor', 'Costco Gas', 'Payroll']) {
      final c = categorize(m, null).category;
      expect(c, isNot(Category.transfer));
      expect(c, isNot(Category.unattributed));
    }
  });
}
