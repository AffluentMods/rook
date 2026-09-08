import '../models/category.dart';
import 'category_rules.dart';

/// The result of categorizing a transaction: the category and where it came
/// from, so the UI can flag a defaulted row.
class CategoryResult {
  const CategoryResult(this.category, this.source);
  final Category category;
  final CategorySource source;
}

/// Three ordered passes, first match wins:
///
///   1. A user override for this merchant. Corrections always win.
///   2. The seed rule table, matched against the normalized merchant, then the
///      raw description for ACH memos.
///   3. The catch-all: entertainment, marked as defaulted.
///
/// Pure over its inputs: [overrides] maps a normalized merchant to a category
/// slug and is loaded by the caller from the overrides store. A local model
/// pass (source model) can slot in between 2 and 3 later; when it does, its
/// output is a suggestion and the UI renders it until confirmed.
///
/// Never returns transfer or unattributed: those are assigned by the transfer
/// matcher and the reconciler, not here.
CategoryResult categorize(
  String? merchantNorm,
  String? descriptionRaw, {
  Map<String, String> overrides = const {},
}) {
  if (merchantNorm != null) {
    final overrideSlug = overrides[merchantNorm.toUpperCase()];
    if (overrideSlug != null) {
      final category = Category.fromSlug(overrideSlug);
      if (category != null) return CategoryResult(category, CategorySource.user);
    }
  }

  final merchantHay = merchantNorm?.toUpperCase() ?? '';
  final descriptionHay = descriptionRaw?.toUpperCase() ?? '';
  for (final rule in seedRules) {
    final needle = rule.pattern.toUpperCase();
    if (merchantHay.contains(needle) || descriptionHay.contains(needle)) {
      return CategoryResult(rule.category, CategorySource.rule);
    }
  }

  return const CategoryResult(Category.entertainment, CategorySource.defaulted);
}
