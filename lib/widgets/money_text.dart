import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../util/money.dart';

/// Renders signed integer cents in JetBrains Mono with tabular figures.
///
/// Amount color is decided by the caller (the row's status), not by the sign:
/// a card purchase is bone like everything else, an inflow is green, drift is
/// amber. The default is bone.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.cents, {
    super.key,
    required this.currency,
    this.size = 14,
    this.weight,
    this.color,
    this.symbol = false,
    this.plusForPositive = false,
  });

  final int cents;
  final String currency;
  final double size;
  final FontWeight? weight;
  final Color? color;

  /// Whether to include the currency symbol ($). Rows omit it; the net worth
  /// hero includes it.
  final bool symbol;

  /// Whether a positive value gets a leading plus (used for inflow rows).
  final bool plusForPositive;

  @override
  Widget build(BuildContext context) {
    final localeName = Localizations.localeOf(context).toString();
    var text = symbol
        ? Money.format(cents, currencyCode: currency, localeName: localeName)
        : Money.formatDecimal(cents, localeName: localeName);
    if (plusForPositive && cents > 0) {
      text = '+$text';
    }
    return Text(
      text,
      style: rookNum(
        size: size,
        weight: weight,
        color: color ?? context.rook.bone,
        letterSpacing: -0.01 * size,
      ),
    );
  }
}
