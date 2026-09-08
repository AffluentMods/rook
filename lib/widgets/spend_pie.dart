import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/spend_summary.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';
import '../l10n/app_localizations.dart';
import '../util/money.dart';

/// A donut of spending by category. Each category has its own muted hue so the
/// slices are told apart at a glance; the tail beyond [maxSlices] is grouped
/// into a neutral "other". Colors are keyed by category, not by rank, so a
/// category keeps its color as amounts shift.
const Map<String, Color> _categoryColors = {
  'groceries': Color(0xFF6FA06B), // green
  'household': Color(0xFF5E86A8), // steel blue
  'transport': Color(0xFFC79A3E), // gold
  'entertainment': Color(0xFFC96A4E), // terracotta
  'income': Color(0xFF4FA88B), // teal
};

/// Fallback hues for any category without a fixed color, so future categories
/// still render distinctly.
const List<Color> _fallbackColors = [
  Color(0xFF8A6E9E),
  Color(0xFF9E6E6E),
  Color(0xFF6E9E97),
  Color(0xFF9E8A6E),
];

const Color _otherColor = Color(0xFF6B7280); // slate grey

Color _sliceColor(String? slug, int index) =>
    _categoryColors[slug] ?? _fallbackColors[index % _fallbackColors.length];

class SpendPie extends StatelessWidget {
  const SpendPie(this.summary, {super.key, this.maxSlices = 4});

  final SpendSummary summary;
  final int maxSlices;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final localeName = Localizations.localeOf(context).toString();

    final entries = summary.categories
        .where((e) => e.amountCents != 0)
        .toList()
      ..sort((a, b) => b.amountCents.abs().compareTo(a.amountCents.abs()));

    final slices = <_Slice>[];
    for (var i = 0; i < entries.length; i++) {
      if (i < maxSlices) {
        slices.add(_Slice(categoryLabel(l10n, entries[i].category),
            entries[i].amountCents.abs(), _sliceColor(entries[i].category, i)));
      } else {
        final prior = slices.isNotEmpty && slices.last.isOther
            ? slices.removeLast().cents
            : 0;
        slices.add(_Slice(l10n.categoryOther,
            prior + entries[i].amountCents.abs(), _otherColor, isOther: true));
      }
    }

    return Row(
      children: [
        SizedBox(
          width: 96,
          height: 96,
          child: CustomPaint(
            painter: _DonutPainter(
              values: [for (final s in slices) s.cents.toDouble()],
              colors: [for (final s in slices) s.color],
              trackColor: c.ink2,
            ),
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Container(width: 6, height: 6, color: s.color),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(s.label,
                            style: theme.textTheme.bodySmall
                                ?.copyWith(fontSize: 12, color: c.text2),
                            overflow: TextOverflow.ellipsis),
                      ),
                      Text(
                        Money.formatDecimal(s.cents, localeName: localeName),
                        style: rookNum(size: 12, color: c.bone),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Slice {
  const _Slice(this.label, this.cents, this.color, {this.isOther = false});
  final String label;
  final int cents;
  final Color color;
  final bool isOther;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(
      {required this.values, required this.colors, required this.trackColor});

  final List<double> values;
  final List<Color> colors;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = trackColor,
    );

    final total = values.fold<double>(0, (a, b) => a + b);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * (2 * math.pi);
      canvas.drawArc(
        rect,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = colors[i],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.values != values || old.colors != colors;
}
