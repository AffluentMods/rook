import '../util/json.dart';

/// One category's contribution to spending over a period.
class SpendCategory {
  const SpendCategory({
    required this.category,
    required this.amountCents,
  });

  /// Server category slug, or null for uncategorized spending.
  final String? category;

  /// Signed cents. Spending is negative under the net worth convention, so a
  /// spend pie uses the absolute value for slice sizing.
  final int amountCents;

  factory SpendCategory.fromJson(Map<String, dynamic> json) {
    return SpendCategory(
      category: Json.asStringOrNull(json['category']),
      amountCents: Json.asInt(json['amount_cents']),
    );
  }
}

/// Category totals for a period from GET /v1/summary/spend, with transfers
/// already excluded by the server.
class SpendSummary {
  const SpendSummary({
    required this.currency,
    required this.totalCents,
    required this.categories,
    this.from,
    this.to,
  });

  final String currency;
  final int totalCents;
  final List<SpendCategory> categories;
  final DateTime? from;
  final DateTime? to;

  bool get isEmpty => categories.isEmpty;

  factory SpendSummary.fromJson(Map<String, dynamic> json) {
    final rawCategories = json['categories'];
    final categories = <SpendCategory>[];
    if (rawCategories is List) {
      for (final entry in rawCategories) {
        if (entry is Map<String, dynamic>) {
          categories.add(SpendCategory.fromJson(entry));
        }
      }
    }
    return SpendSummary(
      currency: Json.asString(json['currency'], fallback: 'USD'),
      totalCents: Json.asInt(json['total_cents']),
      categories: categories,
      from: Json.asDateTimeOrNull(json['from']),
      to: Json.asDateTimeOrNull(json['to']),
    );
  }
}
