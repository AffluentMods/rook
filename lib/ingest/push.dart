import 'parser.dart';

/// A captured notification, as a notification parser reads it.
class PushView {
  const PushView({
    required this.package,
    this.title,
    required this.text,
    required this.postedAt,
  });

  /// The app that posted it.
  final String package;
  final String? title;

  /// The full text: the expanded form when the app provides one, since the
  /// collapsed line is often cut short.
  final String text;

  /// When the app posted it, which is when a stated balance was current.
  final DateTime postedAt;

  /// The view of a capture as the native layer drains it, or null when it has
  /// no app or no text to read.
  static PushView? fromCapture(Map<String, dynamic> capture) {
    final package = capture['package'];
    if (package is! String || package.isEmpty) return null;
    final big = capture['bigText'];
    final small = capture['text'];
    final text = big is String && big.trim().isNotEmpty
        ? big
        : (small is String ? small : '');
    if (text.trim().isEmpty) return null;
    final posted = capture['postedAt'];
    final title = capture['title'];
    return PushView(
      package: package,
      title: title is String ? title : null,
      text: text,
      postedAt: posted is int
          ? DateTime.fromMillisecondsSinceEpoch(posted, isUtc: true)
          : DateTime.now().toUtc(),
    );
  }
}

/// Reads one issuer app's notifications. Pure extraction, like [MailParser]:
/// no store access, no dedupe. Bumping [version] makes captured notifications
/// be read again.
abstract class PushParser {
  const PushParser();

  String get institution;
  int get version;

  /// Whether [push] is a template this parser knows.
  bool handles(PushView push);

  ParseResult parse(PushView push);
}

/// American Express app notifications. The account snapshot states the card's
/// outstanding balance, current as of the moment it was posted:
///
///   Account Snapshot for your account ending in 12345. Nov 13, 2026 Recent
///   Charges: $45.67. Outstanding Balance: $12.34
///
/// Recent charges is activity, not a balance, and is not read.
class AmexPushParser extends PushParser {
  const AmexPushParser();

  @override
  String get institution => 'amex';

  @override
  int get version => 1;

  static final _snapshot = RegExp(r'account snapshot', caseSensitive: false);
  static final _account =
      RegExp(r'account ending in\s+(\d{4,5})\b', caseSensitive: false);
  static final _balance = RegExp(r'Outstanding Balance:?\s*' + amountFragment,
      caseSensitive: false);

  @override
  bool handles(PushView push) => _snapshot.hasMatch(push.text);

  @override
  ParseResult parse(PushView push) {
    final account = _account.firstMatch(push.text);
    if (account == null) {
      throw ParseError('no Amex account number in the snapshot');
    }
    final balance = _balance.firstMatch(push.text);
    if (balance == null) {
      throw ParseError('no outstanding balance in the snapshot');
    }
    final cents = centsFromString(balance.namedGroup('amt')!);
    return ParseResult(balances: [
      ParsedBalance(
        last4: account.group(1),
        statedCents: balance.namedGroup('sign') == '-' ? -cents : cents,
        asOf: push.postedAt,
        asOfIsExact: true,
      ),
    ]);
  }
}

/// Which issuer each tracked app is, and the parsers for its notifications. A
/// tracked app's notification that no parser handles is kept unread, so a
/// parser added later can read it.
class PushRegistry {
  const PushRegistry();

  /// App package to institution. Keep in step with DEFAULT_TRACKED in
  /// PackageConfig.kt, which decides which apps are captured at all.
  static const Map<String, String> institutions = {
    'com.americanexpress.android.acctsvcs.us': 'amex',
    'com.konylabs.capitalone': 'capital_one',
    'com.citi.citimobile': 'citi',
    'com.syf.mysynchrony': 'synchrony',
    'com.digitalinsight.cma.fiid01655': 'sound_cu',
  };

  static const List<PushParser> _parsers = [AmexPushParser()];

  /// Bumped when the routing changes, so captured notifications are read
  /// again.
  static const int routesVersion = 1;

  /// The parser for [push], or null when its app is not an issuer's or no
  /// template matches.
  PushParser? route(PushView push) {
    final institution = institutions[push.package];
    if (institution == null) return null;
    for (final parser in _parsers) {
      if (parser.institution == institution && parser.handles(push)) {
        return parser;
      }
    }
    return null;
  }

  /// Changes whenever a parser or the routing does.
  String get signature => [
        'push:$routesVersion',
        for (final p in _parsers) '${p.institution}:${p.version}',
      ].join(';');
}
