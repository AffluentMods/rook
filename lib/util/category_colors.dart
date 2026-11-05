import 'package:flutter/painting.dart';

/// One muted hue per spending category, shared by the spend donut and the
/// home-screen widget so a category is the same color everywhere. Colors are
/// keyed by category, not by rank, so a category keeps its color as amounts
/// shift.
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

/// The grouped tail beyond the categories shown on their own.
const Color otherCategoryColor = Color(0xFF6B7280); // slate grey

/// The color for [slug], or a fallback chosen by its [index] among the
/// categories on show.
Color categoryColor(String? slug, int index) =>
    _categoryColors[slug] ?? _fallbackColors[index % _fallbackColors.length];
