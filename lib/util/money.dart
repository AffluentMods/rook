import 'package:intl/intl.dart';

/// Formatting helpers for signed integer cents.
///
/// The ledger stores every amount and balance as signed integer cents from a
/// net worth perspective. Money leaving net worth is negative, money entering
/// is positive, and credit card debt is stored negative. Formatting is always
/// locale aware through [NumberFormat]; there is no manual string building of
/// currency anywhere in the app.
class Money {
  const Money._();

  /// Formats [cents] as a currency string for [localeName] using the ISO
  /// [currencyCode]. A negative value renders with the locale's negative
  /// convention, for example a leading minus sign.
  static String format(
    int cents, {
    required String currencyCode,
    required String localeName,
  }) {
    final format = NumberFormat.simpleCurrency(
      locale: localeName,
      name: currencyCode,
    );
    return format.format(cents / 100.0);
  }

  /// Formats [cents] without a sign, for contexts where the sign is conveyed
  /// separately, such as a labelled debit or credit.
  static String formatAbsolute(
    int cents, {
    required String currencyCode,
    required String localeName,
  }) {
    return format(
      cents.abs(),
      currencyCode: currencyCode,
      localeName: localeName,
    );
  }

  /// Formats [cents] as a grouped decimal with no currency symbol, for the
  /// amount column in a list (a leading minus for negatives, no plus).
  static String formatDecimal(int cents, {required String localeName}) {
    final format = NumberFormat('#,##0.00', localeName);
    return format.format(cents / 100.0);
  }

  /// Parses an amount a person typed into integer cents, with no floating
  /// point: "1,234.5" is 123450 and "-20" is -2000. A dollar sign, grouping
  /// commas and spaces are ignored. Returns null for anything else, including
  /// more than two decimal places.
  static int? parseCents(String input) {
    var s = input.replaceAll(RegExp(r'[\s,$]'), '');
    var negative = false;
    if (s.startsWith('-')) {
      negative = true;
      s = s.substring(1);
    }
    final m = RegExp(r'^(\d{0,12})(?:\.(\d{0,2}))?$').firstMatch(s);
    if (m == null) return null;
    final whole = m.group(1)!;
    final fraction = m.group(2) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    final cents = (whole.isEmpty ? 0 : int.parse(whole)) * 100 +
        (fraction.isEmpty ? 0 : int.parse(fraction.padRight(2, '0')));
    return negative ? -cents : cents;
  }
}
