import 'email_view.dart';
import 'parser.dart';
import 'parsers/amex.dart';
import 'parsers/capital_one.dart';
import 'parsers/citi.dart';
import 'parsers/sound_cu.dart';
import 'parsers/synchrony.dart';

/// Routes an email to a parser and a template kind by sender and subject,
/// reading headers only.
///
/// Sender alone does not identify a template: each issuer sends several from one
/// address. A (sender, subject) route names the institution and which kind of
/// data the message carries. A subject may be a plain substring or a regex, so
/// a subject that changes every month (an Amex statement carries its month and
/// year) still routes. A message from a known sender whose subject matches no
/// route is not an error: it is marketing or servicing mail, archived and
/// marked parsed with nothing extracted. Deliberate gaps (a template not yet
/// captured) cost nothing but the data they would have carried.
class RouteMatch {
  const RouteMatch(this.parser, this.kind);
  final MailParser parser;
  final ParseKind kind;

  /// Parses [email] as this route's template. When the preferred rendering
  /// fails and the message has another (its HTML part, where the plain part
  /// was preferred), that one is tried too. The first failure is the one
  /// reported.
  ParseResult parse(EmailView email) {
    try {
      return parser.parse(email, kind);
    } on ParseError catch (first) {
      final alternate = email.alternateText;
      if (alternate == null) rethrow;
      try {
        return parser.parse(email.withText(alternate), kind);
      } on ParseError {
        throw first;
      }
    }
  }
}

class _Route {
  const _Route(this.senderContains, this.subject, this.institution, this.kind);
  final String senderContains;

  /// A String (case-insensitive substring) or a RegExp.
  final Pattern subject;
  final String institution;
  final ParseKind kind;
}

class ParserRegistry {
  ParserRegistry();

  /// Bump whenever a route is added or changed. Mail archived under an older
  /// table (skipped as unrecognized, or failed) is examined again, so a new
  /// template back-fills history instead of applying only to new mail.
  static const int routesVersion = 5;

  /// Identifies the routing table and every parser version. When it differs
  /// from the one the archive was last examined under, skipped and failed
  /// messages are parsed again from their stored copy.
  String get signature => [
        'routes:$routesVersion',
        for (final e in _byInstitution.entries) '${e.key}:${e.value.version}',
      ].join(';');

  static final Map<String, MailParser> _byInstitution = {
    'sound_cu': SoundCuParser(),
    'capital_one': CapitalOneParser(),
    'amex': AmexParser(),
    'citi': CitiParser(),
    'synchrony': SynchronyParser(),
  };

  static final List<_Route> _routes = [
    _Route('capitalone', 'a new transaction was charged', 'capital_one',
        ParseKind.txn),
    _Route('capitalone', 'statement is ready', 'capital_one', ParseKind.balance),
    // The weekly balance summary, one message per card.
    _Route('capitalone', 'requested balance summary', 'capital_one',
        ParseKind.balance),
    _Route('americanexpress', 'large purchase approved', 'amex', ParseKind.txn),
    // "Here's your weekly account snapshot"; the apostrophe varies, so match
    // the rest.
    _Route('americanexpress', 'account snapshot', 'amex', ParseKind.balance),
    _Route('americanexpress', RegExp(r'your \w+ \d{4} statement', caseSensitive: false),
        'amex', ParseKind.balance),
    _Route('citi', 'your payment confirmation', 'citi', ParseKind.payment),
    _Route('citi', 'statement is now available', 'citi', ParseKind.balance),
    // Citi's weekly balance alert arrives from a different address
    // (alerts@info6.citi.com), still matched by the 'citi' substring.
    _Route('citi', 'weekly account balance alert', 'citi', ParseKind.balance),
    _Route('servicing.synchrony', 'you made a purchase', 'synchrony',
        ParseKind.txn),
    _Route('mail.synchronybank', 'monthly statement is ready', 'synchrony',
        ParseKind.balance),
    _Route('soundcu', 'large deposit alert', 'sound_cu', ParseKind.txn),
    // "Large Withdrawal Alert for ..."; carries card payments made from the
    // bank, which otherwise reach Rook only as a drop in the card's balance.
    _Route('soundcu', 'withdrawal alert', 'sound_cu', ParseKind.txn),
    _Route('soundcu', 'your weekly summary', 'sound_cu', ParseKind.balance),
    _Route('soundcu', 'low balance alert', 'sound_cu', ParseKind.balance),
    // Deliberate gap, subject not yet captured: Citi purchase alert. An
    // unmatched subject from these senders is a no-op.
  ];

  static const List<String> _amazonSenders = [
    'auto-confirm@amazon',
    'shipment-tracking@amazon',
  ];

  static bool _subjectMatches(Pattern p, String subject) {
    if (p is RegExp) return p.hasMatch(subject);
    return subject.toLowerCase().contains((p as String).toLowerCase());
  }

  /// The parser and kind for a routed (sender, subject) pair, or null when no
  /// route matches. A null result with [senderKnown] true is the no-op case.
  RouteMatch? route(String fromAddress, String subject) {
    final from = fromAddress.toLowerCase();
    for (final r in _routes) {
      if (from.contains(r.senderContains) && _subjectMatches(r.subject, subject)) {
        final parser = _byInstitution[r.institution];
        if (parser != null) return RouteMatch(parser, r.kind);
      }
    }
    return null;
  }

  /// Whether the sender is an issuer we route at all, regardless of subject.
  /// Distinguishes a known issuer's marketing mail (a quiet no-op) from a sender
  /// we have no parser for (left for a later run).
  bool senderKnown(String fromAddress) {
    final from = fromAddress.toLowerCase();
    if (isAmazonSender(from)) return true;
    return _routes.any((r) => from.contains(r.senderContains));
  }

  bool isAmazonSender(String fromAddress) {
    final from = fromAddress.toLowerCase();
    return _amazonSenders.any(from.contains);
  }

  int versionFor(String institution) =>
      _byInstitution[institution]?.version ?? 0;
}
