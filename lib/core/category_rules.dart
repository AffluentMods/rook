import '../models/category.dart';

/// Seed category rules. Config, not logic: order matters, first match wins, so
/// a more specific pattern sits above a general one (COSTCO GAS before COSTCO,
/// or a fill-up files under groceries). Patterns match case-insensitively as a
/// substring, against the normalized merchant first and then, for the ACH
/// entries, against the raw description.
///
/// Editable without a code change: the engine reads this list, so adding a rule
/// and re-running recategorizes existing rule and default rows.
class CategoryRule {
  const CategoryRule(this.pattern, this.category);
  final String pattern;
  final Category category;
}

const List<CategoryRule> seedRules = [
  // Transport before groceries: COSTCO GAS must not match COSTCO.
  CategoryRule('COSTCO GAS', Category.transport),
  CategoryRule('SHELL', Category.transport),
  CategoryRule('CHEVRON', Category.transport),
  CategoryRule('ARCO', Category.transport),
  CategoryRule('AUTOZONE', Category.transport),
  CategoryRule('UBER', Category.transport),
  CategoryRule('LYFT', Category.transport),

  CategoryRule('SAFEWAY', Category.groceries),
  CategoryRule('FRED MEYER', Category.groceries),
  CategoryRule('COSTCO', Category.groceries),
  CategoryRule('WINCO', Category.groceries),
  CategoryRule('TRADER JOE', Category.groceries),
  CategoryRule('CHEWY', Category.groceries),

  CategoryRule('AMAZON', Category.household),
  CategoryRule('AMZN', Category.household),
  CategoryRule('TARGET', Category.household),
  CategoryRule('HOME DEPOT', Category.household),
  CategoryRule('LOWES', Category.household),

  CategoryRule('ROBLOX', Category.entertainment),
  CategoryRule('SPOTIFY', Category.entertainment),
  CategoryRule('STEAM', Category.entertainment),
  CategoryRule('NETFLIX', Category.entertainment),
  CategoryRule('SILVERWOOD', Category.entertainment),
  CategoryRule('SPANKY', Category.entertainment),

  // ACH memo matches, checked against the raw description. ACH_CREDIT is a
  // blunt fallback: it will misfile a transfer in from savings as income, but
  // the transfer matcher runs after categorization and overrides to transfer,
  // so it resolves itself.
  CategoryRule('TYPE: PAYROLL', Category.income),
  CategoryRule('ACH_CREDIT', Category.income),
];
