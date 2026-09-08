/// Merchant name normalization.
///
/// Issuer alerts spell the same merchant many ways, with store numbers, state
/// suffixes, processor noise, and inconsistent casing. Normalizing to one
/// stable display form does double duty: it is what the UI shows, and it is
/// what the category rules and dedupe compare against, so `CHEWY COM` and
/// `Chewy.com` collapse to a single merchant and match one rule.
///
/// Deterministic and pure: no network, no model, same input always maps to the
/// same output. Bump [merchantNormalizerVersion] and re-run over history when
/// the pipeline changes, the same way a parser version forces a re-parse.
library;

/// Bumped whenever the pipeline below changes, so stored merchants can be
/// re-derived from the preserved raw descriptor.
const int merchantNormalizerVersion = 1;

final RegExp _multiSpace = RegExp(r'\s+');

/// Leading payment-processor tokens, stripped only when a separator (space or
/// asterisk) follows, so a real name beginning with the same letters (SPANKY)
/// is left alone.
final RegExp _processorPrefix = RegExp(
  r'^(?:SQ|TST|PY|PAYPAL|SP|DD|POS|PP|PURCHASE)(?=[\s*])[\s*]+',
);

/// Trailing store number (`#1477`, ` 4471`) or a two-letter state (` WA`).
final RegExp _trailingStore = RegExp(r'\s+#?\d{2,}$');
final RegExp _trailingState = RegExp(r'\s+[A-Z]{2}$');

/// Trailing corporate/domain suffix tokens.
final RegExp _trailingSuffix = RegExp(r'\s+(?:COM|INC|LLC|CO)$');

/// Exact cleaned keys that map straight to a display name, for cases title
/// casing cannot reach (a run-together descriptor, a marketplace alias).
const Map<String, String> _aliases = {
  'AMZN MKTP': 'Amazon',
  'AMZN': 'Amazon',
  'AMAZON MARKETPLACE': 'Amazon',
  'AMAZON': 'Amazon',
  'AMAZON PRIME': 'Amazon',
  'SPANKYBURGERANDB': 'Spanky Burger',
  'CHEWY': 'Chewy',
};

/// Brands whose display casing is not plain title case.
const Map<String, String> _brands = {
  'AUTOZONE': 'AutoZone',
  'GITHUB': 'GitHub',
  'PAYPAL': 'PayPal',
  'YOUTUBE': 'YouTube',
};

/// Returns a normalized display merchant name, or null if empty.
String? normalizeMerchant(String? raw) {
  if (raw == null) return null;

  // Uppercase and fold separators (dots, commas) to spaces so `Chewy.com`
  // becomes `CHEWY COM`, then collapse whitespace.
  var text = raw.toUpperCase().replaceAll(RegExp(r'[.,]'), ' ');
  text = text.replaceAll(_multiSpace, ' ').trim();

  // Strip processor prefixes, possibly stacked.
  var previous = '';
  while (previous != text) {
    previous = text;
    text = text.replaceFirst(_processorPrefix, '').trim();
  }

  // Strip trailing store numbers, states, and corporate suffixes, iterating so
  // `CHEWY COM 4471 WA` peels fully.
  previous = '';
  while (previous != text) {
    previous = text;
    text = text.replaceFirst(_trailingStore, '');
    text = text.replaceFirst(_trailingState, '');
    text = text.replaceFirst(_trailingSuffix, '');
    text = text.trim();
  }

  if (text.isEmpty) return null;

  final alias = _aliases[text];
  if (alias != null) return alias;

  final brand = _brands[text];
  if (brand != null) return brand;

  return _titleCase(text);
}

String _titleCase(String upper) {
  return upper
      .split(' ')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0] + w.substring(1).toLowerCase())
      .join(' ');
}
