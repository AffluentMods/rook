/// Spending categories.
///
/// Five real categories plus two system buckets, deliberately minimal. The
/// database stores the stable [slug]; the UI resolves the slug to a localized
/// display name, so wording can change without a migration.
enum Category {
  groceries, // Safeway, Fred Meyer, Costco, Trader Joe's, Chewy
  household, // Amazon, Target, Home Depot, general retail
  transport, // gas, AutoZone, parking, rideshare, transit
  entertainment, // dining, Roblox, Spotify, Silverwood, streaming, catch-all
  income, // payroll, refunds, rebates
  transfer, // card payments and internal moves, excluded from spend
  unattributed; // reconciliation drift, excluded from spend

  String get slug {
    switch (this) {
      case Category.groceries:
        return 'groceries';
      case Category.household:
        return 'household';
      case Category.transport:
        return 'transport';
      case Category.entertainment:
        return 'entertainment';
      case Category.income:
        return 'income';
      case Category.transfer:
        return 'transfer';
      case Category.unattributed:
        return 'unattributed';
    }
  }

  static Category? fromSlug(String? slug) {
    switch (slug) {
      case 'groceries':
        return Category.groceries;
      case 'household':
        return Category.household;
      case 'transport':
        return Category.transport;
      case 'entertainment':
        return Category.entertainment;
      case 'income':
        return Category.income;
      case 'transfer':
        return Category.transfer;
      case 'unattributed':
        return Category.unattributed;
      default:
        return null;
    }
  }

  /// The categories a person may choose when correcting a transaction. Transfer
  /// and unattributed are assigned by the matcher and the reconciler, never by
  /// hand, so they are excluded.
  static const List<Category> selectable = [
    Category.groceries,
    Category.household,
    Category.transport,
    Category.entertainment,
    Category.income,
  ];
}

/// Where a category came from. Distinguishes a real rule hit from the catch-all
/// default, so a broken or missing rule is visible instead of hiding inside
/// entertainment.
enum CategorySource {
  user, // a saved correction, always wins
  rule, // a seed rule matched
  enrichment, // set by an enrichment pass (Amazon item match)
  model, // a local model suggestion, rendered until confirmed
  defaulted; // the catch-all fired, no rule matched

  String get slug {
    switch (this) {
      case CategorySource.user:
        return 'user';
      case CategorySource.rule:
        return 'rule';
      case CategorySource.enrichment:
        return 'enrichment';
      case CategorySource.model:
        return 'model';
      case CategorySource.defaulted:
        return 'default';
    }
  }

  static CategorySource fromSlug(String? slug) {
    switch (slug) {
      case 'user':
        return CategorySource.user;
      case 'rule':
        return CategorySource.rule;
      case 'enrichment':
        return CategorySource.enrichment;
      case 'model':
        return CategorySource.model;
      default:
        return CategorySource.defaulted;
    }
  }
}
