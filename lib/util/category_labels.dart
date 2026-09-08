import '../l10n/app_localizations.dart';
import '../models/category.dart';

/// Resolves a stable category slug to a localized display name.
///
/// The database stores stable slugs, the client owns the wording. An unknown
/// slug falls back to its raw value so a new category still renders something
/// readable rather than an empty label. A null or empty slug is treated as
/// uncategorized.
String categoryLabel(AppLocalizations l10n, String? slug) {
  switch (slug) {
    case null:
    case '':
      return l10n.txnUncategorized;
    case 'unattributed':
      return l10n.categoryUnattributed;
    case 'groceries':
      return l10n.categoryGroceries;
    case 'household':
      return l10n.categoryHousehold;
    case 'transport':
      return l10n.categoryTransport;
    case 'entertainment':
      return l10n.categoryEntertainment;
    case 'income':
      return l10n.categoryIncome;
    case 'transfer':
      return l10n.categoryTransfers;
    default:
      return slug;
  }
}

/// Localized display name for a [Category].
String categoryName(AppLocalizations l10n, Category category) =>
    categoryLabel(l10n, category.slug);
